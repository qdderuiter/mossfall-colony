//! The installed game: one fixed folder, replaced as a whole. Saves live in Godot's own user folder and are
//! never touched.

use std::path::{Path, PathBuf};
use std::process::Command;

/// Holds the installed release's tag, inside the game folder so the two always move together.
const VERSION: &str = "version.txt";

/// `<base>\game`, with `base` being %LOCALAPPDATA%\mossfall-tools.
pub fn folder(base: &Path) -> PathBuf {
    base.join("game")
}

/// The game's program. The release zip may put it in a folder, and a debug console wrapper is not it.
pub fn program(folder: &Path) -> Option<PathBuf> {
    let mut entries: Vec<PathBuf> = std::fs::read_dir(folder).ok()?.flatten().map(|e| e.path()).collect();
    entries.sort();
    let is_game = |p: &&PathBuf| {
        let name = p.file_name().unwrap_or_default().to_string_lossy().to_lowercase();
        p.is_file() && name.ends_with(".exe") && !name.ends_with(".console.exe")
    };
    entries.iter().find(is_game).cloned().or_else(|| entries.iter().filter(|p| p.is_dir()).find_map(|p| program(p)))
}

/// Puts the old install back if a swap was cut off between its two renames.
pub fn recover(base: &Path) {
    let (game, old) = (folder(base), base.join("game-old"));
    if !game.exists() && old.exists() {
        let _ = std::fs::rename(old, game);
    }
}

/// The installed tag, if there is a game to start.
pub fn installed(base: &Path) -> Option<String> {
    recover(base);
    let game = folder(base);
    program(&game)?;
    let tag = std::fs::read_to_string(game.join(VERSION)).ok()?;
    Some(tag.trim().to_string()).filter(|tag| !tag.is_empty())
}

/// Unpacks a release zip beside the install and only then swaps it in. Any failure leaves the old install.
pub fn install(base: &Path, zip: &Path, tag: &str, mut tar: Command) -> Result<(), String> {
    recover(base);
    let (game, fresh, old) = (folder(base), base.join("game-new"), base.join("game-old"));
    let _ = std::fs::remove_dir_all(&fresh);
    let mut unpacked = || -> Result<(), String> {
        std::fs::create_dir_all(&fresh).map_err(|e| e.to_string())?;
        let out = tar.arg("-xf").arg(zip).arg("-C").arg(&fresh).output().map_err(|e| format!("Could not start tar: {e}"))?;
        if !out.status.success() {
            return Err(format!("Could not unpack: {}", String::from_utf8_lossy(&out.stderr).trim()));
        }
        program(&fresh).ok_or("The download holds no program.")?;
        std::fs::write(fresh.join(VERSION), tag).map_err(|e| e.to_string())
    };
    let done = unpacked().and_then(|()| {
        let _ = std::fs::remove_dir_all(&old);
        if game.exists() {
            std::fs::rename(&game, &old).map_err(|e| format!("Close the game and try again: {e}"))?;
        }
        std::fs::rename(&fresh, &game).map_err(|e| {
            let _ = std::fs::rename(&old, &game);
            format!("Could not put the new version in place: {e}")
        })
    });
    let _ = std::fs::remove_dir_all(if done.is_ok() { &old } else { &fresh });
    done
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Windows' own tar, which reads and writes zip files; a GNU tar on the PATH does not.
    fn tar() -> Command {
        Command::new(Path::new(&std::env::var_os("SystemRoot").unwrap()).join("System32/tar.exe"))
    }

    fn zip_with(base: &Path, name: &str, file: &str, content: &str) -> PathBuf {
        let source = base.join(format!("source-{name}/Mossfall Colony"));
        std::fs::create_dir_all(&source).unwrap();
        std::fs::write(source.join(file), content).unwrap();
        let zip = base.join(format!("{name}.zip"));
        let status = tar().arg("-a").arg("-cf").arg(&zip).arg("-C").arg(source.parent().unwrap()).arg(".").status();
        assert!(status.unwrap().success());
        zip
    }

    #[test]
    fn a_new_version_replaces_the_old_one_and_a_failed_one_does_not() {
        let base = std::env::temp_dir().join(format!("mossfall tools gäme {}", std::process::id()));
        let _ = std::fs::remove_dir_all(&base);
        std::fs::create_dir_all(&base).unwrap();
        assert_eq!(installed(&base), None);
        let content = |base: &Path| std::fs::read_to_string(program(&folder(base)).unwrap()).unwrap();

        install(&base, &zip_with(&base, "one", "MossfallColony.exe", "1"), "v1.4.0", tar()).unwrap();
        assert_eq!((installed(&base).as_deref(), content(&base).as_str()), (Some("v1.4.0"), "1"));

        let broken = base.join("broken.zip");
        std::fs::write(&broken, "not a zip").unwrap();
        for bad in [broken, base.join("missing.zip"), zip_with(&base, "empty", "readme.txt", "no program")] {
            assert!(install(&base, &bad, "v1.5.0", tar()).is_err(), "{bad:?}");
            assert_eq!((installed(&base).as_deref(), content(&base).as_str()), (Some("v1.4.0"), "1"));
        }

        install(&base, &zip_with(&base, "two", "MossfallColony.exe", "2"), "v1.5.0", tar()).unwrap();
        assert_eq!((installed(&base).as_deref(), content(&base).as_str()), (Some("v1.5.0"), "2"));
        assert!(!base.join("game-old").exists() && !base.join("game-new").exists());

        // Cut off between the two renames.
        std::fs::rename(folder(&base), base.join("game-old")).unwrap();
        assert_eq!(installed(&base).as_deref(), Some("v1.5.0"));
        std::fs::remove_dir_all(&base).unwrap();
    }
}
