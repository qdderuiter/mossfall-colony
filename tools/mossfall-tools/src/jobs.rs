//! The local Blender and Godot jobs, read from the records tools/local-compute.ps1 keeps under
//! %LOCALAPPDATA%\planet-colony-survivor, and stopping one of them.

use crate::win::{self, Process};
use serde_json::{Value, json};
use std::io::{Read, Seek, SeekFrom};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::SystemTime;

/// A running job whose log has not been written to for this long counts as hung.
pub const HUNG_MINUTES: f64 = 10.0;
/// How much of the end of a log the page gets.
const LOG_TAIL: u64 = 32 * 1024;

pub struct Job {
    /// Stays the same while the job does, also when its import step hands over to its run step.
    pub id: String,
    pub label: String,
    lane: String,
    waiting: bool,
    /// Since it started running, or since it was queued.
    minutes: f64,
    /// Since the log was last written; none for a waiting job.
    quiet: Option<f64>,
    pub pid: u32,
    log: Option<PathBuf>,
    /// Held so that the pid cannot move to another process between the check and the stop.
    _process: Process,
}

impl Job {
    pub fn hung(&self) -> bool {
        is_hung(self.quiet)
    }

    fn json(&self) -> Value {
        json!({ "id": self.id, "pid": self.pid, "label": self.label, "lane": self.lane, "waiting": self.waiting,
            "minutes": self.minutes, "quiet": self.quiet, "hung": self.hung() })
    }
}

fn is_hung(quiet: Option<f64>) -> bool {
    quiet.is_some_and(|minutes| minutes >= HUNG_MINUTES)
}

/// Seconds on a calendar clock for "2026-12-25T13:01:02". Only differences mean anything.
fn seconds(stamp: &str) -> Option<i64> {
    let number = |from: usize, to: usize| stamp.get(from..to)?.parse::<i64>().ok();
    let (year, month, day) = (number(0, 4)?, number(5, 7)?, number(8, 10)?);
    // Days since a fixed date, with the year starting in March so the leap day comes last.
    let (year, month) = if month > 2 { (year, month - 3) } else { (year - 1, month + 9) };
    let days = 365 * year + year / 4 - year / 100 + year / 400 + (153 * month + 2) / 5 + day;
    Some(days * 86400 + number(11, 13)? * 3600 + number(14, 16)? * 60 + number(17, 19)?)
}

/// Whether a running record still describes this process. It must be the recorded program, started between the
/// job's start and the moment the script recorded its pid; a later process with a reused pid started after that.
fn same_running(record: &Value, image: &Path, created: &str) -> bool {
    let recorded = record["exe"].as_str().map(Path::new).and_then(Path::file_name);
    let same_program = recorded.zip(image.file_name()).is_some_and(|(a, b)| a.eq_ignore_ascii_case(b));
    let time = |key: &str| record[key].as_str().and_then(seconds);
    let (Some(from), Some(to), Some(at)) = (time("started"), time("updated"), seconds(created)) else { return false };
    same_program && from - 2 <= at && at <= to + 2
}

/// Whether a waiting record still describes this process: it names the exact start time.
fn same_waiting(record: &Value, created: u64) -> bool {
    record["procStart"].as_str().and_then(|t| t.parse::<u64>().ok()) == Some(created)
}

/// The JSON records in a folder. PowerShell writes them with a byte order mark.
fn records(folder: &Path) -> Vec<Value> {
    let entries = std::fs::read_dir(folder).into_iter().flatten().flatten();
    entries
        .map(|e| e.path())
        .filter(|p| p.extension().is_some_and(|x| x == "json"))
        .filter_map(|p| std::fs::read_to_string(p).ok())
        .filter_map(|text| serde_json::from_str(text.trim_start_matches('\u{feff}')).ok())
        .collect()
}

