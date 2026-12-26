//! Turns the output of git, gh and the repo's scripts into what the page shows. No I/O.

use serde_json::{Value, json};
use std::collections::HashSet;

/// The part of release-please-config.json that decides how notes are grouped.
pub struct Section {
    pub kind: String,
    pub title: String,
    pub hidden: bool,
}

pub fn sections(config: &str) -> Vec<Section> {
    let config: Value = serde_json::from_str(config).unwrap_or_default();
    let list = config["changelog-sections"].as_array().cloned().unwrap_or_default();
    list.iter()
        .map(|s| Section {
            kind: s["type"].as_str().unwrap_or_default().into(),
            title: s["section"].as_str().unwrap_or_default().into(),
            hidden: s["hidden"].as_bool().unwrap_or(false),
        })
        .collect()
}

struct Commit {
    kind: String,
    breaking: bool,
    text: String,
    number: Option<u64>,
}

/// Reads "type(scope)!: text (#12)". Anything else, such as a merge commit, is not a change of its own.
fn parse_commit(message: &str) -> Option<Commit> {
    let subject = message.lines().next()?;
    let (head, text) = subject.split_once(": ")?;
    let breaking = head.ends_with('!') || message.contains("\nBREAKING CHANGE");
    let kind = head.trim_end_matches('!').split('(').next()?;
    if kind.is_empty() || !kind.chars().all(|c| c.is_ascii_lowercase()) {
        return None;
    }
    let numbered = text.strip_suffix(')').and_then(|t| t.rsplit_once(" (#"));
    let (text, number) = match numbered {
        Some((text, n)) if n.parse::<u64>().is_ok() => (text, n.parse().ok()),
        _ => (text, None),
    };
    Some(Commit { kind: kind.into(), breaking, text: text.into(), number })
}

/// The next version, as release-please computes it for this repo (see release-please-config.json).
fn next_version(last: &str, breaking: bool, feature: bool) -> Option<String> {
    let mut parts = last.trim_start_matches('v').split('.').map(|p| p.parse::<u64>().ok());
    let (major, minor, patch) = (parts.next()??, parts.next()??, parts.next()??);
    Some(match (breaking, feature) {
        // Before 1.0 a breaking change raises the minor version and a feature the patch.
        (true, _) if major > 0 => format!("{}.0.0", major + 1),
        (true, _) => format!("0.{}.0", minor + 1),
        (false, true) if major > 0 => format!("{major}.{}.0", minor + 1),
        _ => format!("{major}.{minor}.{}", patch + 1),
    })
}

/// What main holds since the last release: the notes by section, what the notes leave out, and the next version.
pub fn notes(last: &str, messages: &[String], sections: &[Section]) -> Value {
    let commits: Vec<Commit> = messages.iter().filter_map(|m| parse_commit(m)).collect();
    let item = |c: &Commit| json!({ "number": c.number, "text": c.text });
    let shown = |c: &Commit| c.breaking || sections.iter().any(|s| !s.hidden && s.kind == c.kind);
    let groups: Vec<Value> = sections
        .iter()
        .filter(|s| !s.hidden)
        .filter_map(|s| {
            let items: Vec<Value> = commits.iter().filter(|c| c.kind == s.kind).map(item).collect();
            (!items.is_empty()).then(|| json!({ "title": s.title, "items": items }))
        })
        .collect();
    let left_out: Vec<Value> = commits.iter().filter(|c| !shown(c)).map(item).collect();
    let releasable = commits.iter().filter(|c| shown(c)).count();
    let breaking = commits.iter().any(|c| c.breaking);
    let feature = commits.iter().any(|c| c.kind == "feat");
    let next = if releasable > 0 { next_version(last, breaking, feature) } else { None };
    json!({ "last": last, "next": next, "changes": releasable, "groups": groups, "leftOut": left_out })
}

/// The same PRs release.ps1 waits for: no drafts, and not the release or changelog PR.
pub fn open_prs(list: &Value) -> Value {
    let all = list.as_array().cloned().unwrap_or_default();
    let drafts = all.iter().filter(|p| p["isDraft"] == true).count();
    let blocking: Vec<Value> = all
        .into_iter()
        .filter(|p| p["isDraft"] != true)
        .filter(|p| {
            let branch = p["headRefName"].as_str().unwrap_or_default();
            branch != "release-please--branches--main" && branch != "chore/changelog"
        })
        .collect();
    json!({ "blocking": blocking, "drafts": drafts })
}

