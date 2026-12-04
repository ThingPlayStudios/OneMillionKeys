extends Control
## Menú principal: fondo de la trastienda (render del juego), logo y etiquetas de madera como botones.

const GameState = preload("res://scripts/game_state.gd")
const UI = preload("res://scripts/ui.gd")
const Sfx = preload("res://scripts/sfx.gd")
const OptionsPanel = preload("res://scripts/options_panel.gd")
const T = preload("res://scripts/i18n.gd")
const Ambience = preload("res://scripts/ambience.gd")

var sfx: Sfx
var _buttons: VBoxContainer
var _new_btn: Button
var _confirm_new := false
var _options: PanelContainer
var _credits: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = _make_theme()
	sfx = Sfx.new()
	add_child(sfx)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	UI.install_cursor()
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
	if T.lang == "en":
		# el logo está en español: debajo, el nombre en inglés
		var en_name := UI.label("A MILLION KEYS", 24, Color(1, 0.93, 0.8), UI.display())
		en_name.label_settings.outline_size = 8
		en_name.label_settings.outline_color = Color(0.25, 0.12, 0.05)
		en_name.position = Vector2(200, 252)
		add_child(en_name)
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
		# Continuar: título, resumen de la partida y una barrita con el avance hacia el millón.
		var cont := _tag("", _on_continue, -1.2)
		cont.custom_minimum_size.y = 92
		var ink := Color(0.14, 0.08, 0.12)
		var cream := Color(1, 0.95, 0.82)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2)
		col.position = Vector2(22, 10)
		col.size = Vector2(336, 72)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cont.add_child(col)
		var head := UI.label(T.t("CONTINUAR"), 28, ink, UI.display())
		col.add_child(head)
		var sub := UI.label(GameState.summary(), 15, ink, UI.body())
		col.add_child(sub)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(336, 8)
		bar.max_value = 1.0
		bar.step = 0.0
		bar.value = maxf(GameState.progress(), 0.012)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("background", UI.box(Color(0, 0, 0, 0.25), Color(0, 0, 0, 0), 0, 4, Vector2.ZERO))
		bar.add_theme_stylebox_override("fill", UI.box(Color(0.62, 0.16, 0.12), Color(0, 0, 0, 0), 0, 4, Vector2.ZERO))
		col.add_child(bar)
		var paint := func(on: bool):
			head.label_settings.font_color = ink if on else cream
			sub.label_settings.font_color = ink if on else Color(1, 0.88, 0.66)
			(bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Color(0.62, 0.16, 0.12) if on else UI.GOLD
		cont.focus_entered.connect(paint.bind(true))
		cont.focus_exited.connect(paint.bind(false))
		paint.call(false)
	_new_btn = _tag(T.t("NUEVA PARTIDA"), _on_new, 1.0)
	_tag(T.t("OPCIONES"), _on_options, -0.8)
	_tag(T.t("CRÉDITOS"), _on_credits, 0.6)
	_tag(T.t("SALIR"), _on_quit, -1.0)
	(_buttons.get_child(0) as Button).grab_focus()

	var ver := Label.new()
	var is_demo := OS.has_feature("demo") or OS.get_cmdline_user_args().has("--demo")
	ver.text = ("Demo · " if is_demo else "") + "v0.4"
	ver.add_theme_color_override("font_color", Color(1, 0.95, 0.85, 0.7))
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	ver.offset_left = 24
	ver.offset_top = -40
	add_child(ver)

	_build_options()
	_build_credits()
	_menu_ambience()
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
		_new_btn.text = T.t("¿SEGURO? SE BORRA TU PARTIDA")
		sfx.play("error", 1.2, -6.0)
		return
	sfx.play("buy")
	GameState.delete_save()
	GameState.start_new = true
	get_tree().change_scene_to_file("res://main.tscn")


func _on_options() -> void:
	_options.visible = not _options.visible
	_credits.visible = false


func _on_credits() -> void:
	_credits.visible = not _credits.visible
	_options.visible = false


func _unhandled_input(e: InputEvent) -> void:
	if OptionsPanel.handle_fullscreen_key(e):
		_options.sync_from_disk()
		return
	if e.is_action_pressed("ui_cancel") and (_options.visible or _credits.visible):
		_options.visible = false
		_credits.visible = false
		get_viewport().set_input_as_handled()


func _paper_panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.shadowed(UI.box(Color(1.0, 0.96, 0.79), Color(0.14, 0.09, 0.2), 4, 10, Vector2(26, 18)), 12, Vector2(0, 8)))
	p.position = Vector2(520, 330)
	p.rotation = deg_to_rad(-0.6)
	p.visible = false
	add_child(p)
	return p


# ---------------------------------------------------------------- créditos

