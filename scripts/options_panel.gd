extends PanelContainer
## Hoja de opciones en papel. La usan el menú principal y la pausa del juego.
## Las opciones se guardan en user://opciones.json y se aplican al momento.

const GameState = preload("res://scripts/game_state.gd")
const UI = preload("res://scripts/ui.gd")
const T = preload("res://scripts/i18n.gd")
const PATH := "user://opciones.json"
const INK := Color(0.14, 0.09, 0.2)
const DEFAULTS := {
	"volume": 0.8, "effects": 1.0, "ambience": 0.8, "sens": 0.0025, "fov": 75.0,
	"fullscreen": false, "vsync": true, "lang": "es", "quality": 2, "motion": true, "invert_y": false, "timer": false, "fps": false,
}

## Avisa al menú cuando cambia el idioma (para volver a armar los textos).
signal lang_changed

var _opts: Dictionary = {}
var _ctl: Dictionary = {}
## Texto chico al pie (por ejemplo, cómo volver a la pausa).
var footer := ""
## El idioma solo se cambia desde el menú principal.
var allow_lang := true


func _ready() -> void:
	add_theme_stylebox_override("panel", UI.shadowed(UI.box(Color(1.0, 0.96, 0.79), INK, 4, 10, Vector2(26, 18)), 12, Vector2(0, 8)))
	_opts = load_opts()
	visibility_changed.connect(_on_visible)
	_build()


## Arma (o vuelve a armar, al restablecer) todos los controles de la hoja.
func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_ctl.clear()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var title := UI.label(T.t("OPCIONES"), 26, INK, UI.display())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var reset := _small_btn(T.t("Restablecer"), Color(0.9, 0.85, 0.72))
	reset.tooltip_text = T.t("Vuelve a los valores de fábrica (menos el idioma)")
	reset.pressed.connect(_reset)
	top.add_child(reset)
	_slider(v, "volume", "Volumen general", 0.0, 1.0, func(x): return T.pct(str(roundi(x * 100.0))))
	_slider(v, "effects", "Efectos", 0.0, 1.0, func(x): return T.pct(str(roundi(x * 100.0))))
	_slider(v, "ambience", "Lluvia y radio", 0.0, 1.0, func(x): return T.pct(str(roundi(x * 100.0))))
	_slider(v, "sens", "Sensibilidad de la cámara", 0.0008, 0.006, func(x): return "%.1f" % (x * 1000.0))
	_slider(v, "fov", "Campo de visión", 60.0, 100.0, func(x): return "%d°" % roundi(x))
	_check(v, "fullscreen", "Pantalla completa")
	_check(v, "vsync", "Sincronización vertical (VSync)")
	_check(v, "motion", "Balanceo y sacudidas de cámara")
	_check(v, "invert_y", "Invertir eje vertical")
	_check(v, "timer", "Cronómetro en pantalla")
	_check(v, "fps", "Mostrar FPS")
	_choice(v, "quality", "Calidad gráfica", [["Baja", 0], ["Media", 1], ["Alta", 2]])
	if allow_lang:
		var lr := HBoxContainer.new()
		lr.add_theme_constant_override("separation", 8)
		v.add_child(lr)
		var ll := UI.label(T.t("Idioma"), 18, INK, UI.body())
		ll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lr.add_child(ll)
		for code in T.LANGS:
			var b := Button.new()
			b.text = T.LANG_NAMES[code]
			b.focus_mode = _fm()
			b.add_theme_font_override("font", UI.display())
			b.add_theme_font_size_override("font_size", 16)
			var on: bool = _opts["lang"] == code
			var sb := UI.box(UI.GOLD if on else Color(0.9, 0.85, 0.72), INK, 2, 8, Vector2(12, 4))
			var hv := sb.duplicate()
			hv.bg_color = UI.GOLD.lightened(0.2)
			for st in ["normal", "focus"]:
				b.add_theme_stylebox_override(st, sb)
			for st in ["hover", "pressed", "hover_pressed"]:
				b.add_theme_stylebox_override(st, hv)
			for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
				b.add_theme_color_override(k, INK)
			b.pressed.connect(func():
				if _opts["lang"] != code:
					_opts["lang"] = code
					_store()
					lang_changed.emit())
			lr.add_child(b)
	if footer != "":
		var ft := UI.label(T.t(footer), 15, Color(0.45, 0.3, 0.15), UI.display())
		ft.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(ft)


