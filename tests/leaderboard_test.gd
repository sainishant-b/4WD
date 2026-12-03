extends SceneTree
# Headless check of the Reddit leaderboard path, with a stand-in for the Devvit
# server: what the game asks for, how it reads the answers, and what the
# Leaderboard screen then shows. Also the mute setting. Run:
#   godot --headless --fixed-fps 60 --path . -s tests/leaderboard_test.gd   (the rank roll is timed)
#
# The real page bridge (JavaScriptBridge) only exists in a browser, so this
# covers everything up to `Reddit.request()`; reddit/src/server/daily.test.ts
# covers the server's side of the same messages.
# It finishes one race to check the Reddit results card, then puts the save
# file back exactly as it was; it restores the mute setting it flips too.
# This folder is .gdignore'd.

var _failures := 0
var _calls: Array = []      # [method, path, body] of every request the game made
var _logged_in := true
var _flair_refuse := false
var _avatar_asks: Array = []   # every URL the game asked the page to load
var _page_calls: Array = []    # [name, args] of every prompt the game asked the page for
const SNOO := "https://i.redd.it/snoovatar/avatars/apex.png"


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


## A tap of `code` (down, then up), as a keyboard sends it.
func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	var up: InputEventKey = e.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await _frames(6)


## Answers like reddit/src/server/daily.ts would, from fixed data.
func _server(method: String, path: String, body: Dictionary, done: Callable) -> void:
	_calls.append([method, path, body])
	if method == "POST" and path == "/api/run":
		done.call({
			"accepted": _logged_in, "improved": _logged_in, "countsForDay": true,
			"me": {"rank": 3, "name": "local_driver", "timeMs": 61500} if _logged_in else null,
			"players": 41, "streak": {"current": 4, "best": 6} if _logged_in else {"current": 0, "best": 0},
			"nextCircuitInMs": 5 * 3_600_000 + 30_000,
		})
	elif method == "POST" and path == "/api/join":
		done.call({"joined": true})
	elif method == "POST" and path == "/api/flair":
		if _flair_refuse:
			done.call({"on": false, "text": null, "error": "Couldn't change your flair in this subreddit."})
		else:
			done.call({"on": bool(body.get("on", false)), "text": "🔥 4-day streak" if body.get("on", false) else null})
	elif path.begins_with("/api/leaderboard?board=day"):
		done.call({
			"kind": "day", "players": 41, "weekDone": 3, "weekTotal": 7,
			"top": [
				{"rank": 1, "name": "apex_hunter", "timeMs": 58020},
				{"rank": 2, "name": "crabwalk", "timeMs": 60110},
				{"rank": 3, "name": "local_driver", "timeMs": 61500},
			],
			"me": {"rank": 3, "name": "local_driver", "timeMs": 61500},
		})
	elif path.begins_with("/api/leaderboard?board=week"):
		done.call({
			"kind": "week", "levelId": null, "players": 2, "weekDone": 3, "weekTotal": 7,
			"top": [
				{"rank": 1, "name": "apex_hunter", "timeMs": 0, "points": 43, "avatar": SNOO},
				{"rank": 2, "name": "local_driver", "timeMs": 0, "points": 33},
			],
			"me": {"rank": 2, "name": "local_driver", "timeMs": 0, "points": 33},
		})
	else:
		done.call(null)


## Answers like the page's prompts (reddit/src/client/game.ts FWS.login /
## share / comment): the player shares, and confirms the comment sheet.
func _page(name: String, args: Array, done: Callable) -> void:
	_page_calls.append([name, args])
	match name:
		"share":
			done.call("shared")
		"comment":
			done.call("posted")


## Answers like the page's FWS.avatar (reddit/src/client/avatar-image.ts): a
## small PNG in base64 for the one picture it can load, "" for anything else.
func _page_avatar(url: String, done: Callable) -> void:
	_avatar_asks.append(url)
	if url != SNOO:
		done.call("")
		return
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.ORANGE_RED)
	done.call(Marshalls.raw_to_base64(image.save_png_to_buffer()))


## The avatar badge (scripts/avatar_badge.gd) in each row of the Leaderboard
## screen, top to bottom. Found by its method: naming the class here would
## compile it before the autoloads it uses exist.
func _row_badges(screen: Node) -> Array:
	var badges: Array = []
	for line in screen._rows_box.get_children():
		for node in line.find_children("*", "Control", true, false):
			if node.has_method("has_picture"):
				badges.append(node)
	return badges


