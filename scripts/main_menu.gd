extends Control
## Title screen: Play -> Level Select (ranked: one lap, five wall hits; on
## Reddit, Today's Circuit), Casual -> every map for three laps with no wall-hit
## limit, Leaderboard, How to Play, Settings (volume, swap front and rear
## steering, vibration), Quit. UI is built in code by `_build()`, which runs again when
## `Layout` flips, so the same screen fits a desktop window and a portrait phone.
## Keys (UiFeel.bind_key, caps on the buttons): Enter Play, C Casual,
## L Leaderboard, H How to Play, S Settings, Q Quit; in Settings F flips the
## swap, V the vibration, Esc closes it.
## Styling comes from the design-system theme
## (res://ui/fourwd_theme.tres) + Palette tokens: gold primary CTA,
## red-orange secondary, cream ghost, red danger, on a cream card over the
## striped cobalt backdrop.

var _settings_overlay: Control


func _ready() -> void:
	# Inside a Reddit post the game opens straight on Today's Circuit (one tap
	# from the race), or on the Leaderboard when the post's button asked for it.
	# Only on the way in: Back from either screen lands here as usual.
	if Reddit.is_available() and not Reddit.start_handled:
		Reddit.start_handled = true
		if Reddit.start_screen == "leaderboard":
			Game.goto_leaderboard.call_deferred(false)
		else:
			Game.goto_level_select.call_deferred(false)
		return
	# (How to Play comes up in front of the first race: Game.start_level.)
	Layout.changed.connect(_rebuild)
	_build()


func _rebuild() -> void:
	Layout.clear(self)
	_build()


func _build() -> void:
	var narrow := Layout.portrait

	HudStyle.add_backdrop(self)

	var title_top := 70.0 if narrow else 60.0
	var title := Label.new()
	title.text = "FOURWD"
	title.add_theme_font_size_override("font_size", 38 if narrow else 56)
	HudStyle.style_title(title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = title_top
	title.offset_bottom = title_top + (56.0 if narrow else 80.0)
	add_child(title)

	var subtitle := Label.new()
	subtitle.text = "steer the front and rear wheels independently"
	subtitle.theme_type_variation = "LabelBody"  # Barlow body face
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_color_override("font_color", Palette.TEXT_LIGHT_MUTED)
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	subtitle.offset_left = 24.0
	subtitle.offset_right = -24.0
	subtitle.offset_top = title.offset_bottom - 2.0
	subtitle.offset_bottom = subtitle.offset_top + 56.0
	add_child(subtitle)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = subtitle.offset_bottom   # the card centres in the space under the subtitle
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	# The buttons sit together on a cream card.
	var card := PanelContainer.new()
	var card_box := HudStyle.panel(20)
	card_box.set_content_margin_all(20)
	card_box.shadow_size = 18
	card_box.shadow_offset = Vector2(0, 10)
	card.add_theme_stylebox_override("panel", card_box)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)
	_add_button(vb, "Play", _on_play, "", KEY_ENTER)                       # gold primary
	_add_button(vb, "Casual", _on_casual, "ButtonSecondary", KEY_C)
	_add_button(vb, "Leaderboard", _on_leaderboard, "ButtonSecondary", KEY_L)
	_add_button(vb, "How to Play", _on_howto, "ButtonGhost", KEY_H)
	_add_button(vb, "Settings", _on_settings, "ButtonGhost", KEY_S)
	# A browser tab (and a Reddit post) cannot be quit from inside the game.
	if not OS.has_feature("web"):
		_add_button(vb, "Quit", _on_quit, "ButtonDanger", KEY_Q)

	_build_settings_overlay()


func _add_button(parent: Node, text: String, cb: Callable, variation := "", key := KEY_NONE) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(300, 56) if Layout.portrait else Vector2(280, 52)
	b.add_theme_font_size_override("font_size", 24)
	if variation != "":
		b.theme_type_variation = variation
	b.pressed.connect(cb)
	parent.add_child(b)
	if key != KEY_NONE:
		UiFeel.bind_key(b, [key])
	return b


