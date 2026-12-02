extends SceneTree
# Headless check of the level table, the two modes (ranked: one lap, three wall
# hits and out; casual: three laps, no limit) and the wall-hit limit (5):
# drives the real car into real walls in the race scene and watches what
# game.gd counts.
# Run:
#   godot --headless --fixed-fps 60 --path . -s tests/rules_test.gd
#
# It never finishes a race, so it must leave the player's save file untouched
# (and checks that it did). This folder is .gdignore'd: never imported or exported.

const SAVE_PATH := "user://save.json"

var _failures := 0
var _car
var _race
var _line: PackedVector2Array
var _builder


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
		await physics_frame


func _save_text() -> String:
	return FileAccess.get_file_as_string(SAVE_PATH) if FileAccess.file_exists(SAVE_PATH) else ""


## Puts the car on the centre line at `fraction` of the lap, nose pointing at
## the wall on `side` (+1 left of travel, -1 right), and drives it into it.
## The car drives itself (since 2026-11-25), so it is first parked clear of the
## walls on the centre line for a moment: the ram is then a new contact, not
## the tail of the last one.
func _ram(fraction: float, side: float, frames: int) -> void:
	var idx := int(_line.size() * fraction)
	var along: Vector2 = _builder.tangent(_line, idx)
	_car.position = _line[idx]
	_car.rotation = along.angle() + PI / 2.0
	_car.velocity = Vector2.ZERO
	_car.ang_vel = 0.0
	await _frames(24)
	var toward: Vector2 = Vector2(-along.y, along.x) * side
	_car.position = _line[idx]
	_car.rotation = toward.angle() + PI / 2.0
	_car.ang_vel = 0.0
	_car.velocity = toward * 220.0
	await _frames(frames)


## Pushes again from wherever the car is now, along its nose.
func _push(frames: int) -> void:
	_car.velocity = Vector2.from_angle(_car.rotation - PI / 2.0) * 160.0
	await _frames(frames)