/// The running and waiting jobs whose process is still the one that was recorded, running ones first.
pub fn list(state: &Path) -> Vec<Job> {
    let now = win::local_now();
    let since = |stamp: &Value| {
        let from = stamp.as_str().and_then(seconds).zip(seconds(&now));
        from.map_or(0.0, |(from, to)| (to - from).max(0) as f64 / 60.0)
    };
    let job = |record: &Value, waiting: bool| {
        let pid = u32::try_from(record["pid"].as_u64()?).ok()?;
        let process = Process::open(pid)?;
        let same = if waiting {
            same_waiting(record, process.created)
        } else {
            record["state"] == "running" && same_running(record, &process.image, &process.created_local)
        };
        if !same {
            return None;
        }
        let text = |key: &str| record[key].as_str().unwrap_or_default().to_string();
        let started = &record[if waiting { "queued" } else { "started" }];
        let minutes = since(started);
        let log = (!waiting).then(|| PathBuf::from(text("logPath")));
        let quiet = log.as_ref().map(|path| {
            let written = std::fs::metadata(path).and_then(|m| m.modified()).ok();
            let age = written.and_then(|at| SystemTime::now().duration_since(at).ok());
            age.map_or(minutes, |age| age.as_secs_f64() / 60.0)
        });
        let place = if waiting { format!("wait-{pid}") } else { text("slot") };
        let id = format!("{place}|{}", started.as_str().unwrap_or_default());
        Some(Job { id, label: text("label"), lane: text("lane"), waiting, minutes, quiet, pid, log, _process: process })
    };
    let running = records(&state.join("slots"));
    let waiting = records(&state.join("waiting"));
    let mut jobs: Vec<Job> = running.iter().filter_map(|r| job(r, false)).collect();
    jobs.extend(waiting.iter().filter_map(|r| job(r, true)));
    jobs.sort_by(|a, b| (a.waiting, &a.id).cmp(&(b.waiting, &b.id)));
    jobs
}

/// The end of a job's log.
fn tail(path: &Path) -> String {
    let read = || -> std::io::Result<Vec<u8>> {
        let mut file = std::fs::File::open(path)?;
        let from = file.metadata()?.len().saturating_sub(LOG_TAIL);
        file.seek(SeekFrom::Start(from))?;
        let mut bytes = Vec::new();
        file.read_to_end(&mut bytes)?;
        Ok(bytes)
    };
    match read() {
        Ok(bytes) => String::from_utf8_lossy(&bytes).trim_end().to_string(),
        Err(error) => format!("Could not read the log: {error}"),
    }
}

/// What the page shows: every job, and the log of the chosen one, or of the first when that one is gone.
pub fn snapshot(state: &Path, chosen: &str) -> Value {
    let jobs = list(state);
    let shown = jobs.iter().find(|j| j.id == chosen).or(jobs.first());
    let log = shown.map(|j| match &j.log {
        Some(path) => tail(path),
        None => format!("Waiting for the {} lane.", j.lane),
    });
    json!({ "ev": "jobs", "jobs": jobs.iter().map(Job::json).collect::<Vec<_>>(), "job": shown.map(|j| &j.id), "log": log })
}

/// The log file of a listed job.
pub fn log_of(state: &Path, id: &str) -> Result<PathBuf, String> {
    let job = list(state).into_iter().find(|j| j.id == id);
    job.and_then(|j| j.log).ok_or_else(|| "That job has ended.".into())
}

