extends Control
## Picks the circuit to race, in the mode `Game.casual` says.
##
## Ranked inside a Reddit post it is the post's day's circuit ("Today's circuit",
## with ◀ ▶ to step back to earlier days): the day's generated
## circuit (`Game.DAILY_SLOT`; difficulty 1 on Mondays up to 7 on Sundays),
## drawn as a diagram, with its top speed, your best, its medal times, a big DRIVE button,
## and Back, How to Play and Casual under it. It is the first screen a Reddit
## player sees (main_menu.gd sends them here), so the race is one tap away. On
## a computer in Reddit's phone-shaped "Mobile" frame a line under the buttons
## suggests its "Desktop" size (`Layout.computer`).
##
## Everywhere else, and in casual on Reddit too, it is a grid of level cards
## (raised cream tiles with a colour bar along the top). Ranked: the bar is the
## medal's colour, gold while unraced, grey while locked; unlocked ones show best
## time + medal, locked ones are faded and say what to finish first. Casual:
## every map is open and shows its casual best, and a SPEED row above the cards
## picks the car's speed (EASY / MEDIUM / HARD; the cards then show that speed's
## top speed and bests). Four columns on a desktop window, two on a portrait
## phone; Back sits under the grid's left edge, the two one column.
##
## `_build()` runs again when `Layout` flips, and on Reddit when the day's data
## arrives (it can land after the engine has started).
##
## Keys (UiFeel.bind_key, caps on the buttons): 1-7 race that level (open ones
## only), E / M / H pick the casual speed, Esc goes back; on Today's Circuit
## Enter drives, H opens How to Play and C Casual, Left / Right step the day
## (the arrows round the DAY tag: any earlier circuit, never a future day).


func _ready() -> void:
	Layout.changed.connect(_rebuild)
	Reddit.init_loaded.connect(_rebuild)
	_build()


func _rebuild() -> void:
	Layout.clear(self)
	_build()


func _build() -> void:
	if Reddit.is_available() and not Game.casual:
		_build_daily()
		return
	var narrow := Layout.portrait

	HudStyle.add_backdrop(self)

	var title := Label.new()
	title.text = "CASUAL" if Game.casual else "SELECT LEVEL"
	title.add_theme_font_size_override("font_size", 34 if narrow else 44)
	HudStyle.style_title(title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 28.0 if narrow else 48.0
	title.offset_bottom = title.offset_top + 60.0
	add_child(title)

	# What this mode is, in a few words.
	var rules := _line(
		"3 LAPS  ·  NO WALL-HIT LIMIT  ·  JUST THE TIME" if Game.casual
		else "1 LAP  ·  %d WALL HITS AND YOU'RE OUT" % Game.MAX_WALL_TOUCHES,
		14 if narrow else 16, Palette.TEXT_LIGHT)
	rules.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	rules.offset_top = title.offset_bottom - 4.0
	rules.offset_bottom = rules.offset_top + 24.0
	add_child(rules)
	var top := rules.offset_bottom

	if Game.casual:
		var picker := CenterContainer.new()
		picker.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		picker.offset_top = top + (8.0 if narrow else 10.0)
		picker.offset_bottom = picker.offset_top + 42.0
		picker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picker.add_child(_speed_picker(narrow))
		add_child(picker)
		top = picker.offset_bottom

	# The grid with Back under its left edge, as one column in the middle
	# (2026-12-01, the user: "align them"; Back sat alone in the screen's
	# corner, far from the cards on a wide window or a tablet).
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = top
	center.offset_bottom = -16.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 24 if narrow else 32)
	center.add_child(column)

	var grid := GridContainer.new()
	grid.columns = 2 if narrow else mini(Game.level_count(), 4)
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	column.add_child(grid)

	for i in Game.level_count():
		grid.add_child(_make_card(i, narrow))

	column.add_child(_back_button(narrow))


## Back to the menu, as on Today's Circuit: cream, its arrow before the word.
func _back_button(narrow: bool) -> Button:
	var back := Button.new()
	back.text = "Back"
	back.theme_type_variation = "ButtonGhost"
	back.icon = HudStyle.icon(HudStyle.ICON_BACK, Palette.TEXT, 20, 3.2)
	back.custom_minimum_size = Vector2(140, 54 if narrow else 50)
	back.add_theme_font_size_override("font_size", 16 if narrow else 18)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(func(): Game.goto_menu())
	UiFeel.bind_key(back, [KEY_ESCAPE])
	return back