/// "passed", "failed", "running" or "none" for the newest test run of a commit.
pub fn test_state(runs: &Value) -> &'static str {
    let run = &runs[0];
    if run.is_null() {
        "none"
    } else if run["status"] != "completed" {
        "running"
    } else if run["conclusion"] == "success" {
        "passed"
    } else {
        "failed"
    }
}

/// Remembers which commits of main were seen failing, so each is told about once.
#[derive(Default)]
pub struct TestWatch {
    looked: bool,
    failed: HashSet<String>,
}

impl TestWatch {
    /// Takes the test state of main's head and returns what to notify. The first look only records: a failure
    /// that was there when the window opened is on the screen, it did not just happen.
    pub fn see(&mut self, head: &str, state: &str) -> Option<Value> {
        let first = !std::mem::replace(&mut self.looked, true);
        let new = state == "failed" && self.failed.insert(head.into());
        let short = head.get(..8).unwrap_or(head);
        (new && !first).then(|| notification("Tests on main failed", &format!("Commit {short}"), true))
    }
}

fn notification(title: &str, text: &str, bad: bool) -> Value {
    json!({ "ev": "notify", "title": title, "text": text, "bad": bad })
}

/// What to notify when release.ps1 ends. Stopping it and finding nothing to release are not news.
pub fn release_notification(end: &Value) -> Option<Value> {
    let tag = end["tag"].as_str().unwrap_or("The release");
    match end["state"].as_str()? {
        "done" => Some(notification(&format!("{tag} is released"), "The downloads are on GitHub.", false)),
        "failed" => Some(notification("The release failed", "Mossfall Tools shows why.", true)),
        _ => None,
    }
}

#[derive(Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Debug)]
pub enum Step {
    WaitPrs,
    Tests,
    Prepare,
    Merge,
    ReleaseTests,
    Build,
}

/// Follows the progress lines of release.ps1. A step never goes back: the tests of main are checked again
/// after step 1, and that belongs to the step that is running.
pub fn next_step(current: Step, line: &str) -> Step {
    let seen = if line.contains("open PR(s)") {
        Step::WaitPrs
    } else if line.contains("waiting for the tests on main") {
        if current >= Step::Merge { Step::ReleaseTests } else { Step::Tests }
    } else if line.starts_with("Step 1:") {
        Step::Prepare
    } else if line.starts_with("Step 2:") {
        Step::Merge
    } else if line.starts_with("Step 3:") {
        Step::Build
    } else {
        current
    };
    seen.max(current)
}

