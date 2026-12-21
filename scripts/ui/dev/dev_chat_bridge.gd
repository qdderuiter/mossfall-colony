class_name DevChatBridge extends Node
## Dev-only link from the running game to a T3 Code thread, through the `t3` CLI.
## Sends a message with `t3 thread send <thread> -`, then polls `t3 thread show <thread>` on a slow
## timer, only while a reply is pending, until the thread has a new assistant message and is idle.
## Every CLI call runs on a worker thread, so a slow or missing CLI never stalls a frame.

signal reply_received(text: String)
signal failed(message: String)

const CFG_PATH := "user://dev_chat.cfg"
const CFG_SECTION := "t3"
const CLI_ENV := "T3CODE_CLI_PATH"
const DEFAULT_CLI := "t3"
const POLL_SECONDS := 2.0  # well inside the 5 s the reply may take to show up after the thread finishes
const BUSY_STATE := "running"  # the state word `t3 thread show` prints while an agent turn is in progress
const SHOW_MESSAGES := 5  # latest messages asked of `show`; only the last assistant one is used
const ERROR_MAX_CHARS := 160  # one panel line
const PIPE_CHUNK := 4096  # bytes read from a CLI pipe per step
const PIPE_WAIT_MSEC := 10  # sleep between pipe reads, on the worker thread
const NOT_STARTED := -1  # exit code the runner reports when the CLI could not be launched
const TIMED_OUT := -2  # exit code the runner reports when it had to kill a CLI that did not finish
const CLI_TIMEOUT_SECONDS := 60.0  # a hung `t3` must not keep every later send refused

## (cli: String, args: PackedStringArray, stdin: String) -> {"code": int, "out": String, "err": String}.
## Tests swap this for a stub; `threaded = false` then runs it inline.
var runner: Callable = DevChatBridge.run_process
var threaded := true
var thread_id := ""
var cli_path := DEFAULT_CLI

var _timer := Timer.new()
var _busy := false  # a CLI call is in flight
var _pending := false  # a message was sent and its reply has not shown up yet
var _baseline := {}  # parse_show() of the thread just before the message went out


func _ready() -> void:
	_timer.wait_time = POLL_SECONDS
	_timer.one_shot = false
	_timer.timeout.connect(_poll)
	add_child(_timer)


## True while a message waits for its reply.
func is_pending() -> bool:
	return _pending


## Whether the panel and bridge should exist at all: a debug build with the cfg file present.
## The debug check comes first so a release build never even looks for the file.
static func is_enabled(debug_build: bool, path := CFG_PATH) -> bool:
	return debug_build and FileAccess.file_exists(path)


## Reads thread_id and cli_path from the cfg file. The CLI comes from the file, else T3CODE_CLI_PATH, else `t3` on PATH.
func load_config(path := CFG_PATH) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	thread_id = str(cfg.get_value(CFG_SECTION, "thread_id", "")).strip_edges()
	var from_env := OS.get_environment(CLI_ENV).strip_edges()
	cli_path = str(cfg.get_value(CFG_SECTION, "cli_path", from_env if from_env != "" else DEFAULT_CLI)).strip_edges()


## Why a message cannot be sent right now, or "" when it can.
func refusal() -> String:
	if _busy or _pending:
		return "Still waiting for the last reply."
	if thread_id == "":
		return "No thread_id in user://dev_chat.cfg, see docs/dev-chat.md."
	return ""


func send(text: String) -> void:
	var reason := refusal()
	if reason != "":
		failed.emit(reason)
		return
	_busy = true
	_run(PackedStringArray(["thread", "show", "--messages", str(SHOW_MESSAGES), thread_id]), "", _on_baseline.bind(text))


func _on_baseline(result: Dictionary, text: String) -> void:
	if not _check(result):
		_busy = false
		return
	_baseline = parse_show(result["out"])
	_run(PackedStringArray(["thread", "send", thread_id, "-"]), text, _on_sent)


func _on_sent(result: Dictionary) -> void:
	_busy = false
	if not _check(result):
		return
	_pending = true
	_timer.start()


func _poll() -> void:
	if _busy or not _pending:
		return
	_busy = true
	_run(PackedStringArray(["thread", "show", "--messages", str(SHOW_MESSAGES), thread_id]), "", _on_polled)


