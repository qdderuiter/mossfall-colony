//! Everything that runs gh or one of the repo's scripts. Each request from the page gets its own thread.

use crate::data::{self, Step};
use crate::{game, jobs};
use serde_json::{Value, json};
use std::io::{BufRead, BufReader, Read};
use std::os::windows::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex, mpsc};
use std::time::Duration;

const REPO: &str = "qdderuiter/mossfall-colony";
const NO_WINDOW: u32 = 0x0800_0000;

type Reply<T> = Result<T, String>;

pub struct App {
    pub root: Option<PathBuf>,
    send: Box<dyn Fn(Value) + Send + Sync>,
    /// Process id of the running release.ps1. At most one runs.
    release: Mutex<Option<u32>>,
    stopped: AtomicBool,
    /// Held while a game version is being installed.
    installing: Mutex<()>,
    /// Counts the worktree scans, so measuring for an older one stops.
    scans: AtomicU64,
    watch: Mutex<data::TestWatch>,
}

fn command(program: &str) -> Command {
    let mut command = Command::new(program);
    command.creation_flags(NO_WINDOW).stdin(Stdio::null());
    command
}

fn gh(args: &[&str]) -> Reply<String> {
    let out = command("gh").args(args).output().map_err(|e| format!("Could not start gh: {e}"))?;
    if !out.status.success() {
        return Err(format!("gh {} failed: {}", args.join(" "), String::from_utf8_lossy(&out.stderr).trim()));
    }
    Ok(String::from_utf8_lossy(&out.stdout).into_owned())
}

fn gh_json(args: &[&str]) -> Reply<Value> {
    serde_json::from_str(&gh(args)?).map_err(|e| format!("gh {} gave no JSON: {e}", args.join(" ")))
}

fn powershell(root: &Path, script: &str, args: &[&str]) -> Command {
    let mut command = command("powershell");
    command
        .args(["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File"])
        .arg(root.join("tools").join(script))
        .args(args)
        .current_dir(root);
    command
}

/// Runs a script to the end and returns its output, or what it printed about failing.
fn run_script(root: &Path, script: &str, args: &[&str]) -> Reply<String> {
    let out = powershell(root, script, args).output().map_err(|e| format!("Could not start PowerShell: {e}"))?;
    let stdout = data::plain(&String::from_utf8_lossy(&out.stdout));
    if out.status.success() {
        return Ok(stdout);
    }
    Err(format!("{script} failed:\n{}{}", stdout, data::plain(&String::from_utf8_lossy(&out.stderr))).trim().to_string())
}

/// The newest release with its Windows download.
fn latest_release() -> Reply<(String, String, u64)> {
    let release = gh_json(&["release", "view", "--repo", REPO, "--json", "tagName,assets"])?;
    let tag = release["tagName"].as_str().ok_or("The latest release has no tag.")?.to_string();
    let asset = release["assets"]
        .as_array()
        .and_then(|list| list.iter().find(|a| a["name"].as_str().is_some_and(|n| n.ends_with("-windows.zip"))))
        .ok_or(format!("Release {tag} has no Windows download."))?;
    let name = asset["name"].as_str().unwrap_or_default().to_string();
    Ok((tag, name, asset["size"].as_u64().unwrap_or(0)))
}

fn local_app_data(folder: &str) -> Reply<PathBuf> {
    let local = std::env::var_os("LOCALAPPDATA").ok_or("LOCALAPPDATA is not set.")?;
    Ok(PathBuf::from(local).join(folder))
}

fn tools_folder() -> Reply<PathBuf> {
    local_app_data("mossfall-tools")
}

/// Where local-compute.ps1 keeps its records.
fn compute_state() -> Reply<PathBuf> {
    local_app_data("planet-colony-survivor")
}

fn text(value: &Value) -> &str {
    value.as_str().unwrap_or_default()
}

/// Starts a program and leaves it running.
fn open(command: &mut Command) -> Reply<()> {
    command.spawn().map(drop).map_err(|e| format!("Could not start {}: {e}", command.get_program().to_string_lossy()))
}

/// The bytes in a folder, not following links. None when `wanted` says to give up.
fn folder_size(folder: &Path, wanted: &dyn Fn() -> bool) -> Option<u64> {
    if !wanted() {
        return None;
    }
    let mut bytes = 0;
    for entry in std::fs::read_dir(folder).into_iter().flatten().flatten() {
        let Ok(kind) = entry.file_type() else { continue };
        if kind.is_dir() {
            bytes += folder_size(&entry.path(), wanted)?;
        } else if kind.is_file() {
            bytes += entry.metadata().map_or(0, |m| m.len());
        }
    }
    Some(bytes)
}