## A centered modal dialog (scrim + PanelModal card), hidden until "Settings".
func _build_settings_overlay() -> void:
	_settings_overlay = Control.new()
	_settings_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_overlay.visible = false
	_settings_overlay.add_to_group(UiFeel.MODAL_GROUP)   # open: only Back takes a key
	add_child(_settings_overlay)

	var scrim := ColorRect.new()
	scrim.color = Palette.HUD_SCRIM
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Swallow clicks behind the dialog; tapping the scrim closes it.
	scrim.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			_settings_overlay.visible = false)
	_settings_overlay.add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.theme_type_variation = "PanelModal"
	panel.custom_minimum_size = Vector2(Layout.PORTRAIT_CONTENT_WIDTH if Layout.portrait else 420.0, 0)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)

	var heading := Label.new()
	heading.text = "SETTINGS"
	heading.add_theme_font_size_override("font_size", 30)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HudStyle.style_sticker(heading, Palette.GOLD)
	vb.add_child(heading)

	var label := Label.new()
	label.text = "Master volume"
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	vb.add_child(label)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = Game.get_volume()
	slider.custom_minimum_size = Vector2(0, 36)
	slider.value_changed.connect(func(v): Game.set_volume(v))
	vb.add_child(slider)

	# On / off settings (2026-12-01, the user): which keys and pad steer which
	# axle, and the phone buzz on a crash or a boost.
	var swap := _switch_row("Swap front and rear steering", Game.is_axles_swapped, Game.set_axles_swapped)
	vb.add_child(swap)
	UiFeel.bind_key(swap, [KEY_F])
	var vibration := _switch_row("Vibrate on a crash or boost", Game.is_vibration_on, Game.set_vibration)
	vb.add_child(vibration)
	UiFeel.bind_key(vibration, [KEY_V])

	var back := Button.new()
	back.text = "Back"
	back.theme_type_variation = "ButtonGhost"
	back.custom_minimum_size = Vector2(0, 48)
	back.pressed.connect(func(): _settings_overlay.visible = false)
	vb.add_child(back)
	UiFeel.bind_key(back, [KEY_ESCAPE])


## A setting that is on or off, drawn like the results card's flair switch
## (hud.gd): a sunk row, its words on the left and a switch on the right, gold
## with the knob right when on. A tap (or its key) flips it.
func _switch_row(text: String, read: Callable, write: Callable) -> Button:
	var row := Button.new()
	row.text = text
	row.custom_minimum_size = Vector2(0, 48)
	row.add_theme_font_size_override("font_size", 16)
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb := HudStyle.inset(14)
		sb.content_margin_left = 16.0
		sb.content_margin_right = 76.0   # room for the switch
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
		if state == "hover":
			sb.bg_color = Palette.SURFACE_INSET.lightened(0.04)
		elif state.contains("pressed"):
			sb.bg_color = Palette.STROKE
		row.add_theme_stylebox_override(state, sb)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		row.add_theme_color_override(c, Palette.TEXT)
	row.focus_mode = Control.FOCUS_NONE
	row.pressed.connect(func() -> void:
		write.call(not bool(read.call()))
		row.queue_redraw())
	row.draw.connect(func() -> void:
		var on := bool(read.call())
		var s := row.size
		var track := Rect2(s.x - 66.0, s.y * 0.5 - 14.0, 50.0, 28.0)
		var sb := HudStyle.pill(Palette.GOLD if on else Palette.STROKE)
		sb.border_color = Palette.INK
		sb.set_border_width_all(HudStyle.OUTLINE)
		row.draw_style_box(sb, track)
		var at := Vector2(track.end.x - 14.0 if on else track.position.x + 14.0, track.get_center().y)
		row.draw_circle(at + Vector2(0, 1.5), 9.0, Palette.INK, true, -1.0, true)
		row.draw_circle(at, 7.5, Palette.SURFACE, true, -1.0, true))
	return row


func _on_play() -> void:
	Game.goto_level_select()


func _on_casual() -> void:
	Game.goto_casual()


func _on_leaderboard() -> void:
	Game.goto_leaderboard()


func _on_howto() -> void:
	Game.goto_instructions()


func _on_settings() -> void:
	_settings_overlay.visible = not _settings_overlay.visible


func _on_quit() -> void:
	get_tree().quit()
