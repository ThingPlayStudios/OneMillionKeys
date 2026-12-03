extends RefCounted
## Tipografías, colores y estilos compartidos de toda la interfaz.
##
## Fuentes: por ahora usa fuentes que trae Windows (Segoe UI Black para titulares,
## Segoe UI Semibold para texto, Bahnschrift para números). Cuando se descarguen las
## fuentes libres (Luckiest Guy + Nunito, licencia OFL) solo hay que cambiar este archivo.

const INK := Color(0.11, 0.07, 0.10)
const GOLD := Color(1.0, 0.80, 0.30)
const CREAM := Color(1.0, 0.95, 0.84)
const PAPER := Color(1.0, 0.96, 0.83)
const WOOD := Color(0.58, 0.34, 0.18)
const WOOD_DARK := Color(0.28, 0.16, 0.09)
const MONEY := Color(0.55, 0.95, 0.55)
const TEAL := Color(0.45, 0.95, 0.85)

static var _display: Font
static var _body: Font
static var _num: Font


## Titulares, botones, carteles.
static func display() -> Font:
	if _display == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Segoe UI", "Arial Black"])
		f.font_weight = 900
		_display = f
	return _display


## Texto normal.
static func body() -> Font:
	if _body == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Segoe UI Semibold", "Segoe UI", "Arial"])
		f.font_weight = 600
		_body = f
	return _body


## Contadores grandes.
static func numbers() -> Font:
	if _num == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Bahnschrift", "Segoe UI Black", "Arial Black"])
		f.font_weight = 700
		_num = f
	return _num


static var _cursor_done := false


## Cursor del mouse con forma de llavecita dorada (la punta es la punta de la llave).
## Se dibuja por código, así que no hay archivo que cargar.
static func install_cursor() -> void:
	if _cursor_done or DisplayServer.get_name() == "headless":
		return
	_cursor_done = true
	Input.set_custom_mouse_cursor(cursor_image(), Input.CURSOR_ARROW, Vector2(2, 2))


static func _seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func cursor_image() -> Image:
	var sz := 32
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var u := Vector2(1, 1).normalized()
	var n := Vector2(-1, 1).normalized()
	var tip := Vector2(3.8, 3.8)
	var ring := Vector2(23.0, 23.0)
	var gold := Color(1.0, 0.80, 0.30)
	var gold_hi := Color(1.0, 0.93, 0.62)
	for y in sz:
		for x in sz:
			var p := Vector2(x + 0.5, y + 0.5)
			# caña de la llave
			var d := _seg(p, tip, ring - u * 5.0) - 1.9
			# dientes que salen hacia abajo-izquierda
			for t: float in [5.0, 9.0]:
				var q: Vector2 = tip + u * t
				d = minf(d, _seg(p, q, q + n * 4.2) - 1.5)
			# argolla (anillo)
			var r := p.distance_to(ring)
			d = minf(d, absf(r - 5.6) - 2.3)
			var fill_a := clampf(0.5 - d, 0.0, 1.0)
			var line_a := clampf(0.5 - (d - 1.6), 0.0, 1.0)
			if line_a <= 0.0:
				continue
			# brillo arriba a la izquierda de cada pieza
			var shade := gold_hi if (p - ring).dot(Vector2(-1, -1)) > 3.0 and r < 9.0 or (p - tip).dot(n) < -0.6 and r > 8.0 else gold
			var c := INK.lerp(shade, fill_a)
			c.a = line_a
			img.set_pixel(x, y, c)
	return img


static func box(bg: Color, border := INK, bw := 3, radius := 12, pad := Vector2(14, 8)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad.x
	sb.content_margin_right = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_bottom = pad.y
	sb.anti_aliasing = true
	return sb


static func shadowed(sb: StyleBoxFlat, size := 6, offset := Vector2(0, 4)) -> StyleBoxFlat:
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = size
	sb.shadow_offset = offset
	return sb


static func label(text: String, size: int, color: Color, font: Font = null, outline := 0) -> Label:
	var l := Label.new()
	l.text = text
	var ls := LabelSettings.new()
	ls.font = font if font != null else body()
	ls.font_size = size
	ls.font_color = color
	if outline > 0:
		ls.outline_size = outline
		ls.outline_color = INK
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Una "pastilla": panel redondeado con una etiqueta adentro.
static func pill(text: String, size: int, fg: Color, bg: Color, font: Font = null) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", shadowed(box(bg, INK, 3, 14, Vector2(14, 4)), 4, Vector2(0, 3)))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(text, size, fg, font if font != null else display())
	l.name = "L"
	p.add_child(l)
	return p


static func pill_label(p: PanelContainer) -> Label:
	return p.get_node("L") as Label


## Tema base: fuente de texto, botones como etiquetas de madera.
static func theme(button_size := 22) -> Theme:
	var t := Theme.new()
	t.default_font = body()
	t.default_font_size = 18
	var normal := shadowed(box(WOOD, INK, 4, 12, Vector2(18, 6)), 5, Vector2(0, 4))
	var hover := normal.duplicate()
	hover.bg_color = Color(0.98, 0.74, 0.25)
	var pressed := hover.duplicate()
	pressed.bg_color = Color(1.0, 0.84, 0.4)
	pressed.shadow_offset = Vector2(0, 1)
	var disabled := normal.duplicate()
	disabled.bg_color = Color(0.27, 0.21, 0.22)
	disabled.border_color = Color(0.16, 0.12, 0.14)
	disabled.shadow_size = 0
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("focus", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_font("font", "Button", display())
	t.set_font_size("font_size", "Button", button_size)
	t.set_color("font_color", "Button", CREAM)
	t.set_color("font_hover_color", "Button", INK)
	t.set_color("font_focus_color", "Button", INK)
	t.set_color("font_pressed_color", "Button", INK)
	t.set_color("font_hover_pressed_color", "Button", INK)
	t.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.4))
	t.set_font("font", "Label", body())
	t.set_font("font", "CheckButton", body())
	# Barras de desplazamiento y deslizadores
	var grab := box(GOLD, INK, 2, 8, Vector2(4, 4))
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab)
	t.set_stylebox("grabber_pressed", "VScrollBar", grab)
	t.set_stylebox("scroll", "VScrollBar", box(Color(0, 0, 0, 0.35), Color(0, 0, 0, 0), 0, 8, Vector2(5, 0)))
	t.set_stylebox("slider", "HSlider", box(WOOD_DARK, INK, 2, 6, Vector2(0, 4)))
	t.set_stylebox("grabber_area", "HSlider", box(GOLD, INK, 2, 6, Vector2(0, 4)))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(GOLD, INK, 2, 6, Vector2(0, 4)))
	return t
