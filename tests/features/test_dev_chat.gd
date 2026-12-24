extends "res://tests/test_base.gd"
## F10 dev chat to T3: gating, send and reply, error lines, idle cost. A stub replaces the t3 CLI.

const TEST_CFG := TEST_SAVE_DIR + "/dev_chat.cfg"
const THREAD := "thread-1"
const SHOT_DIR := TEST_SAVE_DIR + "/dev_chat"
const SHOW_IDLE := "Title\nthread-1  waiting  claudeAgent/claude-sonnet-5-5\nbranch  path\n\n[assistant]\nold reply\n"
const SHOW_BUSY := "Title\nthread-1  running  claudeAgent/claude-sonnet-5-5\nbranch  path\n\n[assistant]\nold reply\n"
const SHOW_DONE := "Title\nthread-1  waiting  claudeAgent/claude-sonnet-5-5\nbranch  path\n\n[assistant]\nold reply\n\n[user]\nmake it blue\n\n[assistant]\nDone, it is blue now.\n"


## Records every CLI call and answers `show` with `show_output`, `send` with `send_result`.
class StubCli extends RefCounted:
	var calls: Array[Dictionary] = []
	var show_output := ""
	var send_result := {"code": 0, "out": "", "err": ""}
	var show_result_override := {}

	func run(cli: String, args: PackedStringArray, stdin: String) -> Dictionary:
		calls.append({"cli": cli, "args": args, "stdin": stdin})
		if args[1] == "send":
			return send_result
		if not show_result_override.is_empty():
			return show_result_override
		return {"code": 0, "out": show_output, "err": ""}


func run() -> bool:
	_test_gating()
	_test_toggle()
	_test_send_and_reply()
	_test_errors()
	_test_idle_cost()
	_test_typing_lock()
	_test_map_close_keeps_chat_lock()
	_test_refused_send()
	_test_timeout()
	await _test_attachments()
	_test_clean_up()
	return true


func _write_cfg() -> void:
	DirAccess.make_dir_recursive_absolute(TEST_SAVE_DIR)
	var cfg := ConfigFile.new()
	cfg.set_value(DevChatBridge.CFG_SECTION, "thread_id", THREAD)
	cfg.set_value(DevChatBridge.CFG_SECTION, "cli_path", "t3-stub")
	cfg.save(TEST_CFG)


func _new_chat(stub: StubCli) -> DevChat:
	_write_cfg()
	var chat := DevChat.attach(self, true, TEST_CFG)
	chat.bridge.runner = stub.run
	chat.bridge.threaded = false
	chat._attach.button_pressed = false  # text only, but for the tests about attachments
	return chat


func _test_gating() -> void:
	var tag := "dev chat: "
	_write_cfg()
	var debug_chat := DevChat.attach(self, true, TEST_CFG)
	check(debug_chat != null and debug_chat.get_parent() == self, tag + "a debug build with the cfg file gets the panel")
	check(debug_chat.bridge.thread_id == THREAD and debug_chat.bridge.cli_path == "t3-stub", tag + "thread id and CLI path come from the cfg file")
	debug_chat.queue_free()
	check(DevChat.attach(self, false, TEST_CFG) == null, tag + "a release build has no panel even with the cfg file")
	check(DevChat.attach(self, true, TEST_SAVE_DIR + "/missing_dev_chat.cfg") == null, tag + "no panel without the cfg file")
	DirAccess.remove_absolute(TEST_CFG)


func _test_toggle() -> void:
	var tag := "dev chat: "
	var chat := _new_chat(StubCli.new())
	check(not chat.visible, tag + "starts closed")
	var f10 := InputEventKey.new()
	f10.keycode = KEY_F10
	f10.pressed = true
	chat._unhandled_key_input(f10)
	check(chat.visible, tag + "F10 opens the panel")
	chat._unhandled_key_input(f10)
	check(not chat.visible, tag + "F10 closes it again")
	chat.queue_free()


func _test_send_and_reply() -> void:
	var tag := "dev chat: "
	var stub := StubCli.new()
	stub.show_output = SHOW_IDLE
	var chat := _new_chat(stub)
	chat._on_submitted("make it blue")
	var sent: Dictionary = stub.calls.back()
	check(sent["args"] == PackedStringArray(["thread", "send", THREAD, "-"]) and sent["stdin"] == "make it blue" and sent["cli"] == "t3-stub", tag + "a typed message goes to `t3 thread send <thread> -` on stdin")
	check(chat.log_lines == ["you: make it blue"], tag + "the message shows in the panel")
	stub.show_output = SHOW_BUSY
	chat.bridge._poll()
	check(chat.bridge.is_pending() and chat.log_lines.size() == 1, tag + "no reply shows while the thread is still running")
	stub.show_output = SHOW_DONE
	chat.bridge._poll()
	check(chat.log_lines.back() == "t3: Done, it is blue now." and not chat.bridge.is_pending(), tag + "the finished reply shows in the panel")
	var calls_before := stub.calls.size()
	chat.bridge._poll()
	check(stub.calls.size() == calls_before, tag + "polling stops once the reply arrived")
	chat.queue_free()