/// Ends the chosen job's process tree. The job is looked up again, so only a process that is still that job, with
/// the pid the page asked about, is ended.
pub fn stop(state: &Path, id: &str, pid: u64, mut taskkill: Command) -> Result<String, String> {
    let job = list(state)
        .into_iter()
        .find(|j| j.id == id && u64::from(j.pid) == pid)
        .ok_or("That job has ended or moved on, so nothing was stopped.")?;
    let out = taskkill
        .args(["/T", "/F", "/PID", &job.pid.to_string()])
        .output()
        .map_err(|e| format!("Could not start taskkill: {e}"))?;
    if !out.status.success() {
        return Err(format!("Could not stop {}: {}", job.label, String::from_utf8_lossy(&out.stderr).trim()));
    }
    Ok(job.label)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::process::{Child, Stdio};

    #[test]
    fn a_job_is_hung_after_ten_quiet_minutes() {
        assert!(!is_hung(Some(9.9)));
        assert!(is_hung(Some(10.0)));
        // A waiting job prints nothing and is not hung.
        assert!(!is_hung(None));
    }

    #[test]
    fn calendar_seconds_cross_days_and_leap_years() {
        let gap = |a: &str, b: &str| seconds(b).unwrap() - seconds(a).unwrap();
        assert_eq!(gap("2026-12-31T23:59:59", "2027-01-01T00:00:01"), 2);
        assert_eq!(gap("2028-02-28T00:00:00", "2028-03-01T00:00:00"), 2 * 86400);
    }

    #[test]
    fn a_reused_pid_is_not_the_recorded_job() {
        let record = json!({ "exe": r"C:\g\godot.exe", "started": "2026-12-25T10:00:00", "updated": "2026-12-25T10:00:30" });
        let image = Path::new(r"D:\other\Godot.exe");
        assert!(same_running(&record, image, "2026-12-25T10:00:29"));
        assert!(!same_running(&record, image, "2026-12-25T10:05:00"), "started after the pid was recorded");
        assert!(!same_running(&record, image, "2026-12-25T09:00:00"), "older than the job");
        assert!(!same_running(&record, Path::new(r"C:\x\notepad.exe"), "2026-12-25T10:00:29"));
        assert!(same_waiting(&json!({ "procStart": "133790000000000001" }), 133790000000000001));
        assert!(!same_waiting(&json!({ "procStart": "133790000000000001" }), 133790000000000002));
    }

    /// Stands in for a job: a cmd with a child of its own, and the record the script would write for it.
    fn waiting_job(state: &Path, name: &str, off_by: u64) -> Child {
        let child = Command::new("cmd")
            .args(["/c", "ping -n 60 127.0.0.1"])
            .stdout(Stdio::null())
            .spawn()
            .unwrap();
        let started = Process::open(child.id()).unwrap().created + off_by;
        let record = json!({ "label": name, "lane": "general", "pid": child.id(), "procStart": started.to_string(),
            "queued": win::local_now() });
        std::fs::create_dir_all(state.join("waiting")).unwrap();
        std::fs::write(state.join("waiting").join(format!("{}.json", child.id())), format!("\u{feff}{record}")).unwrap();
        child
    }

    #[test]
    fn stop_ends_only_the_chosen_job_and_only_while_it_is_that_job() {
        let state = std::env::temp_dir().join(format!("mossfall tools jöbs {}", std::process::id()));
        let _ = std::fs::remove_dir_all(&state);
        let mut chosen = waiting_job(&state, "chosen", 0);
        let mut other = waiting_job(&state, "other", 0);
        let mut stale = waiting_job(&state, "stale", 1);
        let jobs = list(&state);
        let labels: Vec<&str> = jobs.iter().map(|j| j.label.as_str()).collect();
        assert!(labels.contains(&"chosen") && labels.contains(&"other") && !labels.contains(&"stale"), "{labels:?}");
        let id = |label: &str| jobs.iter().find(|j| j.label == label).unwrap().id.clone();
        let (chosen_id, pid) = (id("chosen"), u64::from(chosen.id()));
        drop(jobs);

        assert!(stop(&state, &chosen_id, u64::from(other.id()), Command::new("taskkill")).is_err());
        assert!(stop(&state, "wait-0|never", pid, Command::new("taskkill")).is_err());
        assert!(chosen.try_wait().unwrap().is_none());
        assert_eq!(stop(&state, &chosen_id, pid, Command::new("taskkill")).unwrap(), "chosen");
        chosen.wait().unwrap();
        assert!(other.try_wait().unwrap().is_none());
        assert!(stale.try_wait().unwrap().is_none());

        for child in [&mut other, &mut stale] {
            let _ = Command::new("taskkill").args(["/T", "/F", "/PID", &child.id().to_string()]).output();
            let _ = child.wait();
        }
        let _ = std::fs::remove_dir_all(&state);
    }
}
