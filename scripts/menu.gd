extends Control
## Menú principal: fondo de la trastienda (render del juego), logo y etiquetas de madera como botones.

const GameState = preload("res://scripts/game_state.gd")
const UI = preload("res://scripts/ui.gd")
const Sfx = preload("res://scripts/sfx.gd")
const OPTIONS_PATH := "user://opciones.json"

var sfx: Sfx
var _buttons: VBoxContainer
var _new_btn: Button
var _confirm_new := false
var _options: PanelContainer
var _vol: HSlider
var _amb: HSlider
var _sens: HSlider
var _full: CheckButton


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = _make_theme()
	sfx = Sfx.new()
	add_child(sfx)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_load_options()

	var bg := TextureRect.new()
	bg.texture = load("res://assets/menu-bg.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var logo := TextureRect.new()
	logo.texture = load("res://assets/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	logo.position = Vector2(40, 22)
	logo.size = Vector2(600, 246)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.pivot_offset = logo.size / 2
	add_child(logo)
	var tw := create_tween().set_loops()
	tw.tween_property(logo, "rotation", deg_to_rad(1.2), 2.4).set_trans(Tween.TRANS_SINE)
	tw.tween_property(logo, "rotation", deg_to_rad(-0.8), 2.4).set_trans(Tween.TRANS_SINE)

	# Barra de la que cuelgan las etiquetas
	var rod := ColorRect.new()
	rod.color = Color(0.36, 0.2, 0.12)
	rod.position = Vector2(70, 300)
	rod.size = Vector2(420, 10)
	add_child(rod)

	_buttons = VBoxContainer.new()
	_buttons.position = Vector2(92, 320)
	_buttons.custom_minimum_size = Vector2(380, 0)
	_buttons.add_theme_constant_override("separation", 12)
	add_child(_buttons)

	var has_save := GameState.has_save()
	if has_save:
		var cont := _tag("CONTINUAR\n", _on_continue, -1.2)
		var sub := Label.new()
		sub.text = GameState.summary()
		sub.add_theme_font_size_override("font_size", 15)
		sub.add_theme_color_override("font_color", Color(1, 0.93, 0.75))
		sub.add_theme_color_override("font_outline_color", Color(0.12, 0.07, 0.16))
		sub.add_theme_constant_override("outline_size", 5)
		sub.position = Vector2(24, 50)
		cont.add_child(sub)
		cont.custom_minimum_size.y = 84
		cont.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_new_btn = _tag("NUEVA PARTIDA", _on_new, 1.0)
	_tag("OPCIONES", _on_options, -0.8)
	_tag("SALIR", _on_quit, 1.2)
	(_buttons.get_child(0) as Button).grab_focus()

	var ver := Label.new()
	ver.text = "Demo · v0.1"
	ver.add_theme_color_override("font_color", Color(1, 0.95, 0.85, 0.7))
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	ver.offset_left = 24
	ver.offset_top = -40
	add_child(ver)

	_build_options()
	_handle_cmdline()


func _tag(text: String, cb: Callable, rot_deg: float) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(380, 56)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.rotation = deg_to_rad(rot_deg)
	b.pressed.connect(cb)
	b.mouse_entered.connect(func(): b.grab_focus())
	b.focus_entered.connect(func(): sfx.play("clink", randf_range(0.95, 1.1), -10.0))
	_buttons.add_child(b)
	return b


func _on_continue() -> void:
	sfx.play("buy")
	GameState.start_new = false
	get_tree().change_scene_to_file("res://main.tscn")


func _on_new() -> void:
	if GameState.has_save() and not _confirm_new:
		_confirm_new = true
		_new_btn.text = "¿SEGURO? SE BORRA TU PARTIDA"
		sfx.play("error", 1.2, -6.0)
		return
	sfx.play("buy")
	GameState.delete_save()
	GameState.start_new = true
	get_tree().change_scene_to_file("res://main.tscn")


func _on_options() -> void:
	_options.visible = not _options.visible


func _on_quit() -> void:
	get_tree().quit()


# ---------------------------------------------------------------- opciones

func _build_options() -> void:
	_options = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.96, 0.79)
	sb.border_color = Color(0.14, 0.09, 0.2)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	_options.add_theme_stylebox_override("panel", sb)
	_options.position = Vector2(520, 360)
	_options.visible = false
	add_child(_options)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_options.add_child(v)
	var title := Label.new()
	title.text = "OPCIONES"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_font_override("font", UI.display())
	title.add_theme_color_override("font_color", Color(0.14, 0.09, 0.2))
	v.add_child(title)
	_vol = _slider(v, "Volumen general", 0.0, 1.0, _opt_get("volume", 0.8))
	_amb = _slider(v, "Lluvia y radio", 0.0, 1.0, _opt_get("ambience", 0.8))
	_sens = _slider(v, "Sensibilidad del mouse", 0.0008, 0.006, _opt_get("sens", 0.0025))
	_full = CheckButton.new()
	_full.text = "Pantalla completa"
	_full.add_theme_color_override("font_color", Color(0.14, 0.09, 0.2))
	_full.add_theme_color_override("font_hover_color", Color(0.14, 0.09, 0.2))
	_full.button_pressed = bool(_opt_get("fullscreen", false))
	v.add_child(_full)
	_vol.value_changed.connect(func(_x): _save_options())
	_amb.value_changed.connect(func(_x): _save_options())
	_sens.value_changed.connect(func(_x): _save_options())
	_full.toggled.connect(func(_x): _save_options())


func _slider(parent: Node, label: String, lo: float, hi: float, val: float) -> HSlider:
	var l := Label.new()
	l.text = label
	l.add_theme_color_override("font_color", Color(0.14, 0.09, 0.2))
	parent.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = (hi - lo) / 100.0
	s.value = val
	s.custom_minimum_size.x = 300
	parent.add_child(s)
	return s


var _opts: Dictionary = {}


func _opt_get(k: String, def):
	return _opts.get(k, def)


func _load_options() -> void:
	if FileAccess.file_exists(OPTIONS_PATH):
		var d = JSON.parse_string(FileAccess.open(OPTIONS_PATH, FileAccess.READ).get_as_text())
		if typeof(d) == TYPE_DICTIONARY:
			_opts = d
	apply_options(_opts)


func _save_options() -> void:
	_opts = {"volume": _vol.value, "ambience": _amb.value, "sens": _sens.value, "fullscreen": _full.button_pressed}
	var f := FileAccess.open(OPTIONS_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(_opts))
	apply_options(_opts)


## Bus de audio para la lluvia y la radio (se crea si no existe).
static func ambience_bus() -> int:
	var i := AudioServer.get_bus_index("Ambiente")
	if i == -1:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "Ambiente")
		AudioServer.set_bus_send(i, "Master")
	return i


