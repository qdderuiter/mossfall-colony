//! Mossfall Tools: cut a release and do small repo chores from one window. See ../README.md.

#![cfg_attr(not(test), windows_subsystem = "windows")]

mod data;
mod game;
mod jobs;
mod tasks;
mod win;

use serde_json::Value;
use std::path::PathBuf;
use std::sync::Arc;
use tao::dpi::LogicalSize;
use tao::event::{Event, WindowEvent};
use tao::event_loop::{ControlFlow, EventLoopBuilder};
use tao::platform::windows::{IconExtWindows, WindowBuilderExtWindows, WindowExtWindows};
use tao::window::{Icon, Theme, WindowBuilder};
use wry::WebViewBuilder;

/// The checkout whose scripts are run: the first argument, or the folder around the current one.
fn repo_root() -> Option<PathBuf> {
    let has_scripts = |dir: &PathBuf| dir.join("tools/release.ps1").is_file();
    if let Some(arg) = std::env::args_os().nth(1) {
        return Some(PathBuf::from(arg)).filter(has_scripts);
    }
    let cwd = std::env::current_dir().ok()?;
    cwd.ancestors().map(PathBuf::from).find(|dir| has_scripts(dir))
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let events = EventLoopBuilder::<Value>::with_user_event().build();
    let proxy = events.create_proxy();
    let app = Arc::new(tasks::App::new(repo_root(), move |message| {
        // Fails only when the window is gone, and then nobody is listening.
        let _ = proxy.send_event(message);
    }));

    let mut builder = WindowBuilder::new()
        .with_title("Mossfall Tools")
        .with_inner_size(LogicalSize::new(880.0, 640.0))
        .with_min_inner_size(LogicalSize::new(640.0, 480.0));
    if let Some(root) = &app.root {
        let icon = Icon::from_path(root.join("assets/branding/icon.ico"), None).ok();
        builder = builder.with_window_icon(icon.clone()).with_taskbar_icon(icon);
    }
    let window = builder.build(&events)?;

    let handler = app.clone();
    let webview = WebViewBuilder::new()
        .with_html(include_str!("ui.html"))
        .with_ipc_handler(move |request| handler.clone().handle(request.body()))
        // The page is built in. Nothing else may load in a window that can publish a release.
        .with_navigation_handler(|url| url.starts_with("data:") || url.starts_with("about:"))
        .build(&window)?;

    let mut notifier = win::Notifier::new(window.hwnd());
    events.run(move |event, _, flow| {
        *flow = ControlFlow::Wait;
        match event {
            Event::UserEvent(message) if message["ev"] == "sky" => {
                window.set_theme(Some(if message["day"] == true { Theme::Light } else { Theme::Dark }));
            }
            Event::UserEvent(message) if message["ev"] == "notify" => {
                let text = |key: &str| message[key].as_str().unwrap_or_default();
                notifier.show(text("title"), text("text"), message["bad"] == true);
            }
            Event::UserEvent(message) => {
                let _ = webview.evaluate_script(&format!("receive({message})"));
            }
            Event::WindowEvent { event: WindowEvent::CloseRequested, .. } => {
                if !app.releasing() || win::confirm_stop(window.hwnd()) {
                    // A release must not carry on without a window to show it.
                    app.stop_release();
                    notifier.remove();
                    *flow = ControlFlow::Exit;
                }
            }
            _ => {}
        }
    });
}