func _on_polled(result: Dictionary) -> void:
	_busy = false
	if not _pending:
		return
	if not _check(result):
		_stop_waiting()
		return
	var now := parse_show(result["out"])
	var changed: bool = now["assistant_count"] != _baseline.get("assistant_count", 0) or now["reply"] != _baseline.get("reply", "")
	if now["state"] != BUSY_STATE and changed and now["reply"] != "":
		_stop_waiting()
		reply_received.emit(now["reply"])


func _stop_waiting() -> void:
	_pending = false
	_timer.stop()


## Reports a CLI failure as one line; returns whether the call worked.
func _check(result: Dictionary) -> bool:
	if result["code"] == 0:
		return true
	failed.emit(error_line(result, cli_path))
	return false


func _run(args: PackedStringArray, stdin: String, done: Callable) -> void:
	if not threaded:
		done.call(runner.call(cli_path, args, stdin))
		return
	var job := func() -> void:
		var result: Dictionary = runner.call(cli_path, args, stdin)
		done.call_deferred(result)
	WorkerThreadPool.add_task(job)


## One panel line for a failed call: why it could not start, or the CLI's own first complaint.
static func error_line(result: Dictionary, cli: String) -> String:
	if result["code"] == TIMED_OUT:
		return "The T3 CLI '%s' did not answer within %d s and was stopped." % [cli, int(CLI_TIMEOUT_SECONDS)]
	if result["code"] == NOT_STARTED:
		return "Cannot start the T3 CLI '%s'. Set cli_path in user://dev_chat.cfg or T3CODE_CLI_PATH." % cli
	var detail := str(result["err"]).strip_edges()
	if detail == "":
		detail = str(result["out"]).strip_edges()
	detail = detail.get_slice("\n", 0).left(ERROR_MAX_CHARS)
	return "T3 CLI failed (exit %d)%s" % [result["code"], ": " + detail if detail != "" else ""]


## Reads `t3 thread show` text: line 2 is "<id>  <state>  <provider/model>", then "[role]" headed message blocks.
## Returns {"state": String, "assistant_count": int, "reply": String (the last assistant message)}.
static func parse_show(text: String) -> Dictionary:
	var lines := text.replace("\r", "").split("\n")
	var header := (lines[1] if lines.size() > 1 else "").split(" ", false)
	var state := header[1] if header.size() > 1 else ""
	var count := 0
	var reply := ""
	var in_assistant := false
	for i in range(2, lines.size()):
		var line := lines[i]
		if line.begins_with("[") and line.ends_with("]"):
			in_assistant = line == "[assistant]"
			if in_assistant:
				count += 1
				reply = ""
		elif in_assistant:
			reply += line + "\n"
	return {"state": state, "assistant_count": count, "reply": reply.strip_edges()}


## The real runner: starts the CLI with pipes, feeds it stdin if any, and waits. Blocks, so call it off the main thread.
static func run_process(cli: String, args: PackedStringArray, stdin: String) -> Dictionary:
	var proc := OS.execute_with_pipe(cli, args, false)
	if proc.is_empty():
		return {"code": NOT_STARTED, "out": "", "err": ""}
	var io: FileAccess = proc["stdio"]
	var err_pipe: FileAccess = proc["stderr"]
	if stdin != "":
		io.store_string(stdin)
		# Closing stdio is the only way to send end-of-input, and it ends our read side too, so this
		# call's stdout is never read (`thread send` is judged by its exit code only). If the CLI
		# exits non-zero from a closed stdout, it shows as a failure; that is a known limit.
		io.close()
	var pid: int = proc["pid"]
	var out := PackedByteArray()
	var err := PackedByteArray()
	var running := true
	var deadline := Time.get_ticks_msec() + int(CLI_TIMEOUT_SECONDS * 1000)
	while running:
		if Time.get_ticks_msec() > deadline:
			OS.kill(pid)
			return {"code": TIMED_OUT, "out": "", "err": ""}
		running = OS.is_process_running(pid)  # sampled first, so the reads below drain what it wrote before exiting
		if io.is_open():
			out.append_array(io.get_buffer(PIPE_CHUNK))
		err.append_array(err_pipe.get_buffer(PIPE_CHUNK))
		OS.delay_msec(PIPE_WAIT_MSEC)
	return {"code": OS.get_process_exit_code(pid), "out": out.get_string_from_utf8(), "err": err.get_string_from_utf8()}
