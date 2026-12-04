extends RefCounted
## Tipografías, colores y estilos compartidos de toda la interfaz.
##
## Fuentes: Luckiest Guy (Apache 2.0) para titulares y Nunito variable (OFL) para texto
## y números, en assets/fonts. Si a una le falta un signo, cae a Segoe UI.

const INK := Color(0.11, 0.07, 0.10)
const GOLD := Color(1.0, 0.80, 0.30)
const CREAM := Color(1.0, 0.95, 0.84)
const PAPER := Color(1.0, 0.96, 0.83)
const WOOD := Color(0.58, 0.34, 0.18)
const WOOD_DARK := Color(0.28, 0.16, 0.09)
const MONEY := Color(0.55, 0.95, 0.55)
const TEAL := Color(0.45, 0.95, 0.85)
# Dirección «Libreta» (sistema de diseño): papel rayado, lápiz rojo, cinta y resaltador.
const PAPER_LIGHT := Color(1.0, 0.98, 0.92)
const PAPER_OLD := Color(0.93, 0.88, 0.76)
const PAPER_EDGE := Color(0.75, 0.68, 0.58)
const SELLO := Color(0.62, 0.16, 0.12)
const AMBER := Color(0.62, 0.3, 0.05)
const INK_SOFT := Color(0.3, 0.22, 0.2)
const LEATHER := Color(0.36, 0.2, 0.12)
const HILITE := Color(1.0, 0.8, 0.3, 0.82)
const TAPE := Color(1.0, 0.88, 0.54, 0.8)

static var _display: Font
static var _body: Font
static var _num: Font


## Titulares, botones, carteles: Luckiest Guy (la letra del logo).
static func display() -> Font:
	if _display == null:
		var f := load("res://assets/fonts/LuckiestGuy-Regular.ttf") as FontFile
		f.fallbacks = [_nunito(900)]   # signos que Luckiest Guy no trae (◆ ✕ ★ …)
		_display = f
	return _display


## Texto normal: Nunito en negrita (700).
static func body() -> Font:
	if _body == null:
		_body = _nunito(700)
	return _body


## Contadores grandes: Nunito Black (900); los dígitos de Luckiest Guy se amontonan.
static func numbers() -> Font:
	if _num == null:
		_num = _nunito(900)
	return _num


## Nunito es variable: el grosor se elige con el eje «wght».
static func _nunito(weight: int) -> Font:
	var v := FontVariation.new()
	v.base_font = load("res://assets/fonts/Nunito-wght.ttf") as FontFile
	v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Segoe UI Symbol", "Segoe UI", "Arial"])
	v.fallbacks = [sys]
	return v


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
	# Luckiest Guy solo se ve bien en mayúsculas (sus minúsculas son versalitas desparejas)
	l.uppercase = ls.font == display()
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


## Texto suelto sobre la escena, con contorno de tinta (sin caja). Compatible con pill_label().
static func hud_text(text: String, size: int, fg: Color, font: Font = null) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = 2
	sb.content_margin_right = 2
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(text, size, fg, font if font != null else display(), maxi(6, size / 3))
	l.label_settings.shadow_color = Color(0, 0, 0, 0.45)
	l.label_settings.shadow_offset = Vector2(0, 3)
	l.label_settings.shadow_size = 4
	l.name = "L"
	p.add_child(l)
	return p


## Papel claro de hoja (fondo de LinedPaper y de la hoja de opciones).
static func paper_box(pad := Vector2(26, 18), border := Color(0, 0, 0, 0), bw := 0, radius := 4) -> StyleBoxFlat:
	var sb := box(PAPER, border, bw, radius, pad)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(2, 8)
	return sb


## Dibuja renglones, margen rojo y tiras de cinta sobre cualquier control (llamar desde _draw).
## tapes: [[fracción_x, grados], ...]   dots: cuadrícula de puntos en vez de renglones.
static func draw_paper(c: CanvasItem, sz: Vector2, top := 40.0, line_h := 28.0, margin_x := 46.0, tapes: Array = [], dots := false) -> void:
	LinedPaper.paper_lines(c, sz, top, line_h, margin_x, tapes, dots)