impl App {
    pub fn new(root: Option<PathBuf>, send: impl Fn(Value) + Send + Sync + 'static) -> App {
        App {
            root,
            send: Box::new(send),
            release: Mutex::new(None),
            stopped: AtomicBool::new(false),
            installing: Mutex::new(()),
            scans: AtomicU64::new(0),
            watch: Mutex::default(),
        }
    }

    /// One message from the page, such as {"cmd":"release","wait":true}.
    pub fn handle(self: Arc<Self>, body: &str) {
        let request: Value = serde_json::from_str(body).unwrap_or_default();
        std::thread::spawn(move || {
            let cmd = request["cmd"].as_str().unwrap_or_default();
            let result = match cmd {
                "load" => self.load(),
                // The window's title bar follows the page, see main.rs.
                "sky" => {
                    (self.send)(json!({ "ev": "sky", "day": request["day"] }));
                    Ok(())
                }
                "release" => self.run_release(request["wait"] == true),
                "stop" => {
                    self.stop_release();
                    Ok(())
                }
                "game" => self.game(),
                "play" => self.play(request["update"] == true),
                "folder" => self.open_game_folder(),
                "scan" => self.clone().scan(),
                "remove" => self.remove(&request["paths"]),
                "branches" => self.delete_branches(&request["names"]),
                "jobs" => compute_state().map(|state| (self.send)(jobs::snapshot(&state, text(&request["job"])))),
                "stopJob" => self.stop_job(text(&request["job"]), request["pid"].as_u64().unwrap_or(0)),
                "openLog" => compute_state()
                    .and_then(|state| jobs::log_of(&state, text(&request["job"])))
                    .and_then(|log| open(command("notepad").arg(log))),
                "github" => open(command("explorer").arg(format!("https://github.com/{REPO}/releases/latest"))),
                _ => Err(format!("Unknown command: {cmd}")),
            };
            if let Err(error) = result {
                (self.send)(json!({ "ev": "error", "cmd": cmd, "message": error }));
            }
        });
    }

    fn root(&self) -> Reply<&Path> {
        self.root.as_deref().ok_or_else(|| "Start this from the repo: mossfall-tools.cmd in its root.".into())
    }

    fn load(&self) -> Reply<()> {
        let config = std::fs::read_to_string(self.root()?.join("release-please-config.json"))
            .map_err(|e| format!("Could not read release-please-config.json: {e}"))?;
        let last = gh_json(&["release", "list", "--repo", REPO, "--limit", "1", "--json", "tagName"])?[0]["tagName"]
            .as_str()
            .ok_or("There is no release yet.")?
            .to_string();
        let head = gh(&["api", &format!("repos/{REPO}/commits/main"), "--jq", ".sha"])?.trim().to_string();
        let runs = gh_json(&[
            "run", "list", "--repo", REPO, "--workflow", "godot-tests.yml", "--branch", "main", "--event", "push",
            "--commit", &head, "--limit", "1", "--json", "status,conclusion",
        ])?;
        let prs = gh_json(&[
            "pr", "list", "--repo", REPO, "--state", "open", "--limit", "50", "--json",
            "number,title,isDraft,headRefName",
        ])?;
        // One JSON string per line, so a message keeps its line breaks.
        let log = gh(&[
            "api", &format!("repos/{REPO}/compare/{last}...main"), "--paginate", "--jq",
            ".commits[].commit.message | @json",
        ])?;
        let messages: Vec<String> = log.lines().filter_map(|line| serde_json::from_str(line).ok()).collect();
        let tests = data::test_state(&runs);
        if let Some(news) = self.watch.lock().unwrap().see(&head, tests) {
            (self.send)(news);
        }
        (self.send)(json!({
            "ev": "load",
            "tests": tests,
            "prs": data::open_prs(&prs),
            "notes": data::notes(&last, &messages, &data::sections(&config)),
        }));
        Ok(())
    }