func _build_credits() -> void:
	_credits = _paper_panel()
	_credits.position = Vector2(730, 36)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.custom_minimum_size.x = 470
	_credits.add_child(v)
	var ink := Color(0.14, 0.09, 0.2)
	var title := Label.new()
	title.text = T.t("CRÉDITOS")
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_font_override("font", UI.display())
	title.add_theme_color_override("font_color", ink)
	v.add_child(title)
	var rows := [
		["Un millón de llaves", "Diseño, código, sonido y textos generados a mano en la trastienda."],
		["Motor", "Godot Engine 4 — licencia MIT (godotengine.org)."],
		["Muebles", "KayKit Furniture Bits — Kay Lousberg (CC0)."],
		["Muebles y estantes", "Furniture Kit — Kenney (CC0)."],
		["Máquinas", "Factory Kit — Kenney (CC0)."],
		["Música y ambiente", "La radio de Mateo y la lluvia se sintetizan dentro del juego."],
		["Íconos", "Logros, libreta y cursor dibujados con código, a mano alzada de vectores."],
		["Candado, el gato", "Interpretado por sí mismo. No aceptó otro pago que caricias."],
	]
	for r in rows:
		var h := Label.new()
		h.text = T.t(String(r[0])).to_upper()
		h.add_theme_font_override("font", UI.display())
		h.add_theme_font_size_override("font_size", 15)
		h.add_theme_color_override("font_color", Color(0.62, 0.16, 0.12))
		v.add_child(h)
		var b := Label.new()
		b.text = T.t(r[1])
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", 16)
		b.add_theme_color_override("font_color", ink)
		v.add_child(b)
	var bye := Label.new()
	bye.text = T.t("Gracias por ordenar las llaves de Mateo.")
	bye.add_theme_font_size_override("font_size", 17)
	bye.add_theme_color_override("font_color", Color(0.45, 0.3, 0.15))
	bye.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(bye)


## La lluvia en el techo y, lejos, la radio de Mateo: el menú ya suena a trastienda.
func _menu_ambience() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var bus := AudioServer.get_bus_name(OptionsPanel.ambience_bus())
	var rain := AudioStreamPlayer.new()
	rain.stream = Ambience.rain()
	rain.bus = bus
	rain.volume_db = -40.0
	add_child(rain)
	rain.play()
	var radio := AudioStreamPlayer.new()
	radio.stream = Ambience.radio()
	radio.bus = bus
	radio.volume_db = -40.0
	add_child(radio)
	radio.play()
	var tw := create_tween().set_parallel()
	tw.tween_property(rain, "volume_db", -15.0, 2.5)
	tw.tween_property(radio, "volume_db", -21.0, 3.5)

func _on_quit() -> void:
	quit_clean(get_tree())


## Cerrar callando antes el audio: si un reproductor sigue sonando al salir, Godot deja
## sin liberar el sonido y avisa «resources still in use at exit».
static func silence(tree: SceneTree) -> void:
	for t in ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]:
		for p in tree.root.find_children("*", t, true, false):
			p.stream = null


static func quit_clean(tree: SceneTree) -> void:
	silence(tree)
	# el hilo de audio suelta los sonidos a su ritmo: un frame a veces no alcanza
	await tree.create_timer(0.5, true, false, true).timeout
	tree.quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		silence(get_tree())


# ---------------------------------------------------------------- opciones

func _build_options() -> void:
	_options = OptionsPanel.new()
	_options.lang_changed.connect(func(): get_tree().reload_current_scene())
	_options.position = Vector2(700, 96)
	_options.rotation = deg_to_rad(-0.6)
	_options.visible = false
	add_child(_options)


func _load_options() -> void:
	OptionsPanel.apply(OptionsPanel.load_opts())


static func ambience_bus() -> int:
	return OptionsPanel.ambience_bus()


static func apply_options(o: Dictionary) -> void:
	OptionsPanel.apply(o)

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
	# el interruptor de pantalla completa no es una etiqueta de madera
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color(0.14, 0.09, 0.2, 0.0)
	flat.set_corner_radius_all(8)
	flat.content_margin_left = 4
	flat.content_margin_right = 4
	var flat_h := flat.duplicate()
	flat_h.bg_color = Color(0.98, 0.74, 0.25, 0.35)
	for st in ["normal", "pressed"]:
		t.set_stylebox(st, "CheckButton", flat)
	for st in ["hover", "focus", "hover_pressed"]:
		t.set_stylebox(st, "CheckButton", flat_h)
	t.set_font("font", "CheckButton", UI.body())
	t.set_font_size("font_size", "CheckButton", 20)
	return t


func _handle_cmdline() -> void:
	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
		elif a == "--credits":
			_credits.visible = true
		elif a == "--options":
			_options.visible = true
	if shot == "":
		return
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot)
	quit_clean(get_tree())