static func apply_options(o: Dictionary) -> void:
	var vol := float(o.get("volume", 0.8))
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(vol, 0.0001)))
	AudioServer.set_bus_volume_db(ambience_bus(), linear_to_db(maxf(float(o.get("ambience", 0.8)), 0.0001)))
	GameState.mouse_sens = float(o.get("sens", 0.0025))
	if DisplayServer.get_name() != "headless":
		var fs := bool(o.get("fullscreen", false))
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fs else DisplayServer.WINDOW_MODE_WINDOWED)


# ---------------------------------------------------------------- tema

func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = UI.body()
	t.default_font_size = 20
	t.set_font("font", "Button", UI.display())
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.62, 0.38, 0.2)
	normal.border_color = Color(0.14, 0.08, 0.12)
	normal.set_border_width_all(5)
	normal.set_corner_radius_all(14)
	normal.shadow_color = Color(0, 0, 0, 0.45)
	normal.shadow_size = 6
	normal.shadow_offset = Vector2(0, 5)
	normal.content_margin_left = 22
	normal.content_margin_right = 22
	var hover := normal.duplicate()
	hover.bg_color = Color(0.98, 0.74, 0.25)
	var pressed := hover.duplicate()
	pressed.bg_color = Color(1.0, 0.82, 0.38)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("focus", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_font_size("font_size", "Button", 28)
	t.set_color("font_color", "Button", Color(1, 0.95, 0.82))
	t.set_color("font_hover_color", "Button", Color(0.14, 0.08, 0.12))
	t.set_color("font_focus_color", "Button", Color(0.14, 0.08, 0.12))
	t.set_color("font_pressed_color", "Button", Color(0.14, 0.08, 0.12))
	t.set_color("font_outline_color", "Button", Color(0.14, 0.08, 0.12))
	t.set_constant("outline_size", "Button", 0)
	return t


func _handle_cmdline() -> void:
	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
	if shot == "":
		return
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot)
	get_tree().quit()