func _test_errors() -> void:
	var tag := "dev chat: "
	var stub := StubCli.new()
	var chat := _new_chat(stub)
	stub.show_result_override = {"code": DevChatBridge.NOT_STARTED, "out": "", "err": ""}
	chat._on_submitted("hello")
	check(chat.log_lines.size() == 2 and chat.log_lines[1].begins_with("! Cannot start the T3 CLI 't3-stub'"), tag + "a missing CLI shows one error line")
	stub.show_result_override = {"code": 1, "out": "", "err": "Thread not found: thread-1\nstack trace"}
	chat._on_submitted("hello again")
	check(chat.log_lines.size() == 4 and chat.log_lines[3] == "! T3 CLI failed (exit 1): Thread not found: thread-1", tag + "a wrong thread id shows one error line")
	check(stub.calls.all(func(c: Dictionary) -> bool: return c["args"][1] != "send"), tag + "nothing was sent to a thread that does not exist")
	stub.show_result_override = {}
	stub.show_output = SHOW_IDLE
	stub.send_result = {"code": 2, "out": "", "err": "thread is busy"}
	chat._on_submitted("third try")
	check(chat.log_lines.size() == 6 and chat.log_lines[5] == "! T3 CLI failed (exit 2): thread is busy" and not chat.bridge.is_pending(), tag + "a failed send shows one error line and waits for no reply")
	chat.queue_free()


func _test_idle_cost() -> void:
	var tag := "dev chat: "
	var chat := _new_chat(StubCli.new())
	check(not chat.is_processing() and not chat.bridge.is_processing() and chat.bridge.get_child(0).is_stopped(), tag + "a closed panel has no per-frame work and no running timer")
	chat.queue_free()


func _test_typing_lock() -> void:
	var tag := "dev chat: "
	var chat := _new_chat(StubCli.new())
	chat.set_open(true)
	check(GameSession.typing, tag + "an open panel locks game input while its field has focus (player.gd ignores keys then)")
	chat._input.release_focus()
	check(not GameSession.typing, tag + "keys work again once focus leaves the field")
	chat.set_open(true)
	chat.set_open(false)
	check(not GameSession.typing, tag + "keys work again once the panel closes")
	chat.queue_free()


func _test_map_close_keeps_chat_lock() -> void:
	var tag := "dev chat: "
	var chat := _new_chat(StubCli.new())
	var map := WorldMap.new()
	add_child(map)
	map.open(null, null)
	chat.set_open(true)
	map.close()
	check(GameSession.typing and chat._input.has_focus(), tag + "closing the world map while the chat has focus keeps the typing lock")
	chat.set_open(false)
	map.open(null, null)
	map._name_edit.grab_focus()
	check(GameSession.typing, tag + "the map's own name field locks game input")
	map.close()
	check(not GameSession.typing, tag + "closing the map clears the lock its own field held")
	chat.set_open(true)
	map.open(null, null)
	map._name_edit.grab_focus()
	chat.set_open(false)
	check(GameSession.typing, tag + "hiding the chat keeps the lock held by the map's name field")
	map.close()
	map.queue_free()
	chat.queue_free()


func _test_refused_send() -> void:
	var tag := "dev chat: "
	var stub := StubCli.new()
	stub.show_output = SHOW_IDLE
	var chat := _new_chat(stub)
	chat._on_submitted("first")
	chat._input.text = "second"
	chat._on_submitted("second")
	check(chat._input.text == "second" and chat.log_lines == ["you: first", "! Still waiting for the last reply."], tag + "a refused send keeps the text and logs one error line, no echo")
	chat.queue_free()


func _test_timeout() -> void:
	var tag := "dev chat: "
	var stub := StubCli.new()
	stub.show_result_override = {"code": DevChatBridge.TIMED_OUT, "out": "", "err": ""}
	var chat := _new_chat(stub)
	chat._on_submitted("hello")
	check(chat.log_lines.size() == 2 and chat.log_lines[1] == "! The T3 CLI 't3-stub' did not answer within 60 s and was stopped.", tag + "a CLI that hit the time limit shows one error line")
	stub.show_result_override = {}
	stub.show_output = SHOW_IDLE
	chat._on_submitted("again")
	check(stub.calls.back()["args"][1] == "send" and chat.bridge.is_pending(), tag + "after a timeout the next message is sent, the bridge is not stuck busy")
	chat.queue_free()