func _small_btn(text: String, bg: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = _fm()
	b.add_theme_font_override("font", UI.display())
	b.add_theme_font_size_override("font_size", 14)
	var sb := UI.box(bg, INK, 2, 8, Vector2(10, 3))
	var hv := sb.duplicate()
	hv.bg_color = UI.GOLD.lightened(0.2)
	for st in ["normal", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	for st in ["hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, hv)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, INK)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


## Todo a los valores de fábrica, menos el idioma (y la pantalla completa, que depende del equipo).
func _reset() -> void:
	var keep_lang = _opts.get("lang", load_opts()["lang"])
	var keep_fs = _opts.get("fullscreen", false)
	_opts = DEFAULTS.duplicate()
	_opts["lang"] = keep_lang
	_opts["fullscreen"] = keep_fs
	_store()
	_build()
	_on_visible()


## Con control conectado los controles toman el foco (para moverse con la cruceta).
func _fm() -> Control.FocusMode:
	return Control.FOCUS_NONE if Input.get_connected_joypads().is_empty() else Control.FOCUS_ALL


func _on_visible() -> void:
	if visible and not Input.get_connected_joypads().is_empty() and _ctl.has("volume"):
		(_ctl["volume"] as Control).grab_focus.call_deferred()


func _slider(parent: Node, key: String, label: String, lo: float, hi: float, fmt: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := UI.label(T.t(label), 18, INK, UI.body())
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var val := UI.label("", 16, Color(0.62, 0.16, 0.12), UI.display())
	row.add_child(val)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = (hi - lo) / 100.0
	s.value = float(_opts[key])
	s.custom_minimum_size.x = 340
	s.focus_mode = _fm()
	s.add_theme_stylebox_override("slider", UI.box(UI.WOOD_DARK, UI.INK, 2, 6, Vector2(0, 4)))
	s.add_theme_stylebox_override("grabber_area", UI.box(UI.GOLD, UI.INK, 2, 6, Vector2(0, 4)))
	s.add_theme_stylebox_override("grabber_area_highlight", UI.box(UI.GOLD, UI.INK, 2, 6, Vector2(0, 4)))
	parent.add_child(s)
	val.text = fmt.call(s.value)
	s.value_changed.connect(func(x):
		val.text = fmt.call(x)
		_opts[key] = x
		_store())
	_ctl[key] = s


## Fila con botones para elegir una opción (como la calidad).
func _choice(parent: Node, key: String, label: String, items: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var l := UI.label(T.t(label), 18, INK, UI.body())
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var btns := []
	for it in items:
		var b := Button.new()
		b.text = T.t(str(it[0]))
		b.focus_mode = _fm()
		b.add_theme_font_override("font", UI.display())
		b.add_theme_font_size_override("font_size", 15)
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(k, INK)
		row.add_child(b)
		btns.append(b)
	var paint := func():
		for i in btns.size():
			var on: bool = int(_opts[key]) == int(items[i][1])
			var sb := UI.box(UI.GOLD if on else Color(0.9, 0.85, 0.72), INK, 2, 8, Vector2(10, 3))
			var hv := sb.duplicate()
			hv.bg_color = UI.GOLD.lightened(0.2)
			for st in ["normal", "focus"]:
				btns[i].add_theme_stylebox_override(st, sb)
			for st in ["hover", "pressed", "hover_pressed"]:
				btns[i].add_theme_stylebox_override(st, hv)
	paint.call()
	for i in btns.size():
		var val: int = int(items[i][1])
		btns[i].pressed.connect(func():
			_opts[key] = val
			_store()
			paint.call())


func _check(parent: Node, key: String, label: String) -> void:
	var c := CheckButton.new()
	c.text = T.t(label)
	c.focus_mode = _fm()
	c.add_theme_font_override("font", UI.body())
	c.add_theme_font_size_override("font_size", 18)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		c.add_theme_color_override(k, INK)
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color(0, 0, 0, 0)
	flat.content_margin_left = 2
	var hov := flat.duplicate()
	hov.bg_color = Color(0.98, 0.74, 0.25, 0.3)
	for st in ["normal", "pressed", "focus"]:
		c.add_theme_stylebox_override(st, flat)
	for st in ["hover", "hover_pressed"]:
		c.add_theme_stylebox_override(st, hov)
	# interruptor propio: el de Godot casi no se distingue prendido de apagado sobre el papel
	c.add_theme_icon_override("checked", _switch_icon(true))
	c.add_theme_icon_override("unchecked", _switch_icon(false))
	c.button_pressed = bool(_opts[key])
	c.toggled.connect(func(on):
		_opts[key] = on
		_store())
	parent.add_child(c)
	_ctl[key] = c


static var _switch_cache := {}


## Interruptor dibujado a mano: dorado con la bolita a la derecha si está prendido,
## gris con la bolita crema a la izquierda si está apagado.
static func _switch_icon(on: bool) -> ImageTexture:
	if _switch_cache.has(on):
		return _switch_cache[on]
	var w := 38
	var h := 20   # no más alto que el texto: si no, el panel no cabe en el menú
	var r := h / 2.0
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var track := Color(0.98, 0.74, 0.25) if on else Color(0.7, 0.64, 0.56)
	var knob := INK if on else Color(1.0, 0.98, 0.92)
	var kx := (w - r) if on else r
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.distance_to(Vector2(clampf(p.x, r, w - r), r)) - (r - 0.5)
			var a := clampf(0.5 - d, 0.0, 1.0)
			if a <= 0.0:
				continue
			var col: Color = INK if d > -1.8 else track   # borde de casi 2 px
			var dk := p.distance_to(Vector2(kx, r)) - (r - 3.5)
			col = col.lerp(knob, clampf(0.5 - dk, 0.0, 1.0))
			col.a = a
			img.set_pixel(x, y, col)
	var tex := ImageTexture.create_from_image(img)
	_switch_cache[on] = tex
	return tex


func _store() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_opts))
	apply(_opts)


static func load_opts() -> Dictionary:
	var o := DEFAULTS.duplicate()
	# el juego exportado arranca en pantalla completa la primera vez (el editor y las pruebas, en ventana)
	o["fullscreen"] = not OS.is_debug_build()
	# la primera vez, el idioma del sistema: español si la computadora está en español, si no inglés
	o["lang"] = "es" if OS.get_locale_language() == "es" else "en"
	if FileAccess.file_exists(PATH):
		var d = JSON.parse_string(FileAccess.open(PATH, FileAccess.READ).get_as_text())
		if typeof(d) == TYPE_DICTIONARY:
			for k in d:
				o[k] = d[k]
	return o


## Bus de audio para la lluvia y la radio (se crea si no existe).
static func ambience_bus() -> int:
	return _bus("Ambiente")


## Bus de audio para los efectos (clics, monedas, campanita...).
static func effects_bus() -> int:
	return _bus("Efectos")


static func _bus(bus_name: String) -> int:
	var i := AudioServer.get_bus_index(bus_name)
	if i == -1:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, "Master")
	return i


static func apply(o: Dictionary) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(o.get("volume", 0.8)), 0.0001)))
	AudioServer.set_bus_volume_db(ambience_bus(), linear_to_db(maxf(float(o.get("ambience", 0.8)), 0.0001)))
	AudioServer.set_bus_volume_db(effects_bus(), linear_to_db(maxf(float(o.get("effects", 1.0)), 0.0001)))
	GameState.mouse_sens = float(o.get("sens", 0.0025))
	GameState.fov = float(o.get("fov", 75.0))
	GameState.quality = int(o.get("quality", 2))
	# que se note al momento: el cuarto (world.gd) vuelve a ajustar efectos, sombras y resolución
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.call_group("calidad", "apply_quality")
	GameState.motion = bool(o.get("motion", true))
	GameState.invert_y = bool(o.get("invert_y", false))
	GameState.show_timer = bool(o.get("timer", false))
	GameState.show_fps = bool(o.get("fps", false))
	T.lang = str(o.get("lang", "es"))
	T.from_cmdline()
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_title("A Million Keys" if T.lang == "en" else "Un millón de llaves")
	var fs := bool(o.get("fullscreen", false))
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fs else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want:
		DisplayServer.window_set_mode(want)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(o.get("vsync", true)) else DisplayServer.VSYNC_DISABLED)


## Alt+Enter o F11: pantalla completa (y queda guardado en las opciones).
static func handle_fullscreen_key(e: InputEvent) -> bool:
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo:
		return false
	if not (k.physical_keycode == KEY_F11 or (k.physical_keycode == KEY_ENTER and k.alt_pressed)):
		return false
	var o := load_opts()
	o["fullscreen"] = not bool(o["fullscreen"])
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(o))
	apply(o)
	return true


## Vuelve a leer las opciones guardadas (si algo las cambió por fuera, como Alt+Enter).
func sync_from_disk() -> void:
	_opts = load_opts()
	if _ctl.has("fullscreen"):
		(_ctl["fullscreen"] as CheckButton).set_pressed_no_signal(bool(_opts["fullscreen"]))