/// Removes the colour codes PowerShell 7 writes around errors and table headers.
pub fn plain(line: &str) -> String {
    let mut out = String::new();
    let mut chars = line.chars();
    while let Some(c) = chars.next() {
        if c == '\u{1b}' {
            for c in chars.by_ref() {
                if c.is_ascii_alphabetic() {
                    break;
                }
            }
        } else {
            out.push(c);
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    const CONFIG: &str = include_str!("../../../release-please-config.json");

    fn messages(list: &[&str]) -> Vec<String> {
        list.iter().map(|m| m.to_string()).collect()
    }

    #[test]
    fn notes_are_grouped_as_release_please_groups_them() {
        let commits = messages(&[
            "fix(world): stop the flicker (#942)",
            "feat(world): geothermal vents (#242)",
            "chore(repo): rename the game (#852)",
            "Merge branch 'main'",
        ]);
        let notes = notes("v1.3.0", &commits, &sections(CONFIG));
        assert_eq!(notes["next"], "1.4.0");
        assert_eq!(notes["changes"], 2);
        assert_eq!(notes["groups"][0]["title"], "Features");
        assert_eq!(notes["groups"][0]["items"][0], json!({ "number": 242, "text": "geothermal vents" }));
        assert_eq!(notes["groups"][1]["title"], "Fixes");
        assert_eq!(notes["leftOut"][0]["number"], 852);
    }

    #[test]
    fn only_hidden_changes_release_nothing() {
        let notes = notes("v1.3.0", &messages(&["chore: tidy (#1)", "ci: cache (#2)"]), &sections(CONFIG));
        assert!(notes["next"].is_null());
    }

    #[test]
    fn versions_follow_the_change() {
        assert_eq!(next_version("v1.3.0", false, false).unwrap(), "1.3.1");
        assert_eq!(next_version("v1.3.2", false, true).unwrap(), "1.4.0");
        assert_eq!(next_version("v1.3.2", true, true).unwrap(), "2.0.0");
        assert_eq!(next_version("v0.2.1", false, true).unwrap(), "0.2.2");
        assert!(parse_commit("feat!: new saves").unwrap().breaking);
    }

    #[test]
    fn drafts_and_bot_branches_do_not_hold_a_release_up() {
        let list = json!([
            { "number": 1, "isDraft": false, "headRefName": "feat/1" },
            { "number": 2, "isDraft": true, "headRefName": "feat/2" },
            { "number": 3, "isDraft": false, "headRefName": "chore/changelog" },
        ]);
        let open = open_prs(&list);
        assert_eq!(open["blocking"].as_array().unwrap().len(), 1);
        assert_eq!(open["drafts"], 1);
    }

    #[test]
    fn test_states() {
        assert_eq!(test_state(&json!([])), "none");
        assert_eq!(test_state(&json!([{ "status": "in_progress", "conclusion": "" }])), "running");
        assert_eq!(test_state(&json!([{ "status": "completed", "conclusion": "success" }])), "passed");
        assert_eq!(test_state(&json!([{ "status": "completed", "conclusion": "cancelled" }])), "failed");
    }

    #[test]
    fn release_output_moves_the_steps_forward_only() {
        let lines = [
            ("12:00 waiting for 2 open PR(s):", Step::WaitPrs),
            ("12:01 waiting for the tests on main (aaaaaaaa)", Step::Tests),
            ("Step 1: preparing the release PR", Step::Prepare),
            ("12:05 waiting for the tests on main (aaaaaaaa)", Step::Prepare),
            ("Step 2: merging #5 'chore(main): release 1.4.0'", Step::Merge),
            ("12:09 waiting for the tests on main (bbbbbbbb)", Step::ReleaseTests),
            ("Step 3: tagging and building", Step::Build),
        ];
        let mut step = Step::WaitPrs;
        for (line, expected) in lines {
            step = next_step(step, line);
            assert_eq!(step, expected, "{line}");
        }
    }

    #[test]
    fn failing_tests_are_told_once_per_commit() {
        let mut watch = TestWatch::default();
        assert!(watch.see("aaaaaaaaaa", "passed").is_none());
        assert!(watch.see("bbbbbbbbbb", "running").is_none());
        assert_eq!(watch.see("bbbbbbbbbb", "failed").unwrap()["text"], "Commit bbbbbbbb");
        assert!(watch.see("bbbbbbbbbb", "failed").is_none());
        assert!(watch.see("bbbbbbbbbb", "running").is_none());
        assert!(watch.see("bbbbbbbbbb", "failed").is_none());
        assert!(watch.see("cccccccccc", "failed").is_some());
    }

    #[test]
    fn a_failure_already_there_at_start_is_not_news() {
        let mut watch = TestWatch::default();
        assert!(watch.see("aaaaaaaaaa", "failed").is_none());
        assert!(watch.see("aaaaaaaaaa", "failed").is_none());
    }

    #[test]
    fn a_release_is_told_when_it_ends_released_or_failed() {
        let done = release_notification(&json!({ "state": "done", "tag": "v1.4.0" })).unwrap();
        assert_eq!(done["title"], "v1.4.0 is released");
        assert_eq!(done["bad"], false);
        assert_eq!(release_notification(&json!({ "state": "failed" })).unwrap()["bad"], true);
        assert!(release_notification(&json!({ "state": "stopped" })).is_none());
        assert!(release_notification(&json!({ "state": "nothing" })).is_none());
    }

    #[test]
    fn colour_codes_are_removed() {
        assert_eq!(plain("\u{1b}[31;1mfailed\u{1b}[0m"), "failed");
    }
}