## #528: what goes along with a message.
func _test_attachments() -> void:
	var tag := "dev chat: "
	var main := await _fresh_run()
	var world: World = main.world
	var player := DevChatContext.local_player(main)
	var stub := StubCli.new()
	stub.show_output = SHOW_IDLE
	var chat := _new_chat(stub)
	check(_default_attach(), tag + "the attach checkbox starts on")
	chat.set_open(true)
	chat.run = main
	chat.shot_dir = SHOT_DIR
	var seen_alpha: Array[float] = []
	chat.grab = func() -> Image:
		seen_alpha.append(chat._panel.modulate.a)
		return Image.create_empty(8, 8, false, Image.FORMAT_RGB8)
	player.placing_id = "smelter"
	player.facing = Vector2.RIGHT

	chat._attach.button_pressed = true
	await chat._on_submitted("make this bigger")
	var sent: String = stub.calls.back()["stdin"]
	var path := sent.get_slice("Screenshot: ", 1).get_slice("\n", 0)
	check(sent.begins_with("make this bigger\n\nScreenshot: ") and FileAccess.file_exists(path) and seen_alpha == ([0.0] as Array[float])
		and chat._panel.modulate.a == 1.0 and chat._input.has_focus(), tag + "a message carries the path of a screenshot taken without the panel (%s)" % path)
	var cell := world.cell_of(player.global_position)
	var wanted: Array[String] = ["- world seed: 42", "- game time: Day 1", "- player cell: %s, facing (1, 0)" % cell, "- hovered cell: ",
		"- selected build item: smelter", "- camera zoom: %.2f" % main.camera.zoom, "- FPS: ", "- git commit: "]
	var missing := wanted.filter(func(line: String) -> bool: return not sent.contains(line))
	check(missing.is_empty(), tag + "the context block has every field %s" % [missing])
	var deposit: Vector2i = world.gen.deposits.keys()[0]
	check(DevChatContext.what_is_on(world, world.gen.spawn_cell) == "building crash_pod"
		and DevChatContext.what_is_on(world, deposit) == "deposit %s" % world.gen.deposits[deposit].type, tag + "the hovered cell names its building or deposit")

	chat.bridge._stop_waiting()
	chat.grab = func() -> Image: return null
	var lines := chat.log_lines.size()
	await chat._on_submitted("and this")
	sent = stub.calls.back()["stdin"]
	check(chat.log_lines.size() == lines + 2 and chat.log_lines.back() == "! " + DevChat.NO_SHOT and sent.begins_with("and this\n\nGame context"),
		tag + "a failed screenshot shows one error line and the text is still sent")

	chat.bridge._stop_waiting()
	chat._attach.button_pressed = false
	chat._on_submitted("just words")
	check(stub.calls.back()["stdin"] == "just words", tag + "with the checkbox off only the text is sent")
	check(DevChatContext.block(null, Vector2.ZERO).contains("- run: none"), tag + "in the menus the context says there is no run")

	DirAccess.remove_absolute(path)
	chat.queue_free()
	main.queue_free()
	await get_tree().process_frame


## Is the checkbox of a chat window that nobody touched on?
func _default_attach() -> bool:
	_write_cfg()
	var chat := DevChat.attach(self, true, TEST_CFG)
	var on := chat._attach.button_pressed
	chat.queue_free()
	return on


func _test_clean_up() -> void:
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	for i in DevChatContext.SHOTS_KEPT + 3:
		FileAccess.open("%s/%s%d.png" % [SHOT_DIR, DevChatContext.SHOT_PREFIX, 1000 + i], FileAccess.WRITE).store_string("x")
	FileAccess.open(SHOT_DIR + "/notes.txt", FileAccess.WRITE).store_string("x")
	DevChatContext.clean_up(SHOT_DIR)
	var left := DirAccess.get_files_at(SHOT_DIR)
	check(left.size() == DevChatContext.SHOTS_KEPT + 1 and left.has("notes.txt") and not left.has("shot_1002.png") and left.has("shot_1003.png"),
		"dev chat: only the newest %d screenshots are kept" % DevChatContext.SHOTS_KEPT)
	for f in left:
		DirAccess.remove_absolute(SHOT_DIR.path_join(f))
