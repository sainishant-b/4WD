extends Control
## Online leaderboard screen (via the Leaderboard autoload). Pick a board, see
## the ranked times.
##
## Inside a Reddit post the boards are WEEK, the week's championship (each
## day's top 10 score points, Monday's circuit to Sunday's; most points on top),
## then TODAY (fastest on the day's circuit; the results card's Leaderboard
## button opens here). When a past circuit is the one shown (`Game.shown_day`)
## that tab reads "DAY n" and lists that day's times. The player is their
## Reddit account, and each row shows the player's snoovatar (`AvatarBadge`; their initial when they have none).
## Elsewhere (Appwrite) there is one board per level, initials only, and a box
## to type a display name.
##
## `_build()` runs again when `Layout` flips, narrowing the column. The boards
## are tabs between a < and a > button (the shown one gold, the others cream);
## a portrait phone with more boards than fit (the seven level boards off
## Reddit) gets a < Board > stepper instead. The arrows were key-cap pictures
## until 2026-11-30, and the user clicked them: "these buttons ... are not
## working".
##
## A board's rows fade in one after another; the player's own row (picked out
## in red-orange) then glides into view and glows twice.
##
## Keys: Left / Right step through the boards (the arrow buttons), R
## refreshes, Esc goes back (UiFeel.bind_key).

const WIDE_WIDTH := 560.0
const ROWS := 25
const AVATAR_PX := 30.0
const PHONE_TABS := 3           # more boards than this on a phone -> a stepper

const WEEK_SLOT := -1
const DAY_SLOT := -2
var _boards: Array[int] = []    # level slots, or WEEK_SLOT / DAY_SLOT
var _board: int = 0             # index into _boards
var _rows_box: VBoxContainer
var _scroll: ScrollContainer
var _mine: PanelContainer = null   # the player's own row on the board shown
var _status: Label
var _board_btns: Array = []     # one tab per board (not in the stepper)
var _board_name: Label = null   # the stepper's current board


func _ready() -> void:
	Leaderboard.scores_loaded.connect(_on_scores_loaded)
	Leaderboard.request_failed.connect(_on_request_failed)
	Reddit.init_loaded.connect(_rebuild)   # the username can arrive after the screen opens
	Layout.changed.connect(_rebuild)
	if Leaderboard.open_on_day and Leaderboard.has_week():
		_board = 1   # TODAY sits right after WEEK (see _build)
	Leaderboard.open_on_day = false
	_build()


func _rebuild() -> void:
	Layout.clear(self)
	_board_btns.clear()
	_board_name = null
	_build()


func _build() -> void:
	var narrow := Layout.portrait
	var width := Layout.PORTRAIT_CONTENT_WIDTH if narrow else WIDE_WIDTH

	_boards.clear()
	if Leaderboard.has_week():
		_boards.append(WEEK_SLOT)
		_boards.append(DAY_SLOT)
	else:
		for i in Game.level_count():
			_boards.append(i)
	_board = clampi(_board, 0, _boards.size() - 1)

	HudStyle.add_backdrop(self)

	var title := Label.new()
	title.text = "LEADERBOARD"
	title.add_theme_font_size_override("font_size", 34 if narrow else 44)
	HudStyle.style_title(title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 30.0 if narrow else 22.0
	title.offset_bottom = title.offset_top + 56.0
	add_child(title)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 70.0   # keep the column clear of the title
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.custom_minimum_size = Vector2(width, 0)
	center.add_child(col)

	col.add_child(_build_identity())
	col.add_child(_build_picker(narrow))

	_status = Label.new()
	_status.theme_type_variation = "LabelBody"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(width, 44)
	_status.add_theme_color_override("font_color", Palette.TEXT_LIGHT_MUTED)
	col.add_child(_status)

	var panel := PanelContainer.new()
	var box := HudStyle.panel()
	box.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", box)
	panel.custom_minimum_size = Vector2(width, 300 if narrow else 330)
	col.add_child(panel)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(_scroll)
	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", 4)
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_rows_box)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	col.add_child(btn_row)
	var refresh := _btn(btn_row, "Refresh", "ButtonSecondary")
	refresh.pressed.connect(func(): _select(_board))
	UiFeel.bind_key(refresh, [KEY_R])
	var back := _btn(btn_row, "Back", "ButtonGhost")
	back.pressed.connect(func(): Game.goto_menu())
	UiFeel.bind_key(back, [KEY_ESCAPE])

	_select(_board)


