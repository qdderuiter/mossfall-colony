# Dev chat

Status: active. A development tool, not a player feature. Press `F10` in a running debug build, type a change request and it lands in the T3 Code thread that works on the game. The thread's next reply shows in the same window.

## Setup

1. Find the thread id with `t3 thread list`.
2. Create `user://dev_chat.cfg` (on Windows `%APPDATA%\Godot\app_userdata\Mossfall Colony\dev_chat.cfg`; it lives outside the repo, so no id or path is committed):

```ini
[t3]
thread_id="<thread id>"
cli_path="C:/Users/<you>/.t3/bin/t3.cmd"
```

`cli_path` is optional. Without it the game uses `T3CODE_CLI_PATH`, then `t3` on `PATH`. On Windows `t3` alone is not found, because the CLI is a `.cmd` file: give its full path.

3. Run a debug build (the editor, or `godot --path .`) and press `F10`.

## Use

- `F10` opens and closes the window. Enter sends. Closing the window returns focus to the game.
- The text field takes the keyboard only while it has focus.
- A message is sent with `t3 thread send <thread> -` (text on stdin). While a reply is pending the game runs `t3 thread show <thread>` every 2 s and prints the thread's last assistant message once the thread stops running and that message is new.
- While the field has focus, game keys are locked (`GameSession.typing`, as for rename fields) and they work again when focus leaves or the panel closes. A CLI call that runs past 60 s is killed and shown as one error line. The stdout of `thread send` is not read (closing stdin also closes the read side), so only its exit code counts.
- **Attach screenshot and game context** is on by default. The message then carries the path of a picture of the game (HUD included, chat window hidden) and a block with the world seed, game time, player cell and facing, the cell under the mouse and what is on it, the selected build item, camera zoom, FPS and git commit. Off sends only your text.
- Pictures go to `user://dev_chat/`. The newest 20 are kept; older ones are deleted when the game starts. If a picture cannot be taken or saved, one `!` line says so and the text is sent anyway.
- A missing CLI, a wrong thread id or a failed send prints one `!` line. Nothing blocks: every CLI call runs on a worker thread.

## Limits

- Debug builds with the cfg file only. A release export, or a run without the cfg file, has no window, no bridge and never looks for the file.
- One message at a time: you cannot send again until the reply arrived or an error ended the wait.
- Only the last assistant message is shown. If the agent's new reply is word for word the same as its previous one it is not shown.
- The picture is sent as a file path, so the agent has to run on the same PC. Voice (#527) is a separate ticket.