## Casual's car speed: SPEED, then EASY / MEDIUM / HARD side by side, the
## picked one gold. A press saves it and redraws the screen (the cards show
## that speed's top speeds and bests).
func _speed_picker(narrow: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var cap := _line("SPEED", 14 if narrow else 16, Palette.TEXT_LIGHT)
	cap.custom_minimum_size = Vector2(0 if narrow else 70, 0)
	row.add_child(cap)
	for s in Game.SPEED_NAMES.size():
		var b := Button.new()
		b.text = String(Game.SPEED_NAMES[s])
		b.theme_type_variation = "" if s == Game.casual_speed else "ButtonGhost"
		b.custom_minimum_size = Vector2(96 if narrow else 118, 42)
		b.add_theme_font_size_override("font_size", 15 if narrow else 16)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			if s != Game.casual_speed:
				Game.set_casual_speed(s)
				_rebuild.call_deferred())
		row.add_child(b)
		UiFeel.bind_key(b, [OS.find_keycode_from_string(b.text.left(1))])   # E / M / H
	return row


## Reddit: the post's day's one circuit (◀ ▶ step to earlier days). A tilted DAY tag and the title, then a cream
## card: the track on a deep-blue screen, the weekday + the level's name with a
## 1 LAP tag, TOP SPEED and YOUR BEST tiles sunk into the card, and the medal
## times. Under it a full-width DRIVE, then Back, How to Play, Casual. On a phone
## all of that stacks; on a desktop the track sits beside the details and the
## buttons go under the details. A chequered strip runs along the bottom.
func _build_daily() -> void:
	var narrow := Layout.portrait
	HudStyle.add_backdrop(self)
	HudStyle.add_chequer(self)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14 if narrow else 18)
	if narrow:
		col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		col.offset_left = 16.0
		col.offset_right = -16.0
		col.offset_top = 18.0
		col.offset_bottom = -(HudStyle.CHEQUER + 20.0)
		add_child(col)
	else:
		var center := CenterContainer.new()
		center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		center.offset_bottom = -(HudStyle.CHEQUER + 8.0)
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(center)
		center.add_child(col)

	# The DAY tag and the title: stacked on a phone (the top-right corner is the
	# mute button's), side by side on a desktop.
	var title := Label.new()
	title.text = "TODAY'S CIRCUIT" if Game.is_today_shown() else "PAST CIRCUIT"
	title.add_theme_font_size_override("font_size", 34 if narrow else 44)
	HudStyle.style_title(title)
	if not narrow:
		# The arrows sit beside the title: it keeps the width of the wider of its
		# two wordings, so the back arrow stays under the pointer as the day steps.
		var tfont := title.get_theme_font("font")
		var tsize := title.get_theme_font_size("font_size")
		var wide := 0.0
		for w in ["TODAY'S CIRCUIT", "PAST CIRCUIT"]:
			wide = maxf(wide, tfont.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, tsize).x)
		title.custom_minimum_size.x = ceilf(wide) + 8.0
	var head: BoxContainer = VBoxContainer.new() if narrow else HBoxContainer.new()
	head.add_theme_constant_override("separation", 10 if narrow else 20)
	if not narrow:
		head.add_child(title)
	if Game.daily_day() > 0:
		head.add_child(_day_row(Game.daily_day()))
	if narrow:
		head.add_child(title)
	col.add_child(head)

	var idx := Game.daily_index()
	if idx < 0:
		col.add_child(_line("Loading today's circuit...", 20, Palette.TEXT_LIGHT_MUTED))
		col.add_child(_daily_buttons(narrow, false))
		return
	var lv := Game.get_level(idx)

	var card := PanelContainer.new()
	var card_box := HudStyle.panel(22)
	card_box.set_content_margin_all(12 if narrow else 20)
	card_box.shadow_size = 18
	card_box.shadow_offset = Vector2(0, 10)
	card.add_theme_stylebox_override("panel", card_box)
	col.add_child(card)

	var map := TrackDiagram.new()
	map.track = lv["track"]
	var details := _daily_details(idx, lv, narrow)
	var drive := _drive_button(idx, narrow)
	var buttons := _daily_buttons(narrow, true)

	if narrow:
		var body := VBoxContainer.new()
		body.add_theme_constant_override("separation", 10)
		card.add_child(body)
		map.custom_minimum_size = Vector2(0, 196)
		body.add_child(map)
		body.add_child(details)
		col.add_child(drive)
		col.add_child(buttons)
		if Layout.computer:
			# Reddit's expanded game on a computer opens in its phone-shaped
			# "Mobile" frame; its menu at the top has a wider "Desktop" one
			# (2026-12-01, the user; the app cannot pick it).
			col.add_child(_line("For a wider view, pick Desktop in the menu at the top", 14, Palette.TEXT_LIGHT_MUTED))
	else:
		var body := HBoxContainer.new()
		body.add_theme_constant_override("separation", 24)
		card.add_child(body)
		map.custom_minimum_size = Vector2(500, 350)
		body.add_child(map)
		var side := VBoxContainer.new()
		side.add_theme_constant_override("separation", 14)
		side.custom_minimum_size = Vector2(340, 0)
		body.add_child(side)
		side.add_child(details)
		var gap := Control.new()
		gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		side.add_child(gap)
		side.add_child(drive)
		side.add_child(buttons)