## Who the player is on the board: their Reddit account inside a post, or a
## name they type (used when their times are submitted) elsewhere.
func _build_identity() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var label := Label.new()
	label.add_theme_color_override("font_color", Palette.TEXT_LIGHT_MUTED)
	row.add_child(label)
	if Reddit.is_available():
		if Reddit.username != "":
			label.text = "Racing as"
			var avatar := AvatarBadge.new()
			avatar.setup(Reddit.username, Reddit.avatar_url, AVATAR_PX)
			row.add_child(avatar)
			var who := Label.new()
			who.text = "u/" + Reddit.username
			who.add_theme_color_override("font_color", Palette.GOLD)
			row.add_child(who)
		else:
			label.text = "Log in to Reddit to appear on the board"
		return row
	label.text = "Your name"
	var name_edit := LineEdit.new()
	name_edit.text = Game.get_player_name()
	name_edit.max_length = 24
	name_edit.custom_minimum_size = Vector2(240, 44)
	name_edit.text_submitted.connect(func(t): Game.set_player_name(t))
	name_edit.focus_exited.connect(func(): Game.set_player_name(name_edit.text))
	row.add_child(name_edit)
	return row


## Board picker: < [tab per board] > (the shown board's tab gold). A phone
## has no room for seven tabs, so with more than `PHONE_TABS` boards it is a
## < Board > stepper. The arrows step to the board before / after (wrapping)
## and take Left / Right.
func _build_picker(narrow: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	if _boards.size() > 1:
		_arrow(row, HudStyle.ICON_BACK, KEY_LEFT, -1)
	if narrow and _boards.size() > PHONE_TABS:
		_board_name = Label.new()
		_board_name.custom_minimum_size = Vector2(170, 0)
		_board_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_board_name.add_theme_font_size_override("font_size", 22)
		HudStyle.style_title(_board_name)
		row.add_child(_board_name)
	else:
		for i in _boards.size():
			var at := i
			var b := _btn(row, _board_title(i), "ButtonGhost")
			b.custom_minimum_size = Vector2(112 if narrow else 124, 46)
			b.add_theme_font_size_override("font_size", 16)
			b.pressed.connect(func(): _select(at))
			_board_btns.append(b)
	if _boards.size() > 1:
		_arrow(row, HudStyle.ICON_NEXT, KEY_RIGHT, 1)
	return row


## A square cream arrow button that steps `step` boards along (wrapping).
func _arrow(row: HBoxContainer, icon_path: String, key: Key, step: int) -> void:
	var b := _btn(row, "", "ButtonGhost")
	b.custom_minimum_size = Vector2(52, 46)
	b.icon = HudStyle.icon(icon_path, Palette.TEXT, 22, 3.4)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.expand_icon = false
	b.pressed.connect(func(): _select(posmod(_board + step, _boards.size())))
	UiFeel.bind_key(b, [key], [], false)   # the arrow is its own key cap


func _btn(parent: Node, text: String, variation := "") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(150, 46)
	b.focus_mode = Control.FOCUS_NONE
	if variation != "":
		b.theme_type_variation = variation
	parent.add_child(b)
	return b


func _is_week(at: int) -> bool:
	return _boards[at] == WEEK_SLOT


func _is_day(at: int) -> bool:
	return _boards[at] == DAY_SLOT


func _board_title(at: int) -> String:
	if _is_week(at):
		return "WEEK"
	if _is_day(at):
		return "TODAY" if Game.is_today_shown() else "DAY %d" % Game.daily_day()
	return String(Game.get_level(_boards[at])["name"]).to_upper()


## The id the Leaderboard autoload knows this board by.
func _board_id(at: int) -> int:
	if _is_week(at):
		return Leaderboard.WEEK
	if _is_day(at):
		return Leaderboard.DAY
	return Game.level_id(_boards[at])


func _select(at: int) -> void:
	_board = at
	for i in _board_btns.size():
		# The shown board is the gold one; the rest stay cream.
		_board_btns[i].theme_type_variation = "" if i == at else "ButtonGhost"
	if _board_name != null:
		_board_name.text = _board_title(at)
	_clear_rows()
	if not Leaderboard.configured():
		_status.text = "Online leaderboard isn't set up yet — add your Appwrite keys in scripts/leaderboard.gd."
		return
	_status.text = "Loading…"
	Leaderboard.fetch_top(_board_id(at), ROWS)


func _on_scores_loaded(level: int, rows: Array) -> void:
	if level != _board_id(_board):
		return
	_clear_rows()
	_status.text = _summary(rows.size())
	var rank := 1
	for r in rows:
		var score := "%d PTS" % int(r.get("points", 0)) if _is_week(_board) \
			else Game.format_time(int(r["time_ms"]) / 1000.0)
		_add_row(rank, String(r["name"]), score, String(r.get("avatar", "")))
		rank += 1
	_reveal_rows()


## The rows fade in top to bottom; then the player's own row glides into the
## middle of the list (if it has to) and glows twice.
func _reveal_rows() -> void:
	var rows := _rows_box.get_children()
	for i in rows.size():
		var row: Control = rows[i]
		row.modulate.a = 0.0
		var tw := row.create_tween()
		tw.tween_interval(mini(i, 12) * 0.03)
		tw.tween_property(row, "modulate:a", 1.0, 0.2)
	var mine := _mine
	if mine == null:
		return
	await get_tree().process_frame
	await get_tree().process_frame   # the rows have their sizes now
	if not is_instance_valid(mine) or mine != _mine:
		return
	var most := maxf(0.0, _rows_box.size.y - _scroll.size.y)
	var target := clampf(mine.position.y - (_scroll.size.y - mine.size.y) * 0.5, 0.0, most)
	var tw := create_tween()
	tw.tween_property(_scroll, "scroll_vertical", int(target), 0.45) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var box: StyleBoxFlat = mine.get_theme_stylebox("panel")
	var glow := func(a: float) -> void: box.bg_color = Color(Palette.POP, a)
	for k in 2:
		tw.tween_method(glow, 0.16, 0.4, 0.22)
		tw.tween_method(glow, 0.4, 0.16, 0.34)


## The line under the picker: what this board ranks, and where the player is.
func _summary(shown: int) -> String:
	var info := Leaderboard.last_info
	var text := ""
	if _is_week(_board):
		var same_week := (Game.daily_day() - 1) / 7 == (Reddit.current_day - 1) / 7   # weeks run Monday-Sunday from Day 1
		text = ("This week" if same_week else "That week") + ", Monday to Sunday: each day's top 10 score 25-18-15-12-10-8-6-4-2-1."
		if Reddit.username != "":
			var done := [int(info.get("week_done", 0)), int(info.get("week_total", 7))]
			if int(info.get("me_rank", 0)) > 0:
				text += "\nYou are #%d of %d: %d PTS, %d of %d circuits." % [
					int(info["me_rank"]), int(info.get("players", shown)), int(info.get("me_points", 0)), done[0], done[1]]
			else:
				text += "\nYou: 0 PTS so far, %d of %d circuits. A top 10 finish scores." % done
		return text
	elif shown == 0:
		text = "No times yet — be the first to set one!"
	elif _is_day(_board):
		var idx := Game.daily_index()
		var level_name := String(Game.get_level(idx)["name"]) if idx >= 0 else "today's circuit"
		text = "Fastest on %s%s. Top %d shown; the top 10 score WEEK points." % [
			level_name, " today" if Game.is_today_shown() else ", day %d" % Game.daily_day(), shown]
	else:
		text = "Best time on this map. Top %d shown." % shown
	if int(info.get("me_rank", 0)) > 0:
		text += "\nYou are #%d of %d, with %s." % [
			int(info["me_rank"]), int(info.get("players", shown)),
			Game.format_time(int(info.get("me_time_ms", 0)) / 1000.0),
		]
	return text


func _on_request_failed(message: String) -> void:
	_status.text = "Couldn't reach the leaderboard (%s)." % message


func _clear_rows() -> void:
	_mine = null
	for c in _rows_box.get_children():
		c.queue_free()


## One ranked line: a badge (medal colours for the top three), the player's
## avatar, the name, the time (or WEEK points). The player's own line is picked
## out in red-orange.
func _add_row(rank: int, who: String, score: String, avatar_url := "") -> void:
	var mine := Reddit.username != "" and who == Reddit.username
	var line := PanelContainer.new()
	var back := HudStyle.pill(Color(Palette.SURFACE_INSET, 1.0 if rank % 2 == 1 else 0.0), 10)
	if mine:
		back.bg_color = Color(Palette.POP, 0.16)
		back.border_color = Palette.POP
		back.set_border_width_all(2)
	back.content_margin_left = 8.0
	back.content_margin_right = 12.0
	back.content_margin_top = 4.0
	back.content_margin_bottom = 4.0
	line.add_theme_stylebox_override("panel", back)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if mine:
		_mine = line

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	line.add_child(row)

	var badge := Label.new()
	badge.text = str(rank)
	badge.custom_minimum_size = Vector2(38, 26)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var medals := [Palette.MEDAL_GOLD, Palette.MEDAL_SILVER, Palette.MEDAL_BRONZE]
	if rank <= 3:
		badge.add_theme_stylebox_override("normal", HudStyle.chip(medals[rank - 1]))
		badge.add_theme_color_override("font_color", Palette.TEXT_ON_GOLD)
	else:
		var plain := HudStyle.pill(Palette.STROKE)
		badge.add_theme_stylebox_override("normal", plain)
		badge.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	row.add_child(badge)

	var avatar := AvatarBadge.new()
	avatar.setup(who, avatar_url, AVATAR_PX)
	row.add_child(avatar)

	var name_lbl := Label.new()
	name_lbl.text = who
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.clip_text = true
	name_lbl.add_theme_color_override("font_color", Palette.POP_DEEP if mine else Palette.TEXT)
	row.add_child(name_lbl)

	var time_lbl := Label.new()
	time_lbl.text = score
	time_lbl.custom_minimum_size = Vector2(96, 0)
	time_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(time_lbl)
	_rows_box.add_child(line)