## Hoja de papel rayado: renglones, margen rojo y cinta arriba. Es un PanelContainer normal.
class LinedPaper extends PanelContainer:
	var line_top := 40.0
	var line_h := 28.0
	var margin_x := 46.0
	var tapes: Array = [[0.5, -3.0]]
	var dots := false

	func _init(pad := Vector2(26, 18), sb: StyleBox = null) -> void:
		if sb == null:
			var f := StyleBoxFlat.new()
			f.bg_color = PAPER
			f.set_corner_radius_all(4)
			f.content_margin_left = pad.x
			f.content_margin_right = pad.x
			f.content_margin_top = pad.y
			f.content_margin_bottom = pad.y
			f.shadow_color = Color(0, 0, 0, 0.45)
			f.shadow_size = 12
			f.shadow_offset = Vector2(2, 8)
			f.anti_aliasing = true
			sb = f
		add_theme_stylebox_override("panel", sb)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _draw() -> void:
		paper_lines(self, size, line_top, line_h, margin_x, tapes, dots)

	static func paper_lines(c: CanvasItem, sz: Vector2, top: float, line_h: float, margin_x: float, tapes: Array, dots: bool) -> void:
		if dots:
			var y := 14.0
			while y < sz.y - 4.0:
				var x := 14.0
				while x < sz.x - 4.0:
					c.draw_circle(Vector2(x, y), 1.6, Color(LEATHER, 0.22))
					x += 26.0
				y += 26.0
		else:
			var y := top
			while y < sz.y - 6.0:
				c.draw_line(Vector2(6, y), Vector2(sz.x - 6, y), Color(PAPER_EDGE, 0.65), 1.0)
				y += line_h
		if margin_x > 0.0:
			c.draw_line(Vector2(margin_x, 0), Vector2(margin_x, sz.y), Color(SELLO, 0.5), 2.0)
		for t in tapes:
			c.draw_set_transform(Vector2(sz.x * float(t[0]), 2), deg_to_rad(float(t[1])))
			c.draw_rect(Rect2(-46, -13, 92, 26), TAPE)
			c.draw_rect(Rect2(-46, -13, 92, 26), Color(AMBER, 0.25), false, 1.0)
		c.draw_set_transform(Vector2.ZERO)

## Etiqueta de precio (como la del logo): papel con punta y agujero a la derecha.
class PriceTag extends PanelContainer:
	func _init() -> void:
		var sb := StyleBoxEmpty.new()
		sb.content_margin_left = 20
		sb.content_margin_right = 46
		sb.content_margin_top = 6
		sb.content_margin_bottom = 2
		add_theme_stylebox_override("panel", sb)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var n := h * 0.5
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(w - n, 0), Vector2(w, h * 0.5), Vector2(w - n, h), Vector2(0, h)])
		var sh := PackedVector2Array()
		for p in pts:
			sh.append(p + Vector2(3, 6))
		draw_colored_polygon(sh, Color(0, 0, 0, 0.35))
		draw_colored_polygon(pts, PAPER_LIGHT)
		var ring := pts.duplicate()
		ring.append(pts[0])
		draw_polyline(ring, INK, 3.0, true)
		draw_circle(Vector2(w - n * 0.8, h * 0.5), 5.5, INK)


## Texto con un trazo de resaltador dorado detrás (los avisos de la dirección «Libreta»).
class Marker extends PanelContainer:
	var color := HILITE

	func _init() -> void:
		var sb := StyleBoxEmpty.new()
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		add_theme_stylebox_override("panel", sb)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _draw() -> void:
		# un trazo por renglón: si el aviso se parte en dos, se resaltan los dos
		var l := get_node_or_null("L") as Label
		var n := maxi(1, l.get_line_count() if l else 1)
		var h := size.y / n
		for i in n:
			var y := h * i
			var dx := 6.0 * float(i % 2)
			var pts := PackedVector2Array([Vector2(8 + dx, y + h * 0.52), Vector2(size.x - 2 - dx, y + h * 0.5), Vector2(size.x - 8 - dx, y + h * 0.9), Vector2(2 + dx, y + h * 0.92)])
			draw_colored_polygon(pts, color)