## [<] DAY n · date [>]: the arrows step to the day before / after (disabled at
## day 1 and at the newest day), then redraw the screen.
func _day_row(day: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_day_arrow(HudStyle.ICON_BACK, KEY_LEFT, day - 1, day <= 1))
	var tag := HudStyle.tag("DAY %d · %s" % [day, Game.date_label(day)], Palette.POP)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Centred in a slot as wide as the longest tag, so the arrows never drift.
	var slot := CenterContainer.new()
	var font := get_theme_default_font()
	slot.custom_minimum_size.x = ceilf(font.get_string_size("DAY 000 · 00 MMM", HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x) + 40.0
	slot.add_child(tag)
	row.add_child(slot)
	row.add_child(_day_arrow(HudStyle.ICON_NEXT, KEY_RIGHT, day + 1, day >= Game.newest_day()))
	return row


## A cream arrow (as the leaderboard's) that shows day `to`.
func _day_arrow(icon_path: String, key: Key, to: int, off: bool) -> Button:
	var b := Button.new()
	b.theme_type_variation = "ButtonGhost"
	b.custom_minimum_size = Vector2(52, 46)
	b.icon = HudStyle.icon(icon_path, Palette.TEXT, 22, 3.4)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.expand_icon = false
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = off
	b.pressed.connect(func() -> void:
		if Game.show_day(to):
			_rebuild.call_deferred())
	UiFeel.bind_key(b, [key], [], false)   # the arrow is its own key cap
	return b


## The circuit's weekday and name with a 1 LAP tag, the TOP SPEED / YOUR BEST
## tiles and the three medal targets.
func _daily_details(idx: int, lv: Dictionary, narrow: bool) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	box.add_child(head)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	var kicker := _line("%s CIRCUIT" % Game.weekday_of(idx), 12, Palette.TEXT_MUTED)
	if lv.has("tier"):
		kicker.text = "%s · DIFFICULTY %d/7" % [Game.weekday_of(idx), int(lv["tier"])]
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	names.add_child(kicker)
	var level_name := _line(String(lv["name"]).to_upper(), 32 if narrow else 36, Palette.TEXT)
	level_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	names.add_child(level_name)
	var laps := _line("%d LAP%s" % [Game.RANKED_LAPS, "" if Game.RANKED_LAPS == 1 else "S"], 13, Palette.TEXT)
	var laps_box := HudStyle.inset(10)
	laps_box.content_margin_left = 10.0
	laps_box.content_margin_right = 10.0
	laps_box.content_margin_top = 5.0
	laps_box.content_margin_bottom = 4.0
	laps.add_theme_stylebox_override("normal", laps_box)
	laps.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(laps)

	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 10)
	box.add_child(tiles)
	tiles.add_child(_stat_tile("TOP SPEED", "%d" % int(lv["max_speed"]), null))
	var best := Game.best_time(idx)
	var medal := Game.best_medal(idx)
	var badge: Control = null
	if best > 0.0 and medal != Game.MEDAL_NONE:
		badge = _chip_label(medal.to_upper(), _medal_color(medal))
	tiles.add_child(_stat_tile("YOUR BEST", Game.format_time(best) if best > 0.0 else "--", badge))

	# The three medal targets as coloured chips of equal width: what to aim for.
	var medals := HBoxContainer.new()
	medals.add_theme_constant_override("separation", 8)
	for m in [Game.MEDAL_GOLD, Game.MEDAL_SILVER, Game.MEDAL_BRONZE]:
		var chip := _chip_label("%s %s" % [m.to_upper(), _short_time(float(lv[m]))], _medal_color(m), 13)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		medals.add_child(chip)
	box.add_child(medals)
	return box


