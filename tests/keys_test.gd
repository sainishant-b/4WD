extends SceneTree
# Headless check of the desktop keyboard shortcuts (UiFeel.bind_key): real key
# presses walk the menus (main menu, Settings, Leaderboard, How to Play, the
# level screens) and the race's Pause / Results / Game Over / stuck RESTART,
# and the key caps hide on touch. Run it after touching ui_feel.gd, a screen's
# buttons, or the race's overlays:
#   godot --headless --fixed-fps 60 --path . -s tests/keys_test.gd
#
# It never finishes a race, so it must leave the player's save file untouched
# (and checks that it did). This folder is .gdignore'd: never imported or exported.

const SAVE_PATH := "user://save.json"

var _failures := 0
var _actions: Array[String] = []   # the HUD's ui_action signals, once the race's own handler is off


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		print("  ok    ", label)
	else:
		_failures += 1
		print("  FAIL  ", label, "  ", detail)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _save_text() -> String:
	return FileAccess.get_file_as_string(SAVE_PATH) if FileAccess.file_exists(SAVE_PATH) else ""


## A tap of `code` (down, then up), as a keyboard sends it.
func _key(code: Key, ctrl := false) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.ctrl_pressed = ctrl
	e.pressed = true
	Input.parse_input_event(e)
	var up: InputEventKey = e.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await _frames(6)


## One key event: `physical` is the place on the keyboard it claims, `code` the
## key it is (a volume key can claim A's place).
func _fake_key(physical: Key, code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = physical
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)
	await _frames(3)


## A click on `button` (its `pressed` signal, as a mouse release sends it).
func _click(button: BaseButton) -> void:
	button.pressed.emit()


func _on(scene: String) -> bool:
	return current_scene != null and current_scene.scene_file_path.ends_with(scene + ".tscn")


func _scene() -> String:
	return current_scene.scene_file_path.get_file() if current_scene != null else "none"


func _find_button(root: Node, text: String) -> Button:
	for b: Button in root.find_children("*", "Button", true, false):
		if b.text == text:
			return b
	return null


func _cap_shown(b: BaseButton) -> bool:
	var cap: Variant = (b.get_meta(&"ui_key_cap") if b.has_meta(&"ui_key_cap") else null) if b != null else null
	return cap is CanvasItem and (cap as CanvasItem).is_visible_in_tree()