func _run() -> void:
	# Untyped on purpose: autoloads are looked up at run time here.
	var game = root.get_node("/root/Game")
	var reddit = root.get_node("/root/Reddit")
	var board = root.get_node("/root/Leaderboard")

	print("outside Reddit")
	_check("no Reddit link on desktop", not reddit.is_available())
	_check("so there are no WEEK and TODAY boards", not board.has_week())

	print("inside a Reddit post")
	reddit.transport = _server
	reddit.avatar_transport = _page_avatar
	reddit.page_transport = _page
	var daily_id: int = game.DAILY_ID_BASE + 2
	reddit.apply_init({"username": "local_driver", "day": 2, "levelId": daily_id, "subreddit": "fourwd_test"})
	_check("the link reads as available", reddit.is_available() and board.configured() and board.has_week())
	_check("it knows the player and today's circuit",
		reddit.username == "local_driver" and reddit.daily_level_id == daily_id)
	var slot: int = game.daily_index()
	var today: Dictionary = game.get_level(game.DAILY_SLOT)
	_check("day 2's generated circuit loads into the daily slot", slot == game.DAILY_SLOT
		and int(today.get("id", 0)) == daily_id and today.get("name") == "Circuit #2", str(today.get("name")))
	_check("... as Tuesday's, difficulty 2 of 7, with the tier's road and speed", today.get("tier") == 2
		and game.weekday_of(slot) == "TUESDAY" and float(today["track"]["road_width"]) == 98.0
		and float(today["max_speed"]) == 408.0, str([today.get("tier"), today["track"]["road_width"]]))
	_check("... with medals from the bot's lap, gold fastest", float(today["gold"]) > 20.0
		and float(today["gold"]) < float(today["silver"]) and float(today["silver"]) < float(today["bronze"]))
	_check("... and it is open, with no next level after it", game.is_unlocked(slot) and not game.has_next_level(slot))
	var other: Dictionary = game.daily_entry(9)
	_check("every day has its own circuit", not other.is_empty()
		and other["centerline"] != game.daily_entry(2)["centerline"])
	var last: int = game.level_count() - 1
	reddit.apply_init({"username": "local_driver", "day": 5000, "levelId": game.level_id(last), "subreddit": "fourwd_test"})
	_check("a day past the generated circuits falls back to a hand-made level, open even while locked",
		game.daily_index() == last and game.is_unlocked(last))
	_check("no finished run in the init: no record of one", not reddit.has_raced)
	reddit.apply_init({"username": "local_driver", "day": 2, "levelId": daily_id, "subreddit": "fourwd_test",
		"streak": {"current": 0, "best": 2}})
	_check("a best streak in the init is a finished run (How to Play is not forced)", reddit.has_raced)
	reddit.apply_init({"username": "local_driver", "day": 2, "levelId": daily_id, "subreddit": "fourwd_test",
		"career": {"days": 1, "gold": 0, "silver": 0, "bronze": 0, "wins": 0, "weeks": 0}})
	_check("... so is a circuit in the player's record", reddit.has_raced)
	reddit.apply_init({"username": "local_driver", "day": 2, "levelId": daily_id, "subreddit": "fourwd_test"})
	game.daily_index()

	print("phone buzz through the page")
	var layout = root.get_node("/root/Layout")
	var ui_feel = root.get_node("/root/UiFeel")
	var touch_before: bool = layout.touch
	var vibration_before: bool = bool(game.progress["settings"].get("vibration", true))
	layout._set_touch(true)
	game.progress["settings"]["vibration"] = true   # in memory only
	_page_calls.clear()
	ui_feel.buzz(60)
	_check("a buzz on a phone in a post asks the page (FWS.haptic)", _page_calls == [["haptic", [60]]],
		str(_page_calls))
	game.progress["settings"]["vibration"] = false
	_page_calls.clear()
	ui_feel.buzz(60)
	_check("... and nothing with Settings' Vibration off", _page_calls.is_empty(), str(_page_calls))
	game.progress["settings"]["vibration"] = vibration_before
	layout._set_touch(touch_before)

	var loaded: Array = []
	board.scores_loaded.connect(func(level: int, rows: Array) -> void: loaded.append([level, rows]))
	var failed: Array = []
	board.request_failed.connect(func(message: String) -> void: failed.append(message))

	board.fetch_top(board.WEEK, 25)
	_check("asks the server for the week's championship",
		_calls.size() == 1 and _calls[0][0] == "GET" and _calls[0][1] == "/api/leaderboard?board=week&limit=25",
		str(_calls))
	_check("most points first", loaded.size() == 1 and loaded[0][0] == board.WEEK
		and loaded[0][1].size() == 2 and loaded[0][1][0]["name"] == "apex_hunter"
		and loaded[0][1][0]["points"] == 43, str(loaded))
	_check("rows carry the avatar URL, or \"\" for none",
		loaded[0][1][0]["avatar"] == SNOO and loaded[0][1][1]["avatar"] == "", str(loaded))
	_check("it reports the player's place, points and circuits done this week",
		board.last_info.get("me_rank") == 2 and board.last_info.get("me_points") == 33
		and board.last_info.get("week_done") == 3 and board.last_info.get("week_total") == 7, str(board.last_info))

	var sent: Array = []   # an Array, because a lambda cannot change an outer int
	board.score_submitted.connect(func() -> void: sent.append(true))
	board.submit_score("ignored on reddit", daily_id, 78123)
	_check("a finished race is posted with the circuit's id and the time",
		_calls[-1][0] == "POST" and _calls[-1][1] == "/api/run"
		and _calls[-1][2] == {"levelId": daily_id, "timeMs": 78123}, str(_calls[-1]))
	_check("an accepted time is announced", sent.size() == 1 and failed.is_empty())
	_logged_in = false
	board.submit_score("", daily_id, 78123)
	_check("a refused time (logged out) reports why", sent.size() == 1 and failed.size() == 1, str(failed))
	_logged_in = true

	print("leaderboard screen")
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/Leaderboard.tscn")
	await _frames(4)
	var screen = current_scene
	_check("the boards are WEEK, then TODAY, and no others",
		screen._boards.size() == 2 and screen._board_title(0) == "WEEK"
		and screen._board_title(1) == "TODAY", str(screen._boards))
	_check("it opens on WEEK with both rows", screen._board == 0 and screen._rows_box.get_child_count() == 2,
		"rows=%d" % screen._rows_box.get_child_count())
	_check("the rows show points", screen._rows_box.get_child(0).find_children("*", "Label", true, false)
		.any(func(l: Label) -> bool: return l.text == "43 PTS"))
	_check("the summary explains the points and the player's own",
		"top 10 score 25-18" in screen._status.text and "33 PTS, 3 of 7 circuits" in screen._status.text
		and "#2" in screen._status.text, screen._status.text)
	var badges := _row_badges(screen)
	_check("every row has an avatar badge", badges.size() == 2, "badges=%d" % badges.size())
	_check("a player with a snoovatar shows the picture; one without shows their initial",
		badges.size() == 2 and badges[0].has_picture() and not badges[1].has_picture())
	_check("the page was asked for that one picture only", _avatar_asks == [SNOO], str(_avatar_asks))
	screen._select(0)
	await _frames(2)
	_check("a picture already loaded is not asked for again",
		_avatar_asks == [SNOO] and _row_badges(screen)[0].has_picture(), str(_avatar_asks))
	var badge_script: GDScript = load("res://scripts/avatar_badge.gd")
	_check("the badge colour is the same for the same name",
		badge_script.color_for("crabwalk") == badge_script.color_for("crabwalk"))
	screen._select(1)
	await _frames(2)
	_check("TODAY asks for the day board and shows its rows",
		_calls[-1][1].begins_with("/api/leaderboard?board=day") and screen._rows_box.get_child_count() == 3
		and "Circuit #2" in screen._status.text and "#3 of 41" in screen._status.text, screen._status.text)
	root.size = Vector2i(390, 760)
	await _frames(4)
	_check("the phone layout keeps the same boards", current_scene._boards.size() == 2)

	print("results card on Reddit")
	const SAVE_PATH := "user://save.json"
	var had_save := FileAccess.file_exists(SAVE_PATH)
	var save_before := FileAccess.get_file_as_string(SAVE_PATH) if had_save else ""
	root.size = Vector2i(1280, 720)
	game.current_level = game.DAILY_SLOT
	change_scene_to_file("res://scenes/Main.tscn")
	await _frames(4)
	var race = current_scene
	var hud = race.get_node("HUD")
	race._elapsed = 61.5
	race._best_lap_run = 20.1
	race._finish()   # a real finish: records the run, posts it, fills the card
	await _frames(2)
	var rolled_from: String = hud._rank_num.text
	await _frames(70)   # the place rolls down to the final number
	var chips: Array = hud._daily_chips.get_children().map(func(c: Label) -> String: return c.text)
	_check("the card shows the place on today's board, on the gold plate", hud._rank_plate.visible
		and not hud._daily_rank.visible and hud._rank_num.text == "#3"
		and hud._rank_caption.text == "TOP 10 TODAY" and hud._rank_of.text == "of 41 racers",
		"%s / %s / %s" % [hud._rank_num.text, hud._rank_caption.text, hud._rank_of.text])
	_check("... its number rolled down from the back of the field", rolled_from == "#41", rolled_from)
	_check("... the server's new best as the sticker, and the streak", hud._best_sticker.visible
		and hud._best_sticker.get_child(0).text == "NEW BEST" and chips == ["4-DAY STREAK"], str(chips))
	_check("... and a countdown to the next circuit", hud._daily_next.text.begins_with("NEXT CIRCUIT IN 5:00:"),
		hud._daily_next.text)
	_check("its gold button is Leaderboard, not Next",
		hud._results_board.visible and not hud._results_next.visible)
	_check("streak flair is offered, and off until chosen", hud._flair_btn.visible
		and hud._flair_btn.text == "SHOW MY STREAK AS FLAIR" and not reddit.flair_on, hud._flair_btn.text)
	hud._flair_btn.pressed.emit()
	await _frames(2)
	_check("turning it on asks the server and says it is on", _calls[-1][1] == "/api/flair"
		and _calls[-1][2] == {"on": true} and reddit.flair_on and hud._flair_btn.text.begins_with("STREAK FLAIR ON"),
		hud._flair_btn.text)
	hud._flair_btn.pressed.emit()
	await _frames(2)
	_check("pressing again turns it off", _calls[-1][2] == {"on": false} and not reddit.flair_on
		and hud._flair_btn.text == "SHOW MY STREAK AS FLAIR", hud._flair_btn.text)
	_flair_refuse = true
	hud._flair_btn.pressed.emit()
	await _frames(2)
	_check("if Reddit refuses, it stays off and says so", not reddit.flair_on
		and hud._flair_btn.text.begins_with("FLAIR UNAVAILABLE"), hud._flair_btn.text)
	_flair_refuse = false
	_check("the player's own next steps: SHARE, COMMENT and JOIN r/<sub>", hud._social_row.visible
		and hud._share_btn.visible and hud._comment_btn.visible and hud._join_btn.visible
		and hud._join_btn.text == "JOIN r/fourwd_test", hud._join_btn.text)
	hud._share_btn.pressed.emit()
	await _frames(2)
	_check("SHARE opens Reddit's share sheet with the medal, the time and the place", _page_calls.size() == 1
		and _page_calls[-1][0] == "share" and String(_page_calls[-1][1][1]).contains("1:01.50")
		and String(_page_calls[-1][1][1]).contains("#3 of 41 today")
		and String(_page_calls[-1][1][1]).begins_with(hud.MEDAL_EMOJI.get(hud._last_medal, "🏁") + " I drove"),
		str(_page_calls))
	hud._comment_btn.pressed.emit()
	await _frames(2)
	_check("COMMENT only opens the page's sheet (the player confirms there)",
		_page_calls[-1][0] == "comment" and not _calls.any(func(c: Array) -> bool: return c[1] == "/api/comment"))
	_check("... and once posted it says so and is not offered again",
		hud._comment_btn.text == "COMMENTED" and hud._comment_btn.disabled, hud._comment_btn.text)
	hud._join_btn.pressed.emit()
	await _frames(2)
	_check("JOIN asks the server, then says JOINED", _calls[-1][1] == "/api/join" and reddit.joined
		and hud._join_btn.text == "JOINED" and hud._join_btn.disabled, hud._join_btn.text)
	reddit.username = ""
	hud.show_daily_result({"accepted": false, "next_ms": 1000, "at_msec": Time.get_ticks_msec()})
	await _frames(2)
	_check("logged out, it offers Reddit's log-in instead of a place", hud._login_btn.visible
		and not hud._daily_rank.visible and not hud._rank_plate.visible
		and hud._daily_chips.get_child_count() == 0 and not hud._flair_btn.visible)
	_check("... SHARE still works, COMMENT and JOIN need an account", hud._share_btn.visible
		and not hud._comment_btn.visible and not hud._join_btn.visible)
	hud._login_btn.pressed.emit()
	_check("LOG IN asks the page for Reddit's prompt", _page_calls[-1][0] == "login", str(_page_calls[-1]))
	reddit.username = "local_driver"
	hud.show_daily_result({})
	_check("no answer from Reddit is said plainly", hud._daily_rank.text == "COULDN'T REACH REDDIT")
	hud.ui_action.emit("leaderboard")
	await _frames(4)
	_check("Leaderboard opens on TODAY", current_scene.has_method("_board_title")
		and current_scene._board_title(current_scene._board) == "TODAY")
	print("results card on a past circuit")
	game.show_day(1)
	game.daily_index()
	game.current_level = game.DAILY_SLOT
	var runs_before: int = _calls.filter(func(c: Array) -> bool: return c[1] == "/api/run").size()
	reddit.day_rank = 12   # the post's own place: a run on another day must not roll from it nor change it
	change_scene_to_file("res://scenes/Main.tscn")
	await _frames(4)
	race = current_scene
	hud = race.get_node("HUD")
	race._elapsed = 61.5
	race._best_lap_run = 20.1
	race._finish()
	await _frames(2)
	var past_rolled: String = hud._rank_num.text
	await _frames(70)
	var run_calls: Array = _calls.filter(func(c: Array) -> bool: return c[1] == "/api/run")
	_check("a finish on a past circuit posts that day's level id",
		run_calls.size() == runs_before + 1 and run_calls[-1][2].get("levelId") == 1001, str(run_calls.slice(-1)))
	_check("the plate names the raced day, rolling from the field size",
		hud._rank_plate.visible and hud._rank_caption.text == "TOP 10 ON DAY 1" and hud._rank_num.text == "#3"
		and past_rolled == "#41", "%s / %s" % [hud._rank_caption.text, past_rolled])
	_check("a past circuit's run leaves the post's own place alone", reddit.day_rank == 12, str(reddit.day_rank))
	_check("COMMENT is not offered for a past circuit, SHARE names it",
		not hud._comment_btn.visible and hud._share_btn.visible and "Daily Circuit #1" in hud.share_text()
		and "today" not in hud.share_text() and "#3 of 41" in hud.share_text(), hud.share_text())
	change_scene_to_file("res://scenes/Main.tscn")
	await _frames(4)
	race = current_scene
	race._elapsed = 61.5
	race._best_lap_run = 20.1
	race._finish()
	await _frames(2)
	run_calls = _calls.filter(func(c: Array) -> bool: return c[1] == "/api/run")
	_check("a retry posts the same day's id again", run_calls.size() == runs_before + 2
		and run_calls[-1][2].get("levelId") == 1001, str(run_calls.slice(-1)))
	board.fetch_top(board.DAY)
	await _frames(2)
	_check("the DAY board asks for the shown day", _calls[-1][1] == "/api/leaderboard?board=day&limit=25&day=1",
		_calls[-1][1])
	board.fetch_top(board.WEEK)
	await _frames(2)
	_check("the WEEK board is that day's week", _calls[-1][1] == "/api/leaderboard?board=week&limit=25&day=1", _calls[-1][1])
	hud = race.get_node("HUD")
	hud.ui_action.emit("leaderboard")
	await _frames(4)
	_check("the Leaderboard screen titles it DAY 1", current_scene.has_method("_board_title")
		and current_scene._board_title(1) == "DAY 1", "")
	game.shown_day = 0
	game.daily_index()

	# Put the player's save back exactly as it was.
	if had_save:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		f.store_string(save_before)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	game.load_progress()
	_check("the save file was put back", (FileAccess.get_file_as_string(SAVE_PATH) if had_save else "") == save_before)

	print("level select")
	var diagram_script := load("res://scripts/track_diagram.gd")
	for size in [Vector2i(1280, 720), Vector2i(390, 760)]:
		root.size = size
		change_scene_to_file("res://scenes/LevelSelect.tscn")
		await _frames(4)
		var maps: Array = current_scene.find_children("*", "Control", true, false).filter(
			func(n: Node) -> bool: return n.get_script() == diagram_script)
		var buttons: Array = current_scene.find_children("*", "Button", true, false)
		var texts: Array = buttons.map(func(b: Button) -> String: return b.text)
		_check("on Reddit (%dx%d) it shows only today's circuit, as a diagram" % [size.x, size.y],
			maps.size() == 1 and maps[0].track == game.get_level(game.DAILY_SLOT)["track"], "maps=%d" % maps.size())
		var labels: Array = current_scene.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
		_check("... named with its weekday and difficulty", "TUESDAY · DIFFICULTY 2/7" in labels
			and "CIRCUIT #2" in labels, str(labels))
		var plain: Array = texts.filter(func(t: String) -> bool: return t != "")
		_check("... with DRIVE, Back, How to Play and Casual, and no other level", plain.size() == 4
			and "DRIVE" in texts and "?  HOW TO PLAY" in texts and "Back" in texts and "CASUAL" in texts,
			str(texts))
		_check("... and the two arrows of the day (nothing else)", texts.size() - plain.size() == 2, str(texts))
	_check("a finished daily circuit offers no next level", not game.has_next_level(game.DAILY_SLOT))

	print("past circuits")
	game.shown_day = 0
	reddit.apply_init({"username": "local_driver", "day": 3, "levelId": game.DAILY_ID_BASE + 3,
		"subreddit": "fourwd_test", "currentDay": 3})
	_check("current_day reads currentDay", reddit.current_day == 3)
	_check("show_day refuses day 0 and a future day", not game.show_day(0) and not game.show_day(4)
		and game.daily_day() == 3)
	_check("show_day(1) shows day 1's circuit, open to drive", game.show_day(1) and game.daily_day() == 1
		and game.daily_index() == game.DAILY_SLOT and game.level_id(game.DAILY_SLOT) == 1001
		and game.is_unlocked(game.DAILY_SLOT) and not game.is_today_shown())
	_check("date_label is the day's UTC date", game.date_label(1) == "16 NOV" and game.date_label(3) == "18 NOV"
		and game.date_label(16) == "1 DEC", game.date_label(16))
	game.shown_day = 0
	_check("shown_day 0 is the post's day", game.daily_day() == 3 and game.is_today_shown())
	for size in [Vector2i(1280, 720), Vector2i(390, 760)]:
		root.size = size
		game.shown_day = 0
		change_scene_to_file("res://scenes/LevelSelect.tscn")
		await _frames(4)
		var labels: Array = current_scene.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
		_check("(%dx%d) day 3 reads TODAY'S CIRCUIT with its DAY tag" % [size.x, size.y],
			"TODAY'S CIRCUIT" in labels and "DAY 3 · 18 NOV" in labels, str(labels))
		var arrows: Array = current_scene.find_children("*", "Button", true, false).filter(
			func(b: Button) -> bool: return b.text == "")
		_check("... both arrows there, the next one off", arrows.size() == 2 and not arrows[0].disabled
			and arrows[1].disabled, str(arrows.size()))
		await _key(KEY_LEFT)
		await _frames(4)
		labels = current_scene.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
		_check("... Left steps back to a PAST CIRCUIT", "PAST CIRCUIT" in labels and "DAY 2 · 17 NOV" in labels
			and "CIRCUIT #2" in labels and "TODAY'S CIRCUIT" not in labels, str(labels))
		await _key(KEY_RIGHT)
		await _frames(4)
		await _key(KEY_RIGHT)
		await _frames(4)
		labels = current_scene.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
		arrows = current_scene.find_children("*", "Button", true, false).filter(
			func(b: Button) -> bool: return b.text == "")
		_check("... Right returns to day 3 and stops there", "TODAY'S CIRCUIT" in labels
			and "DAY 3 · 18 NOV" in labels and arrows.size() == 2 and arrows[1].disabled, str(labels))
	print("the arrows stay put as the day steps (1280x720)")
	root.size = Vector2i(1280, 720)
	game.shown_day = 0
	reddit.apply_init({"username": "local_driver", "day": 12, "levelId": game.DAILY_ID_BASE + 12,
		"subreddit": "fourwd_test", "currentDay": 12})
	change_scene_to_file("res://scenes/LevelSelect.tscn")
	await _frames(4)
	var left_x: Array = []
	var right_x: Array = []
	for step in 4:   # day 12, 11, 10, 9
		var ar: Array = current_scene.find_children("*", "Button", true, false).filter(
			func(b: Button) -> bool: return b.text == "")
		left_x.append(ar[0].global_position.x)
		right_x.append(ar[1].global_position.x)
		await _key(KEY_LEFT)
		await _frames(4)
	_check("the back arrow does not move between TODAY'S (12) and PAST (11)", is_equal_approx(left_x[0], left_x[1]),
		str(left_x))
	_check("the forward arrow does not move from DAY 10 to DAY 9", is_equal_approx(right_x[2], right_x[3]),
		str(right_x))
	_check("the back arrow holds still down the whole walk", is_equal_approx(left_x[1], left_x[3]), str(left_x))
	_check("day 1 has its back arrow off", game.show_day(1))
	change_scene_to_file("res://scenes/LevelSelect.tscn")
	await _frames(4)
	var ar1: Array = current_scene.find_children("*", "Button", true, false).filter(
		func(b: Button) -> bool: return b.text == "")
	_check("... on day 1 the back arrow is disabled", ar1[0].disabled and not ar1[1].disabled)
	game.shown_day = 0
	reddit.apply_init({"username": "local_driver", "day": 2, "levelId": game.DAILY_ID_BASE + 2,
		"isToday": false, "currentDay": 5, "subreddit": "fourwd_test"})
	_check("an older post: newest_day is the real today, and it can be shown",
		game.newest_day() == 5 and game.show_day(5) and game.daily_day() == 5 and game.is_today_shown())
	_check("... and the post's own day stays showable", game.show_day(2) and game.shown_day == 2)
	game.shown_day = 0
	reddit.apply_init({"username": "local_driver", "day": 2, "levelId": daily_id, "subreddit": "fourwd_test"})
	game.daily_index()
	game.casual = true
	change_scene_to_file("res://scenes/LevelSelect.tscn")
	await _frames(4)
	var cards: Array = current_scene.find_children("*", "Button", true, false).filter(
		func(b: Button) -> bool: return b.text == "" and not b.disabled)
	_check("casual on Reddit shows every map, all open", cards.size() == game.level_count(),
		"open cards=%d" % cards.size())
	_check("... and a casual finish offers the next map", game.has_next_level(1))
	game.casual = false

	print("opening a Reddit post")
	reddit.start_handled = false
	reddit.start_screen = ""
	change_scene_to_file("res://scenes/MainMenu.tscn")
	await _frames(4)
	_check("the game opens straight on Today's Circuit", current_scene.scene_file_path == "res://scenes/LevelSelect.tscn",
		current_scene.scene_file_path)
	change_scene_to_file("res://scenes/MainMenu.tscn")
	await _frames(4)
	_check("Back from there shows the menu (no bounce, no forced How to Play)",
		current_scene.scene_file_path == "res://scenes/MainMenu.tscn", current_scene.scene_file_path)
	reddit.start_handled = false
	reddit.start_screen = "leaderboard"
	change_scene_to_file("res://scenes/MainMenu.tscn")
	await _frames(4)
	_check("the post's Leaderboard button opens the boards", current_scene.scene_file_path == "res://scenes/Leaderboard.tscn",
		current_scene.scene_file_path)
	reddit.start_screen = ""

	print("mute")
	var was_muted: bool = game.is_muted()
	var bus_before := AudioServer.is_bus_mute(0)
	game.set_muted(true)
	_check("muting silences the master bus", AudioServer.is_bus_mute(0) and game.is_muted())
	game.set_muted(false)
	_check("unmuting restores it", not AudioServer.is_bus_mute(0) and not game.is_muted())
	_check("the mute button exists on top of every screen",
		root.get_node_or_null("/root/MuteButton") != null and root.get_node("/root/MuteButton").layer > 1)
	game.set_muted(was_muted)
	_check("the setting was put back", game.is_muted() == was_muted and AudioServer.is_bus_mute(0) == bus_before)

	reddit.transport = Callable()
	reddit.avatar_transport = Callable()
	reddit.page_transport = Callable()
	reddit.daily_level_id = -1
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/LevelSelect.tscn")
	await _frames(4)
	_check("off Reddit, level select builds a card per level",
		current_scene.find_children("*", "Button", true, false).size() >= game.level_count() + 1)
	_check("... and a finished level offers the next one", game.has_next_level(0))
	print("")
	print("RESULT: ", "ALL PASSED" if _failures == 0 else "%d FAILED" % _failures)
	quit(1 if _failures > 0 else 0)