    /// Runs release.ps1 and reports each line it prints. The page has already asked for confirmation.
    fn run_release(&self, wait: bool) -> Reply<()> {
        let root = self.root()?;
        let mut child = {
            let mut running = self.release.lock().unwrap();
            if running.is_some() {
                return Ok(());
            }
            let args: &[&str] = if wait { &[] } else { &["-NoWait"] };
            let child = powershell(root, "release.ps1", args)
                .stdout(Stdio::piped())
                .stderr(Stdio::piped())
                .spawn()
                .map_err(|e| format!("Could not start PowerShell: {e}"))?;
            *running = Some(child.id());
            self.stopped.store(false, Ordering::SeqCst);
            child
        };
        let outcome = self.follow(&mut child, wait);
        *self.release.lock().unwrap() = None;
        if let Some(news) = data::release_notification(&outcome) {
            (self.send)(news);
        }
        (self.send)(outcome);
        Ok(())
    }

    fn follow(&self, child: &mut Child, wait: bool) -> Value {
        let (lines, received) = mpsc::channel();
        let pipes: [Option<Box<dyn Read + Send>>; 2] = [
            child.stdout.take().map(|p| Box::new(p) as Box<dyn Read + Send>),
            child.stderr.take().map(|p| Box::new(p) as Box<dyn Read + Send>),
        ];
        for pipe in pipes.into_iter().flatten() {
            let lines = lines.clone();
            std::thread::spawn(move || {
                for line in BufReader::new(pipe).split(b'\n').map_while(Result::ok) {
                    let _ = lines.send(data::plain(String::from_utf8_lossy(&line).trim_end()));
                }
            });
        }
        drop(lines);

        let mut step = if wait { Step::WaitPrs } else { Step::Tests };
        let mut released = None;
        let mut nothing = false;
        for line in received {
            step = data::next_step(step, &line);
            if let Some(rest) = line.strip_prefix("Released ") {
                released = rest.split_once(':').map(|(tag, _)| tag.to_string());
            }
            nothing |= line.starts_with("No new release");
            (self.send)(json!({ "ev": "release", "state": "on", "step": step as u8, "line": line }));
        }
        let ok = child.wait().is_ok_and(|status| status.success());
        let state = match () {
            _ if ok && released.is_some() => "done",
            _ if ok && nothing => "nothing",
            _ if self.stopped.load(Ordering::SeqCst) => "stopped",
            _ => "failed",
        };
        json!({ "ev": "release", "state": state, "step": step as u8, "tag": released })
    }

    pub fn releasing(&self) -> bool {
        self.release.lock().unwrap().is_some()
    }

    /// Ends release.ps1 and the gh it is waiting on. What GitHub already started carries on there.
    pub fn stop_release(&self) {
        if let Some(pid) = *self.release.lock().unwrap() {
            self.stopped.store(true, Ordering::SeqCst);
            let _ = command("taskkill").args(["/T", "/F", "/PID", &pid.to_string()]).status();
        }
    }

    /// The installed version and the newest release.
    fn game(&self) -> Reply<()> {
        let installed = game::installed(&tools_folder()?);
        // The installed game can still be played when GitHub cannot be asked.
        let (latest, size, error) = match latest_release() {
            Ok((tag, _, size)) => (Some(tag), size, None),
            Err(error) => (None, 0, Some(error)),
        };
        (self.send)(json!({ "ev": "game", "installed": installed, "latest": latest, "size": size, "error": error }));
        Ok(())
    }

    /// Starts the installed game, after installing the newest release when asked to.
    fn play(&self, update: bool) -> Reply<()> {
        let base = tools_folder()?;
        if update {
            // A second click while one is at work changes nothing.
            let Ok(_busy) = self.installing.try_lock() else { return Ok(()) };
            self.install(&base)?;
        }
        game::recover(&base);
        let program = game::program(&game::folder(&base)).ok_or("The game is not installed.")?;
        let folder = program.parent().ok_or("The game has no folder.")?;
        open(command(&program.to_string_lossy()).current_dir(folder))?;
        if update {
            self.game()?;
        }
        Ok(())
    }

    fn install(&self, base: &Path) -> Reply<()> {
        let (tag, name, size) = latest_release()?;
        if game::installed(base).as_ref() == Some(&tag) {
            return Ok(());
        }
        let download = base.join("download");
        let _ = std::fs::remove_dir_all(&download);
        let zip = download.join(&name);
        let mut child = command("gh")
            .args(["release", "download", &tag, "--repo", REPO, "--pattern", &name, "--dir"])
            .arg(&download)
            .stderr(Stdio::piped())
            .spawn()
            .map_err(|e| format!("Could not start gh: {e}"))?;
        let status = loop {
            if let Some(status) = child.try_wait().map_err(|e| e.to_string())? {
                break status;
            }
            let done = std::fs::metadata(&zip).map_or(0, |m| m.len());
            (self.send)(json!({ "ev": "install", "tag": tag, "done": done, "size": size }));
            std::thread::sleep(Duration::from_millis(400));
        };
        let result = if status.success() {
            (self.send)(json!({ "ev": "install", "tag": tag, "done": size, "size": size, "unpacking": true }));
            let tar = std::env::var_os("SystemRoot").ok_or("SystemRoot is not set.")?;
            // Windows' own tar, which reads zip files.
            let tar = PathBuf::from(tar).join("System32").join("tar.exe");
            game::install(base, &zip, &tag, command(&tar.to_string_lossy()))
        } else {
            let mut error = String::new();
            if let Some(mut stderr) = child.stderr.take() {
                let _ = stderr.read_to_string(&mut error);
            }
            Err(format!("The download failed: {}", error.trim()))
        };
        let _ = std::fs::remove_dir_all(&download);
        result
    }