## A figure sunk into the card: a small caption over a big value, and an
## optional chip beside the value.
func _stat_tile(caption: String, value: String, chip: Control) -> PanelContainer:
	var tile := PanelContainer.new()
	var well := HudStyle.inset(14)
	well.content_margin_left = 12.0
	well.content_margin_right = 12.0
	well.content_margin_top = 8.0
	well.content_margin_bottom = 8.0
	tile.add_theme_stylebox_override("panel", well)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	tile.add_child(box)
	var cap := _line(caption, 11, Palette.TEXT_MUTED)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(cap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var figure := _line(value, 24, Palette.TEXT)
	figure.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(figure)
	if chip != null:
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(chip)
	return tile


## The big gold DRIVE, full width, with an arrow just after the word.
func _drive_button(idx: int, narrow: bool) -> Button:
	var drive := Button.new()
	drive.text = "DRIVE"   # gold primary CTA (theme default)
	var font_size := 34 if narrow else 30
	drive.custom_minimum_size = Vector2(0, 70 if narrow else 62)
	drive.add_theme_font_size_override("font_size", font_size)
	drive.pressed.connect(func(): Game.start_level(idx))
	UiFeel.bind_key(drive, [KEY_ENTER])
	var arrow := TextureRect.new()
	arrow.texture = HudStyle.icon(HudStyle.ICON_ARROW, Palette.TEXT_ON_GOLD, 30, 3.2)
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drive.add_child(arrow)
	drive.resized.connect(func() -> void:
		var word := drive.get_theme_font("font").get_string_size(
			drive.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
		).x
		arrow.size = Vector2(30, 30)
		arrow.position = Vector2(drive.size.x * 0.5 + word * 0.5 + 10.0, (drive.size.y - 30.0) * 0.5)
	)
	return drive


## Back (cream), How to Play (red-orange) and Casual (cream: every map, three
## laps, no wall-hit limit). On Reddit the game opens on Today's Circuit, so How
## to Play waits behind its button here.
func _daily_buttons(narrow: bool, with_help: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var back := Button.new()
	back.text = "Back"
	back.theme_type_variation = "ButtonGhost"
	back.icon = HudStyle.icon(HudStyle.ICON_BACK, Palette.TEXT, 20, 3.2)
	back.custom_minimum_size = Vector2(0 if narrow else 110, 54 if narrow else 50)
	back.add_theme_font_size_override("font_size", 16 if narrow else 18)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back.size_flags_stretch_ratio = 1.0
	back.pressed.connect(func(): Game.goto_menu())
	row.add_child(back)
	UiFeel.bind_key(back, [KEY_ESCAPE])
	if with_help:
		var help := Button.new()
		help.text = "?  HOW TO PLAY"
		help.theme_type_variation = "ButtonSecondary"
		help.custom_minimum_size = Vector2(0, 54 if narrow else 50)
		help.add_theme_font_size_override("font_size", 15 if narrow else 17)
		help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		help.size_flags_stretch_ratio = 1.6
		help.pressed.connect(func(): Game.goto_instructions())
		row.add_child(help)
		UiFeel.bind_key(help, [KEY_H])
		var casual := Button.new()
		casual.text = "CASUAL"
		casual.theme_type_variation = "ButtonGhost"
		casual.custom_minimum_size = Vector2(0, 54 if narrow else 50)
		casual.add_theme_font_size_override("font_size", 15 if narrow else 17)
		casual.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		casual.size_flags_stretch_ratio = 1.1
		casual.pressed.connect(func(): Game.goto_casual())
		row.add_child(casual)
		UiFeel.bind_key(casual, [KEY_C])
	return row


## "1:20" (minutes:seconds), short enough for a chip.
func _short_time(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


## One level as a raised card: name, weekday, then the best time and a medal
## chip, or what is still needed. The bar along the top takes the medal's
## colour (gold while unraced, grey while locked). Casual cards are all open,
## show the casual best, and have a red-orange bar.
func _make_card(idx: int, narrow: bool) -> Button:
	var lv := Game.get_level(idx)
	var open := Game.is_unlocked(idx)
	var best := Game.casual_best(idx) if Game.casual else Game.best_time(idx)
	var medal := Game.MEDAL_NONE if Game.casual else Game.best_medal(idx)
	var accent := Palette.STROKE_STRONG
	if Game.casual:
		accent = Palette.POP
	elif open:
		accent = _medal_color(medal) if best > 0.0 and medal != Game.MEDAL_NONE else Palette.GOLD

	var card := Button.new()
	card.custom_minimum_size = Vector2(190, 112) if narrow else Vector2(204, 150)
	card.focus_mode = Control.FOCUS_NONE
	card.disabled = not open
	for state in ["normal", "hover", "pressed", "disabled"]:
		card.add_theme_stylebox_override(state, HudStyle.card(state))
	card.pressed.connect(func(): Game.start_level(idx))
	if open and idx < 9:
		UiFeel.bind_key(card, [KEY_1 + idx])   # added after the bar below, so drawn over it

	# The colour bar, just inside the card's outline.
	var bar := Panel.new()
	var bar_box := HudStyle.pill(accent, 3)
	bar_box.border_color = Palette.INK
	bar_box.border_width_bottom = 2
	bar.add_theme_stylebox_override("panel", bar_box)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 12.0
	bar.offset_right = -12.0
	bar.offset_top = 9.0
	bar.offset_bottom = 17.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(bar)

	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 2 if narrow else 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)

	box.add_child(_line(String(lv["name"]).to_upper(), 20 if narrow else 22, Palette.TEXT if open else Palette.TEXT_DIM))
	box.add_child(_line("%s · TOP SPEED %d" % [Game.weekday_of(idx).left(3), roundi(float(lv["max_speed"]) * Game.speed_factor())],
		11 if narrow else 12, Palette.TEXT_MUTED if open else Palette.TEXT_DIM))
	if not open:
		box.add_child(_line("LOCKED", 13, Palette.TEXT_DIM))
		box.add_child(_line("finish %s first" % String(Game.get_level(idx - 1)["name"]), 11, Palette.TEXT_DIM))
	elif best <= 0.0:
		box.add_child(_line("NOT RACED YET", 13, Palette.POP_DEEP))
	else:
		box.add_child(_line(Game.format_time(best), 22 if narrow else 26, Palette.TEXT))
		if medal != Game.MEDAL_NONE:
			box.add_child(_chip(medal.to_upper(), _medal_color(medal)))
	return card


func _line(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## A small filled chip with an INK rim, e.g. the medal on a level card,
## centred in its own box.
func _chip(text: String, color: Color) -> Control:
	var l := _chip_label(text, color)
	var wrap := CenterContainer.new()
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(l)
	return wrap


## The chip itself: a label on a filled pill with an INK rim.
func _chip_label(text: String, color: Color, size: int = 11) -> Label:
	var l := _line(text, size, HudStyle.text_on(color))
	l.add_theme_stylebox_override("normal", HudStyle.chip(color))
	return l


func _medal_color(medal: String) -> Color:
	match medal:
		Game.MEDAL_GOLD: return Palette.MEDAL_GOLD
		Game.MEDAL_SILVER: return Palette.MEDAL_SILVER
		Game.MEDAL_BRONZE: return Palette.MEDAL_BRONZE
		_: return Palette.GOLD