func _run() -> void:
	var game = root.get_node("/root/Game")
	var layout = root.get_node("/root/Layout")
	var save_before := _save_text()
	var seen_before: bool = game.has_seen_instructions()
	game.progress["seen_instructions"] = true   # in memory only: 1 races at once

	print("Main menu")
	change_scene_to_file("res://scenes/MainMenu.tscn")
	await _frames(8)
	var play := _find_button(current_scene, "Play")
	_check("Play carries its key cap (Enter)", _cap_shown(play))
	await _key(KEY_S)
	var settings: Control = current_scene._settings_overlay
	_check("S opens Settings", settings.visible)
	await _key(KEY_ENTER)
	_check("with Settings open, Enter does not press Play behind it", _on("MainMenu"), _scene())
	# (Not pressed here: a flip saves the setting, and this test leaves the save alone.)
	var swap := _find_button(current_scene, "Swap front and rear steering")
	var vibration := _find_button(current_scene, "Vibrate on a crash or boost")
	_check("Settings' swap and vibration switches show F and V on their caps", swap != null
		and vibration != null and _cap_shown(swap) and _cap_shown(vibration)
		and swap.get_meta(&"ui_keys")[0] == KEY_F and vibration.get_meta(&"ui_keys")[0] == KEY_V)
	await _key(KEY_ESCAPE)
	_check("Esc closes Settings", not settings.visible)
	await _key(KEY_R, true)
	_check("Ctrl + a key presses nothing", _on("MainMenu"), _scene())

	print("Touch hides the key caps")
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = Vector2(5, 5)
	touch.pressed = true
	Input.parse_input_event(touch)
	var lift: InputEventScreenTouch = touch.duplicate()
	lift.pressed = false
	Input.parse_input_event(lift)
	await _frames(6)
	play = _find_button(current_scene, "Play")
	_check("on touch the caps are gone", layout.touch and not _cap_shown(play))
	await _key(KEY_SHIFT)   # any key: back to the keyboard, without pressing anything
	play = _find_button(current_scene, "Play")
	_check("a key press brings them back", not layout.touch and _cap_shown(play) and _on("MainMenu"))

	print("Leaderboard, How to Play, Casual")
	await _key(KEY_L)
	_check("L opens the Leaderboard", _on("Leaderboard"), _scene())
	await _key(KEY_ESCAPE)
	_check("Esc goes back to the menu", _on("MainMenu"), _scene())
	await _key(KEY_H)
	_check("H opens How to Play", _on("Instructions"), _scene())
	_check("SKIP ALL shows S on its cap", _cap_shown(current_scene._skip)
		and current_scene._skip.get_meta(&"ui_keys")[0] == KEY_S)
	await _key(KEY_ENTER)
	_check("Enter: the next card", current_scene._step == 1, "step %d" % current_scene._step)
	await _key(KEY_RIGHT)
	_check("Right: the next card too", current_scene._step == 2, "step %d" % current_scene._step)
	await _key(KEY_LEFT)
	_check("Left: the card before", current_scene._step == 1, "step %d" % current_scene._step)
	await _key(KEY_ESCAPE)
	_check("Esc leaves How to Play", _on("MainMenu"), _scene())
	await _key(KEY_C)
	_check("C opens Casual", _on("LevelSelect") and game.casual, _scene())
	var speeds := ["EASY", "MEDIUM", "HARD"].map(func(t): return _find_button(current_scene, t))
	_check("each car speed has its key (E / M / H)", speeds.all(func(b): return _cap_shown(b))
		and speeds.map(func(b): return b.get_meta(&"ui_keys")[0]) == [KEY_E, KEY_M, KEY_H])
	await _key(KEY_ESCAPE)
	_check("Esc goes back to the menu", _on("MainMenu"), _scene())

	print("Level select into a race")
	await _key(KEY_ENTER)
	_check("Enter = Play: the level screen, ranked", _on("LevelSelect") and not game.casual, _scene())
	await _key(KEY_1)
	_check("1 races level 1", _on("Main"), _scene())
	var race = current_scene
	for i in 400:   # 3-2-1, then GO
		await process_frame
		if race._state == race.State.RACING:
			break
	var restart_chip: Button = race._hud._restart_button
	_check("the restart chip shows in the race, with R on its cap",
		restart_chip.is_visible_in_tree() and _cap_shown(restart_chip)
		and restart_chip.get_meta(&"ui_keys", [])[0] == KEY_R)

	# Volume and media keys can arrive as a steering key's place on the
	# keyboard (a web build read an iPad's volume buttons as A; a laptop's
	# media keys can carry a letter's scan code). Their own key gives them away.
	var input_state = root.get_node("/root/InputState")
	await _fake_key(KEY_A, KEY_VOLUMEUP, true)
	_check("a volume key arriving as A steers nothing", input_state.front_steer_input == 0.0,
		str(input_state.front_steer_input))
	await _fake_key(KEY_A, KEY_VOLUMEUP, false)
	await _fake_key(KEY_LEFT, KEY_VOLUMEDOWN, true)
	await _fake_key(KEY_W, KEY_MEDIAPLAY, true)
	_check("nor as Left (rear) or W (boost)", input_state.rear_steer_input == 0.0 and not input_state.boost,
		"%s %s" % [input_state.rear_steer_input, input_state.boost])
	await _fake_key(KEY_LEFT, KEY_VOLUMEDOWN, false)
	await _fake_key(KEY_W, KEY_MEDIAPLAY, false)
	await _fake_key(KEY_P, KEY_MEDIANEXT, true)
	await _fake_key(KEY_P, KEY_MEDIANEXT, false)
	await _fake_key(KEY_R, KEY_VOLUMEMUTE, true)
	await _fake_key(KEY_R, KEY_VOLUMEMUTE, false)
	_check("a media key arriving as P or R pauses or restarts nothing", current_scene == race and not race._paused)
	await _fake_key(KEY_A, KEY_A, true)
	_check("a real A still steers the front wheels", input_state.front_steer_input == -1.0,
		str(input_state.front_steer_input))
	await _fake_key(KEY_A, KEY_A, false)
	await _fake_key(KEY_A, KEY_VOLUMEUP, true)
	await _fake_key(KEY_A, KEY_A, true)
	_check("a real A pressed while a volume key holds A's place still counts",
		input_state.front_steer_input == -1.0, str(input_state.front_steer_input))
	await _fake_key(KEY_A, KEY_A, false)
	await _fake_key(KEY_A, KEY_VOLUMEUP, false)

	await _key(KEY_R)
	_check("R mid-race presses the restart chip: a new race", _on("Main") and current_scene != race, _scene())
	race = current_scene
	for i in 400:
		await process_frame
		if race._state == race.State.RACING:
			break
	await _key(KEY_ESCAPE)
	_check("Esc pauses", race._paused and race._hud._pause_overlay.visible)
	await _key(KEY_ENTER)
	_check("Enter in the pause menu does nothing", current_scene == race and race._paused)
	await _key(KEY_ESCAPE)
	_check("Esc again resumes (the Resume key)", not race._paused and not race._hud._pause_overlay.visible)
	await _key(KEY_P)
	await _key(KEY_P)
	_check("P pauses and P resumes", not race._paused)
	await _key(KEY_ESCAPE)
	await _key(KEY_R)
	_check("R in the pause menu restarts the race", _on("Main") and current_scene != race, _scene())
	race = current_scene
	await _frames(4)

	print("The race's overlays (the race's own handler off: the keys' actions are recorded)")
	var hud = race._hud
	for c in hud.ui_action.get_connections():
		hud.ui_action.disconnect(c["callable"])
	hud.ui_action.connect(func(a: String) -> void: _actions.append(a))
	hud.show_pause(true)
	for k in [KEY_R, KEY_M, KEY_ESCAPE]:
		await _key(k)
	_check("Pause: R Restart, M Menu, Esc Resume", _actions == ["retry", "menu", "resume"], str(_actions))
	hud.show_pause(false)
	_actions.clear()

	# The corner speaker (MuteButton) sits above every dialog, so U reaches it
	# with or without one open. Its toggle is swapped for a recorder: a real
	# flip would write the save.
	var mute_button: Button = root.get_node("/root/MuteButton")._button
	var mutes := [0]
	for c in mute_button.pressed.get_connections():
		mute_button.pressed.disconnect(c["callable"])
	mute_button.pressed.connect(func() -> void: mutes[0] += 1)
	_check("the mute button shows U on its cap", _cap_shown(mute_button)
		and mute_button.get_meta(&"ui_keys", [])[0] == KEY_U)
	await _key(KEY_U)
	_check("U presses the mute button in a race", mutes[0] == 1, str(mutes[0]))
	hud.show_pause(true)
	await _key(KEY_U)
	_check("U still mutes with the pause menu open (and presses nothing on it)",
		mutes[0] == 2 and _actions.is_empty(), "%d %s" % [mutes[0], _actions])
	hud.show_pause(false)
	_actions.clear()
	hud.show_results(60.0, "gold", 60.0, 60.0, true, 1)
	for k in [KEY_ENTER, KEY_N, KEY_R, KEY_M]:
		await _key(k)
	_check("Results: Enter / N Next, R Retry, M Menu", _actions == ["next", "next", "retry", "menu"], str(_actions))
	_check("Results: Next shows Enter on its cap", _cap_shown(hud._results_next)
		and root.get_node("/root/UiFeel").key_token(hud._results_next.get_meta(&"ui_keys")[0]) == "ENTER")
	_actions.clear()
	hud.show_stuck(true)
	await _key(KEY_ENTER)
	_check("with Results open, the RESTART under the car takes no key", _actions == ["next"], str(_actions))
	hud.show_stuck(false)
	hud.hide_results()
	_actions.clear()
	hud.show_game_over(5, 1, 1, 30.0)
	await _key(KEY_ENTER)
	await _key(KEY_R)
	_check("Game over: Enter and R both retry (there is no Next)", _actions == ["retry", "retry"], str(_actions))
	hud.hide_results()
	_actions.clear()
	hud.show_stuck(true)
	await _key(KEY_R)
	_check("stuck: R presses RESTART", _actions == ["retry"], str(_actions))
	hud.show_stuck(false)
	_actions.clear()
	await _key(KEY_R)
	_check("not stuck: R presses the restart chip", _actions == ["retry"], str(_actions))
	_actions.clear()
	_click(hud._restart_button)
	_check("a click on the restart chip restarts", _actions == ["retry"], str(_actions))

	game.progress["seen_instructions"] = seen_before
	change_scene_to_file("res://scenes/MainMenu.tscn")
	await _frames(4)
	_check("the save file was not touched", _save_text() == save_before)

	print("")
	print("ALL PASSED" if _failures == 0 else "%d FAILED" % _failures)
	quit(1 if _failures > 0 else 0)