    fn open_game_folder(&self) -> Reply<()> {
        let base = tools_folder()?;
        game::recover(&base);
        let folder = game::folder(&base);
        std::fs::create_dir_all(&folder).map_err(|e| e.to_string())?;
        open(command("explorer").arg(folder))
    }

    /// Lists the worktrees, then the branches, and measures each worktree while the page already shows them.
    fn scan(self: Arc<Self>) -> Reply<()> {
        let scan = self.scans.fetch_add(1, Ordering::SeqCst) + 1;
        let trees = self.script_json("prune-worktrees.ps1")?;
        (self.send)(json!({ "ev": "scan", "trees": trees }));
        let paths = trees.as_array().into_iter().flatten().filter_map(|t| t["Path"].as_str()).map(PathBuf::from);
        let queue = Arc::new(Mutex::new(paths.collect::<Vec<_>>().into_iter()));
        for _ in 0..4 {
            let (app, queue) = (self.clone(), queue.clone());
            std::thread::spawn(move || {
                loop {
                    let Some(path) = queue.lock().unwrap().next() else { break };
                    let bytes = folder_size(&path, &|| app.scans.load(Ordering::SeqCst) == scan);
                    let Some(bytes) = bytes else { break };
                    (app.send)(json!({ "ev": "size", "path": path.to_string_lossy(), "bytes": bytes }));
                }
            });
        }
        // After the worktrees, not beside them: two fetches at once can fail on a locked ref.
        match self.script_json("prune-branches.ps1") {
            Ok(found) => (self.send)(json!({ "ev": "branches", "found": found })),
            Err(error) => (self.send)(json!({ "ev": "error", "cmd": "branches", "message": error })),
        }
        Ok(())
    }

    fn script_json(&self, script: &str) -> Reply<Value> {
        let out = run_script(self.root()?, script, &["-Json"])?;
        // git may warn above the JSON.
        let json = out.lines().rfind(|line| !line.trim().is_empty()).unwrap_or_default();
        serde_json::from_str(json).map_err(|e| format!("Unexpected output: {e}\n{out}"))
    }

    /// Runs a script's -Apply on exactly the lines the page showed and the owner kept ticked. A file, because
    /// hundreds of names do not fit on a command line.
    fn apply(&self, script: &str, approved: &Value) -> Reply<String> {
        let root = self.root()?;
        let lines: Vec<&str> = approved.as_array().into_iter().flatten().filter_map(Value::as_str).collect();
        let list = std::env::temp_dir().join(format!("mossfall-tools-{script}-{}.txt", std::process::id()));
        std::fs::write(&list, lines.join("\n")).map_err(|e| format!("Could not save the approved list: {e}"))?;
        let file = list.to_string_lossy();
        let out = run_script(root, script, &["-Apply", "-Approved", &file]);
        let _ = std::fs::remove_file(&list);
        Ok(out?.trim().to_string())
    }

    fn remove(&self, paths: &Value) -> Reply<()> {
        let output = self.apply("prune-worktrees.ps1", paths)?;
        (self.send)(json!({ "ev": "removed", "output": output }));
        Ok(())
    }

    fn delete_branches(&self, names: &Value) -> Reply<()> {
        let output = self.apply("prune-branches.ps1", names)?;
        (self.send)(json!({ "ev": "deleted", "output": output }));
        Ok(())
    }

    /// The page has already asked for confirmation.
    fn stop_job(&self, job: &str, pid: u64) -> Reply<()> {
        let state = compute_state()?;
        let label = jobs::stop(&state, job, pid, command("taskkill"))?;
        (self.send)(json!({ "ev": "stopped", "label": label }));
        (self.send)(jobs::snapshot(&state, job));
        Ok(())
    }
}