## Aviso con resaltador: texto crema con contorno sobre un trazo dorado.
static func marker(text: String, size: int) -> PanelContainer:
	var p := Marker.new()
	var l := label(text, size, CREAM, display(), 8)
	l.label_settings.shadow_color = Color(0, 0, 0, 0.4)
	l.label_settings.shadow_offset = Vector2(0, 3)
	l.name = "L"
	p.add_child(l)
	return p


static var _check_cache := {}


## Casilla dibujada a mano: cuadrito de papel con borde de tinta; marcada lleva una palomita roja.
static func check_icon(on: bool, sz := 24) -> ImageTexture:
	var key := "%s%d" % [on, sz]
	if _check_cache.has(key):
		return _check_cache[key]
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var s := float(sz)
	var r := 4.0
	for y in sz:
		for x in sz:
			var p := Vector2(x + 0.5, y + 0.5)
			var q := Vector2(clampf(p.x, 2.0 + r, s - 2.0 - r), clampf(p.y, 2.0 + r, s - 2.0 - r))
			var d := p.distance_to(q) - r
			var a := clampf(0.5 - (d - 0.0), 0.0, 1.0)
			if a <= 0.0:
				continue
			var col: Color = INK if d > -2.0 else PAPER_LIGHT
			if on:
				var dc := minf(_seg(p, Vector2(s * 0.24, s * 0.52), Vector2(s * 0.44, s * 0.74)), _seg(p, Vector2(s * 0.44, s * 0.74), Vector2(s * 0.84, s * 0.14))) - s * 0.08
				col = col.lerp(SELLO, clampf(0.5 - dc, 0.0, 1.0))
			col.a = a
			img.set_pixel(x, y, col)
	if on:
		# la palomita se sale un poco de la casilla, como hecha con prisa
		for y in sz:
			for x in sz:
				var p := Vector2(x + 0.5, y + 0.5)
				var dc := _seg(p, Vector2(s * 0.44, s * 0.74), Vector2(s * 0.92, s * 0.04)) - s * 0.08
				var a := clampf(0.5 - dc, 0.0, 1.0)
				if a > 0.0 and img.get_pixel(x, y).a < a:
					img.set_pixel(x, y, Color(SELLO, a))
	var tex := ImageTexture.create_from_image(img)
	_check_cache[key] = tex
	return tex


## Botón de la dirección «Libreta»: texto de tinta sobre el papel; con foco, trazo de resaltador
## y la casilla se marca. Para menús y la pausa.
static func check_button(text: String, size := 28) -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.icon = check_icon(false)
	b.add_theme_constant_override("h_separation", 14)
	b.add_theme_font_override("font", display())
	b.add_theme_font_size_override("font_size", size)
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 6
	empty.content_margin_right = 12
	empty.content_margin_top = 2
	empty.content_margin_bottom = 2
	var hl := StyleBoxFlat.new()
	hl.bg_color = HILITE
	hl.skew = Vector2(0.18, 0)
	hl.set_corner_radius_all(3)
	hl.content_margin_left = 6
	hl.content_margin_right = 12
	hl.content_margin_top = 2
	hl.content_margin_bottom = 2
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("disabled", empty)
	for st in ["hover", "focus", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, hl)
	for k in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, INK)
	b.add_theme_color_override("font_disabled_color", Color(INK, 0.4))
	b.add_theme_color_override("icon_normal_color", Color.WHITE)
	b.focus_entered.connect(func(): b.icon = check_icon(true))
	b.focus_exited.connect(func(): b.icon = check_icon(false))
	b.mouse_entered.connect(func(): b.icon = check_icon(true))
	b.mouse_exited.connect(func(): if not b.has_focus(): b.icon = check_icon(false))
	return b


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