func _run() -> void:
	# Untyped on purpose: autoloads and scripts are looked up at run time here.
	var game = root.get_node("/root/Game")
	_builder = load("res://scripts/track_builder.gd")
	var save_before := _save_text()

	print("level table")
	_check("there are seven levels, one per weekday", game.level_count() == 7 and game.WEEKDAYS.size() == 7,
		"%d" % game.level_count())
	_check("Level 1 is Monday's, Level 7 Sunday's",
		game.weekday_of(0) == "MONDAY" and game.weekday_of(6) == "SUNDAY")
	var ids := {}
	var with_obstacles := 0
	for i in game.level_count():
		ids[game.level_id(i)] = true
		if game.get_level(i)["track"].has("obstacles"):
			with_obstacles += 1
	_check("every level has its own permanent id", ids.size() == game.level_count())
	_check("the retired 3-lap ids are not reused", not (ids.has(1) or ids.has(2) or ids.has(3)
		or ids.has(8) or ids.has(9)), str(ids.keys()))
	_check("no level has obstacles (cones, walls, ramps)", with_obstacles == 0)
	var harder := true
	for i in range(3, game.level_count()):   # Level 4 on (slot 3) vs the one before
		var a: Dictionary = game.get_level(i - 1)
		var b: Dictionary = game.get_level(i)
		harder = harder and float(b["track"]["road_width"]) < float(a["track"]["road_width"]) \
			and float(b["max_speed"]) > float(a["max_speed"])
	_check("from Level 3 on each level is narrower and faster than the last", harder)
	var medals_ok := true
	for i in game.level_count():
		var lv: Dictionary = game.get_level(i)
		medals_ok = medals_ok and float(lv["gold"]) < float(lv["silver"]) and float(lv["silver"]) < float(lv["bronze"])
	_check("medal targets run gold < silver < bronze", medals_ok)

	print("modes")
	game.casual = false
	game.current_level = 2
	_check("a ranked race is one lap", int(game.active_race()["laps"]) == 1)
	_check("ranked: level 1 is always unlocked, a later one waits", game.is_unlocked(0))
	game.casual = true
	_check("a casual race is three laps", int(game.active_race()["laps"]) == 3)
	var all_open := true
	for i in game.level_count():
		all_open = all_open and game.is_unlocked(i)
	_check("casual: every map is open", all_open)
	_check("casual: there is always a next map", game.has_next_level(0) and not game.has_next_level(6))
	_check("the level table itself is untouched", not game.get_level(2).has("laps"))
	var saved_speed: int = game.casual_speed
	game.casual_speed = game.SPEED_HARD
	var hard_k: float = game.speed_factor()
	game.casual_speed = game.SPEED_EASY
	var easy_k: float = game.speed_factor()
	game.casual = false
	var ranked_k: float = game.speed_factor()
	game.casual = true
	_check("casual EASY is slower and HARD faster; a ranked race never changes speed",
		easy_k < 1.0 and hard_k > 1.0 and ranked_k == 1.0, "easy %.2f hard %.2f ranked %.2f" % [easy_k, hard_k, ranked_k])
	_check("casual bests are kept per speed (MEDIUM in the old keys)",
		game._casual_key("casual_best", game.SPEED_MEDIUM) == "casual_best"
		and game._casual_key("casual_best", game.SPEED_HARD) == "casual_best_hard"
		and game._casual_key("casual_lap", game.SPEED_EASY) == "casual_lap_easy")
	game.casual_speed = game.SPEED_HARD

	print("casual has no wall-hit limit")
	root.size = Vector2i(1280, 720)
	game.current_level = 0
	change_scene_to_file("res://scenes/Main.tscn")
	await _frames(240)
	_race = current_scene
	_car = get_first_node_in_group("car")
	_line = _builder.centerline(game.get_level(0)["track"])
	var casual_hud = _race.get_node("HUD")
	_check("the casual race runs three laps, no hit pips", _race._laps == 3 and casual_hud._wall_limit == 0,
		"laps=%d limit=%d" % [_race._laps, casual_hud._wall_limit])
	_check("... at the picked speed (HARD), named on the HUD",
		is_equal_approx(_car.max_speed, float(game.get_level(0)["max_speed"]) * hard_k)
		and casual_hud._level_label.text == "LEVEL 1 · HARD",
		"top %.0f, label %s" % [_car.max_speed, casual_hud._level_label.text])
	for fraction in [0.15, 0.3, 0.45, 0.6, 0.75, 0.9]:
		await _frames(90)
		await _ram(fraction, 1.0, 20)
	_check("six wall hits and still racing", _race._state == 1 and _race._wall_touches == 0,
		"hits=%d state=%d" % [_race._wall_touches, _race._state])
	_check("no warning banner in casual", not casual_hud._warn_label.visible)
	game.casual = false
	game.casual_speed = saved_speed

	print("five wall hits (ranked)")
	game.current_level = 0
	change_scene_to_file("res://scenes/Main.tscn")
	await _frames(90)    # into the 3-2-1 countdown
	var engine: Node = get_first_node_in_group("car").get_node("Engine")
	var heard := func() -> bool:
		return engine._layers.any(func(p: AudioStreamPlayer) -> bool: return p.playing)
	_check("the engine is silent through the countdown (no revving on the lights)",
		current_scene._state == 0 and not heard.call(), "state=%d" % current_scene._state)
	await _frames(150)   # ... then GO
	_check("... and starts with the race", current_scene._state == 1 and heard.call())
	_race = current_scene
	_car = get_first_node_in_group("car")
	var hud = _race.get_node("HUD")
	_check("the ranked race is one lap", _race._laps == 1, "laps=%d" % _race._laps)
	_check("the race is running with no hits", _race._wall_touches == 0 and _race._state == 1,
		"hits=%d state=%d" % [_race._wall_touches, _race._state])

	await _ram(0.30, 1.0, 20)
	_check("first wall contact counts as hit 1", _race._wall_touches == 1, "hits=%d" % _race._wall_touches)
	_check("it warns and the race goes on", hud._warn_label.visible and _race._state == 1)
	_check("the HUD pips show 1 of 5", hud._wall_used == 1 and hud._wall_limit == 5)

	for i in 6:
		await _push(10)
	_check("grinding on the same wall is still one hit", _race._wall_touches == 1, "hits=%d" % _race._wall_touches)

	await _frames(150)   # sit against the wall well past the forgiveness window
	await _push(15)
	_check("resting on the wall, then pressing on, is still one hit", _race._wall_touches == 1,
		"hits=%d" % _race._wall_touches)

	await _frames(90)
	await _ram(0.55, -1.0, 20)
	_check("a fresh contact elsewhere is hit 2", _race._wall_touches == 2, "hits=%d" % _race._wall_touches)
	await _ram(0.56, 1.0, 20)   # straight across to the other wall, within a second
	_check("pinballing to the other wall right away is forgiven", _race._wall_touches == 2,
		"hits=%d" % _race._wall_touches)
	await _frames(90)
	await _ram(0.65, -1.0, 20)
	await _frames(90)
	await _ram(0.72, 1.0, 20)
	_check("hits 3 and 4 warn too", _race._wall_touches == 4 and hud._warn_label.visible,
		"hits=%d" % _race._wall_touches)
	_check("still racing on the last warning", _race._state == 1
		and hud._warn_label.text.ends_with("LAST WARNING"), "text=%s" % hud._warn_label.text)

	await _frames(90)
	await _ram(0.80, 1.0, 20)
	_check("the fifth hit ends the race", _race._wall_touches == 5 and _race._state == 2,
		"hits=%d state=%d" % [_race._wall_touches, _race._state])
	_check("the card says GAME OVER and offers no next level",
		hud._results_overlay.visible and hud._results_title.text == "GAME OVER" and not hud._results_next.visible,
		"title=%s" % hud._results_title.text)
	_check("the car is stopped", not _car.is_physics_processing())
	var fx = _car.get_node("Fx")
	fx.contact(_car.global_position, Vector2.RIGHT, Vector2(0, -300))   # still grinding along the wall
	var scrape: AudioStreamPlayer = fx._sfx["scrape"]
	_check("a scrape caught by the game over starts", scrape.playing and fx._sparks.emitting)
	for i in int(fx.STOP_FADE * 60.0) + 6:
		await process_frame
	_check("... and is gone a second later, sparks and all (it ran on forever)",
		not scrape.playing and not fx._sparks.emitting and is_equal_approx(scrape.volume_db, fx.SCRAPE_DB),
		"playing=%s sparks=%s db=%.1f" % [scrape.playing, fx._sparks.emitting, scrape.volume_db])

	await _ram(0.10, 1.0, 20)
	_check("nothing more is counted after game over", _race._wall_touches == 5, "hits=%d" % _race._wall_touches)
	_check("the save file was not touched", _save_text() == save_before)

	print("Ranked gates against the last run")
	var key := str(game.level_id(0))
	var levels: Dictionary = game.progress["levels"]
	var had_record: bool = levels.has(key)
	var record_before: Dictionary = (levels.get(key, {}) as Dictionary).duplicate(true)
	var rec: Dictionary = levels.get(key, {})
	rec["last_splits"] = [30.5, 4.0, 9.25]   # in memory only: nothing is saved
	levels[key] = rec
	_check("last_splits reads gate -> time", game.last_splits(0) == {0: 30.5, 1: 4.0, 2: 9.25},
		str(game.last_splits(0)))
	game.casual = false
	game.progress["seen_instructions"] = true
	game.start_level(0)
	await _frames(4)
	var ranked = current_scene
	_check("a ranked race takes the last run as its reference", ranked._best_splits == {0: 30.5, 1: 4.0, 2: 9.25},
		str(ranked._best_splits))
	ranked._state = 1   # RACING
	ranked._lap_start = 0.0
	ranked._elapsed = 3.5
	ranked._record_split(1)
	var dl: Label = ranked._hud._delta_label
	_check("gate 1 half a second ahead shows -0.50 in green",
		dl.visible and dl.text == "-0.50" and dl.get_theme_color("font_color") == Palette.SUCCESS, dl.text)
	ranked._elapsed = 10.0
	ranked._record_split(2)
	_check("gate 2 behind shows +0.75 in red",
		dl.text == "+0.75" and dl.get_theme_color("font_color") == Palette.DANGER, dl.text)
	game.casual = true
	game.start_level(0)
	await _frames(4)
	_check("a casual race starts with no reference (it compares its own laps)", current_scene._best_splits.is_empty())
	game.casual = false
	if had_record:
		levels[key] = record_before
	else:
		levels.erase(key)
	_check("the save file was still not touched", _save_text() == save_before)

	print("How to Play before the first race")
	var seen_before: bool = game.has_seen_instructions()
	var finished_before: bool = bool(game.progress.get("completed_map", false))
	game.progress["seen_instructions"] = false
	game.progress["completed_map"] = false
	game.casual = false
	game.start_level(0)
	await _frames(4)
	var howto = current_scene
	_check("the first race opens How to Play instead",
		howto != null and howto.scene_file_path.ends_with("Instructions.tscn") and howto._forced,
		"scene=%s" % (howto.scene_file_path if howto != null else "none"))
	for i in howto.CARDS.size() - 1:
		howto._on_card()   # a tap on the card: the next one
	_check("taps on the card step through to the last, which says LET'S DRIVE (no SKIP ALL there)",
		howto._step == howto.CARDS.size() - 1 and howto._next.text == "LET'S DRIVE"
		and not howto._skip.visible, "step %d, %s" % [howto._step, howto._next.text])
	howto._on_card()
	await _frames(2)
	_check("a tap on the last card does not start the race", current_scene == howto)
	howto._go_next()
	await _frames(4)
	_check("LET'S DRIVE goes on to the race, and How to Play is not forced again",
		current_scene.scene_file_path.ends_with("Main.tscn") and game.has_seen_instructions()
		and not game.race_after_instructions, "scene=%s" % current_scene.scene_file_path)

	print("SKIP ALL, and no How to Play once a map is finished")
	game.progress["seen_instructions"] = false
	game.start_level(0)
	await _frames(4)
	howto = current_scene
	_check("SKIP ALL is on the first card", howto != null and howto.scene_file_path.ends_with("Instructions.tscn")
		and howto._step == 0 and howto._skip.visible and howto._skip.is_visible_in_tree())
	howto._skip.pressed.emit()
	await _frames(4)
	_check("SKIP ALL goes straight on to the race, and How to Play counts as seen",
		current_scene.scene_file_path.ends_with("Main.tscn") and game.has_seen_instructions()
		and not game.race_after_instructions, "scene=%s" % current_scene.scene_file_path)
	game.progress["seen_instructions"] = false
	game.progress["completed_map"] = true
	game.start_level(0)
	await _frames(4)
	_check("a player who has finished a map is not sent to How to Play",
		current_scene.scene_file_path.ends_with("Main.tscn") and not game.race_after_instructions,
		"scene=%s" % current_scene.scene_file_path)
	var reddit = root.get_node("/root/Reddit")
	game.progress["completed_map"] = false
	reddit.has_raced = true
	game.start_level(0)
	await _frames(4)
	_check("... nor is one the Reddit server has a finished run for",
		current_scene.scene_file_path.ends_with("Main.tscn"), "scene=%s" % current_scene.scene_file_path)
	reddit.has_raced = false
	game.progress["seen_instructions"] = seen_before
	game.progress["completed_map"] = finished_before
	game.save_progress()

	print("")
	print("RESULT: ", "ALL PASSED" if _failures == 0 else "%d FAILED" % _failures)
	quit(1 if _failures > 0 else 0)
