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
var _page: PanelContainer
var _logo: Control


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
	_logo = logo
	if T.lang == "en":
		# el logo está en español: debajo, el nombre en inglés
		var en_name := UI.label("A MILLION KEYS", 24, Color(1, 0.93, 0.8), UI.display())
		en_name.label_settings.outline_size = 8
		en_name.label_settings.outline_color = Color(0.25, 0.12, 0.05)
		en_name.position = Vector2(160, 230)
		logo.add_child(en_name)
	var tw := create_tween().set_loops()
	tw.tween_property(logo, "rotation", deg_to_rad(1.2), 2.4).set_trans(Tween.TRANS_SINE)
	tw.tween_property(logo, "rotation", deg_to_rad(-0.8), 2.4).set_trans(Tween.TRANS_SINE)

	# La primera hoja de la libreta de Mateo, pegada con cinta a la derecha: el menú es una lista de pendientes.
	_page = UI.LinedPaper.new(Vector2(30, 22))
	_page.margin_x = 54.0
	_page.line_top = 44.0
	_page.line_h = 34.0
	_page.tapes = [[0.32, -5.0], [0.78, 4.0]]
	_page.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_page.offset_left = -500
	_page.offset_right = -64
	_page.offset_top = 56
	_page.rotation = deg_to_rad(1.4)
	add_child(_page)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 6)
	_page.add_child(pv)
	var head := UI.label(T.t("PENDIENTES DE LA TRASTIENDA"), 17, UI.SELLO, UI.display())
	var hm := MarginContainer.new()
	hm.add_theme_constant_override("margin_left", 34)
	hm.add_child(head)
	pv.add_child(hm)
	var tag := UI.PriceTag.new()
	var tag_l := UI.label("%s / 1,000,000" % GameState._fmt(int(GameState.progress() * 1000000.0)), 30, UI.SELLO, UI.numbers())
	tag.add_child(tag_l)
	tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var tm := MarginContainer.new()
	tm.add_theme_constant_override("margin_left", 34)
	tm.add_theme_constant_override("margin_top", 6)
	tm.add_theme_constant_override("margin_bottom", 10)
	tm.add_child(tag)
	pv.add_child(tm)

	_buttons = VBoxContainer.new()
	_buttons.custom_minimum_size = Vector2(380, 0)
	_buttons.add_theme_constant_override("separation", 4)
	pv.add_child(_buttons)

	var has_save := GameState.has_save()
	if has_save:
		_tag(T.t("CONTINUAR"), _on_continue, 0.0)
		# resumen de la partida bajo «Continuar», en letra chica de lápiz
		var sub := UI.label(GameState.summary(), 15, UI.INK_SOFT, UI.body())
		var sm := MarginContainer.new()
		sm.add_theme_constant_override("margin_left", 44)
		sm.add_theme_constant_override("margin_bottom", 6)
		sm.add_child(sub)
		_buttons.add_child(sm)
	else:
		tm.visible = false
	_new_btn = _tag(T.t("NUEVA PARTIDA"), _on_new, 0.0)
	_tag(T.t("OPCIONES"), _on_options, 0.0)
	_tag(T.t("CRÉDITOS"), _on_credits, 0.0)
	_tag(T.t("SALIR"), _on_quit, 0.0)
	var sign_l := UI.label("—M.", 18, UI.AMBER, UI.body())
	sign_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sign_l.rotation = deg_to_rad(-3)
	pv.add_child(sign_l)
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
	var b := UI.check_button(text, 30)
	b.custom_minimum_size = Vector2(0, 44)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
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


## Las hojas de opciones y créditos se ponen a la izquierda, encima del logo; la lista queda a la mano.
func _on_options() -> void:
	_options.visible = not _options.visible
	_credits.visible = false
	_logo.visible = not _options.visible


func _on_credits() -> void:
	_credits.visible = not _credits.visible
	_options.visible = false
	_logo.visible = not _credits.visible


func _unhandled_input(e: InputEvent) -> void:
	if OptionsPanel.handle_fullscreen_key(e):
		_options.sync_from_disk()
		return
	if e.is_action_pressed("ui_cancel") and (_options.visible or _credits.visible):
		_options.visible = false
		_credits.visible = false
		_logo.visible = true
		get_viewport().set_input_as_handled()


func _paper_panel() -> PanelContainer:
	var p := UI.LinedPaper.new(Vector2(30, 20))
	p.margin_x = 0.0
	p.line_top = 52.0
	p.line_h = 24.0
	p.tapes = [[0.15, -6.0], [0.85, 5.0]]
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.position = Vector2(40, 36)
	p.rotation = deg_to_rad(-0.8)
	p.visible = false
	add_child(p)
	return p


# ---------------------------------------------------------------- créditos

func _build_credits() -> void:
	_credits = _paper_panel()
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
	_options.position = Vector2(40, 30)
	_options.rotation = deg_to_rad(-0.8)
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
			_on_credits()
		elif a == "--options":
			_on_options()
	if shot == "":
		return
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot)
	quit_clean(get_tree())
