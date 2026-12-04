extends Control
## Ícono de un logro dibujado con vectores (sin emojis ni fuentes de íconos): una medalla
## morada con borde dorado y un dibujito al centro. Lo usan la tarjeta de ¡LOGRO!, la pestaña
## Logros de la libreta y la herramienta que hace los PNG para Steam (tools/make_ach_icons.gd).
## Todo se dibuja en un espacio de 100×100 que se escala al tamaño del control.

const UI = preload("res://scripts/ui.gd")

## id del logro (el mismo de achievements.gd).
var id := "primera":
	set(v):
		id = v
		queue_redraw()
## Bloqueado: todo en grises.
var locked := false:
	set(v):
		locked = v
		queue_redraw()
## Fondo: "disc" (medalla redonda), "square" (cuadro de Steam) o "none" (solo el dibujo).
var frame := "disc"
## Si tiene alfa, pinta el dibujo de este color en vez de dorado (sellos de la libreta).
var tint := Color(0, 0, 0, 0)
## Texto para los dibujos que lo llevan (el número del camión de "camion").
var text := ""

var _s := 1.0
var _ink := UI.INK
var _fill := UI.GOLD
var _hi := Color(1.0, 0.93, 0.62)
var _red := Color(0.86, 0.3, 0.26)
var _bg := Color(0.32, 0.19, 0.38)
var _rim := UI.GOLD


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func make(ach_id: String, px: float, is_locked := false, frame_kind := "disc") -> Control:
	var c = (load("res://scripts/ach_icon.gd") as GDScript).new()
	c.custom_minimum_size = Vector2(px, px)
	c.size = Vector2(px, px)
	c.frame = frame_kind
	c.locked = is_locked
	c.id = ach_id
	return c


## Ícono de una rama de la libreta, pintado de un color (sin medalla).
static func branch(b: String, px: float, col: Color) -> Control:
	var c := make("rama_" + b.replace(" ", "_").replace("ú", "u"), px, false, "none")
	c.set("tint", col)
	return c


func _draw() -> void:
	_s = minf(size.x, size.y) / 100.0
	if locked:
		_fill = Color(0.66, 0.62, 0.6)
		_hi = Color(0.8, 0.77, 0.74)
		_red = Color(0.55, 0.52, 0.5)
		_bg = Color(0.3, 0.28, 0.3)
		_rim = Color(0.5, 0.47, 0.45)
		_ink = Color(0.16, 0.14, 0.15)
	else:
		_fill = UI.GOLD
		_hi = Color(1.0, 0.93, 0.62)
		_red = Color(0.86, 0.3, 0.26)
		_bg = Color(0.32, 0.19, 0.38)
		_rim = UI.GOLD
		_ink = UI.INK
	if tint.a > 0.0:
		_fill = tint
		_hi = tint.lightened(0.35)
	match frame:
		"disc":
			draw_circle(_p(50, 50), 50 * _s, _ink)
			draw_circle(_p(50, 50), 46 * _s, _rim)
			draw_circle(_p(50, 50), 40 * _s, _bg)
		"square":
			var sb := UI.box(_bg.darkened(0.2), _rim, int(4 * _s), int(14 * _s), Vector2.ZERO)
			draw_style_box(sb, Rect2(Vector2.ZERO, Vector2(100, 100) * _s))
			draw_circle(_p(50, 50), 41 * _s, _bg)
	var g := Callable(self, "_g_" + id)
	if g.is_valid():
		g.call()
	else:
		_g_primera()


# ------------------------------------------------------------------ ayudas de dibujo

func _p(x: float, y: float) -> Vector2:
	return Vector2(x, y) * _s


func _pts(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, arr.size(), 2):
		out.append(_p(arr[i], arr[i + 1]))
	return out


## Polígono relleno con borde de tinta.
func _poly(arr: Array, col: Color, w := 3.0) -> void:
	var pts := _pts(arr)
	draw_colored_polygon(pts, col)
	if w > 0.0:
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, _ink, w * _s, true)


func _circ(x: float, y: float, r: float, col: Color, w := 3.0) -> void:
	draw_circle(_p(x, y), (r + w * 0.5) * _s, _ink)
	draw_circle(_p(x, y), (r - w * 0.5) * _s, col)


func _ring(x: float, y: float, r: float, thick: float, col: Color, w := 3.0) -> void:
	draw_arc(_p(x, y), r * _s, 0, TAU, 48, _ink, (thick + w * 2.0) * _s, true)
	draw_arc(_p(x, y), r * _s, 0, TAU, 48, col, thick * _s, true)


func _line(x1: float, y1: float, x2: float, y2: float, thick: float, col: Color, w := 3.0) -> void:
	draw_line(_p(x1, y1), _p(x2, y2), _ink, (thick + w * 2.0) * _s, true)
	draw_circle(_p(x1, y1), (thick * 0.5 + w) * _s, _ink)
	draw_circle(_p(x2, y2), (thick * 0.5 + w) * _s, _ink)
	draw_line(_p(x1, y1), _p(x2, y2), col, thick * _s, true)
	draw_circle(_p(x1, y1), thick * 0.5 * _s, col)
	draw_circle(_p(x2, y2), thick * 0.5 * _s, col)


func _rect(x: float, y: float, w: float, h: float, col: Color, ow := 3.0) -> void:
	_poly([x, y, x + w, y, x + w, y + h, x, y + h], col, ow)


## Texto grande centrado (números de los logros).
func _text(t: String, x: float, y: float, px: float, col: Color) -> void:
	var f := UI.display()
	var fs := int(px * _s)
	var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pos := _p(x, y) + Vector2(-tw * 0.5, f.get_ascent(fs) * 0.36)
	draw_string_outline(f, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(maxf(6.0 * _s, 2.0)), _ink)
	draw_string(f, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## Una llave: argolla en (x,y), caña hacia el ángulo dado.
func _key(x: float, y: float, ang: float, ln: float, col: Color, sc := 1.0) -> void:
	var d := Vector2.from_angle(ang)
	var n := d.orthogonal()
	var o := Vector2(x, y)
	var a := o + d * 10.0 * sc
	var b := o + d * ln * sc
	_line(a.x, a.y, b.x, b.y, 6.0 * sc, col)
	for t: float in [0.72, 0.9]:
		var q := o + d * ln * sc * t
		var e := q + n * 8.0 * sc
		_line(q.x, q.y, e.x, e.y, 5.0 * sc, col)
	_ring(x, y, 8.5 * sc, 6.0 * sc, col)


func _star(cx: float, cy: float, r: float, col: Color) -> void:
	var arr := []
	for i in 10:
		var rr := r if i % 2 == 0 else r * 0.45
		var ang := -PI / 2.0 + i * PI / 5.0
		arr.append(cx + cos(ang) * rr)
		arr.append(cy + sin(ang) * rr)
	_poly(arr, col, 2.5)


# ------------------------------------------------------------------ dibujos (uno por logro)

func _g_primera() -> void:
	_key(34, 34, PI / 4.0, 50, _fill, 1.15)
	_star(72, 28, 8, _hi)


func _g_cien() -> void:
	_key(30, 34, PI / 4.0, 38, _fill, 0.8)
	_text("100", 54, 62, 34, _hi)


func _g_mil() -> void:
	_key(26, 30, PI / 3.0, 36, _fill, 0.75)
	_key(42, 28, PI / 2.5, 36, _fill, 0.75)
	_text("1K", 60, 62, 38, _hi)


func _crate(x: float, y: float, w: float, h: float) -> void:
	_rect(x, y, w, h, Color(0.74, 0.5, 0.28) if not locked else _fill.darkened(0.2))
	_line(x + 4, y + 4, x + w - 4, y + h - 4, 3.0, Color(0.6, 0.38, 0.2) if not locked else _fill.darkened(0.35), 1.5)
	_rect(x, y, w, h * 0.22, Color(0.82, 0.58, 0.32) if not locked else _fill, 3.0)


func _g_diezmil() -> void:
	_crate(22, 40, 56, 38)
	_text("10K", 50, 58, 30, _hi)


func _g_cienmil() -> void:
	_crate(16, 50, 34, 28)
	_crate(50, 50, 34, 28)
	_crate(33, 24, 34, 28)
	_text("100K", 50, 84, 20, _hi)


func _g_medio() -> void:
	# balanza
	_line(50, 26, 50, 74, 5, _fill)
	_line(24, 34, 76, 34, 5, _fill)
	_poly([14, 52, 34, 52, 30, 60, 18, 60], _fill)
	_poly([66, 52, 86, 52, 82, 60, 70, 60], _fill)
	_line(24, 34, 18, 52, 2, _hi, 1.5)
	_line(24, 34, 30, 52, 2, _hi, 1.5)
	_line(76, 34, 70, 52, 2, _hi, 1.5)
	_line(76, 34, 82, 52, 2, _hi, 1.5)
	_rect(36, 72, 28, 7, _fill)
	_circ(50, 26, 5, _hi)


func _g_millon() -> void:
	_poly([20, 66, 16, 32, 34, 48, 50, 24, 66, 48, 84, 32, 80, 66], _fill)
	_rect(20, 64, 60, 12, _hi)
	_circ(50, 46, 5, _red, 2.5)
	_circ(16, 32, 4, _hi, 2.5)
	_circ(50, 24, 4, _hi, 2.5)
	_circ(84, 32, 4, _hi, 2.5)


func _board(x: float, y: float, w: float, h: float) -> void:
	_rect(x, y, w, h, Color(0.86, 0.6, 0.32) if not locked else _fill)
	for r in 3:
		for c in 4:
			var px := x + w * (0.18 + c * 0.215)
			var py := y + h * (0.24 + r * 0.26)
			draw_circle(_p(px, py), 2.6 * _s, _ink)
			if r < 2:
				_line(px, py + 2, px, py + h * 0.17, 2.4, _hi, 1.2)


func _g_tablero() -> void:
	_line(30, 70, 26, 84, 4, _fill)
	_line(70, 70, 74, 84, 4, _fill)
	_board(20, 22, 60, 50)


func _g_tableros25() -> void:
	_board(14, 16, 48, 40)
	_board(38, 38, 48, 40)
	_text("25", 62, 60, 26, _hi)


func _g_llenas() -> void:
	# llavero repleto: argolla arriba y llaves colgando en abanico
	for i in 3:
		var ang := deg_to_rad(60.0 + i * 30.0)
		var o := Vector2(50, 26) + Vector2.from_angle(ang) * 11.0
		_key(o.x, o.y + 7, ang, 50, _hi if i == 1 else _fill, 0.8)
	_ring(50, 26, 11, 5, _fill)


func _g_error() -> void:
	_line(28, 28, 72, 72, 13, _red)
	_line(72, 28, 28, 72, 13, _red)


func _truck(n: String) -> void:
	_rect(12, 34, 50, 32, _fill)
	_poly([62, 44, 78, 44, 88, 56, 88, 66, 62, 66], _hi)
	_rect(68, 47, 10, 8, Color(0.55, 0.75, 0.95) if not locked else _hi, 2.0)
	_circ(28, 70, 8, _ink.lightened(0.25))
	_circ(74, 70, 8, _ink.lightened(0.25))
	_circ(28, 70, 3, _hi, 1.5)
	_circ(74, 70, 3, _hi, 1.5)
	_text(n, 37, 50, 26, _red)


## Nota de Mateo doblada, con renglones (llega por el tubo al terminar un tramo).
func _paper_note(n: String) -> void:
	var paper := Color(1.0, 0.95, 0.8) if not locked else _fill
	_poly([24, 18, 66, 18, 78, 30, 78, 82, 24, 82], paper)
	_poly([66, 18, 66, 30, 78, 30], paper.darkened(0.18))
	for i in 4:
		_line(32, 36 + i * 10, 64 if i < 3 else 52, 36 + i * 10, 3, _ink.lightened(0.45))
	if n != "":
		_circ(68, 70, 13, _red)
		_text(n, 68, 70, 20, Color.WHITE if not locked else _hi)


func _g_entrega2() -> void:
	_paper_note("")


func _g_entrega4() -> void:
	_paper_note("4")


## Camión de entrega con cualquier número (tarjeta de "Llegó otra entrega").
func _g_camion() -> void:
	_truck(text)


func _g_entrega6() -> void:
	# «Toda la historia»: el baúl de Mateo con los 40
	_chest(20, 16, 60, 44)
	_text("40", 50, 78, 26, _hi)


func _diamond(cx: float, cy: float, r: float, col: Color) -> void:
	_poly([cx, cy - r, cx + r * 0.8, cy, cx, cy + r, cx - r * 0.8, cy], col)
	_poly([cx, cy - r * 0.55, cx + r * 0.4, cy, cx, cy + r * 0.55, cx - r * 0.4, cy], col.lightened(0.35), 0.0)


func _chest(x: float, y: float, w: float, h: float) -> void:
	var wood := Color(0.62, 0.38, 0.2) if not locked else _fill.darkened(0.3)
	_rect(x, y + h * 0.4, w, h * 0.6, wood)
	_poly([x, y + h * 0.4, x, y + h * 0.18, x + w * 0.15, y, x + w * 0.85, y, x + w, y + h * 0.18, x + w, y + h * 0.4], wood.lightened(0.12))
	_rect(x + w * 0.12, y, w * 0.1, h, _fill, 2.0)
	_rect(x + w * 0.78, y, w * 0.1, h, _fill, 2.0)
	_rect(x + w * 0.42, y + h * 0.3, w * 0.16, h * 0.24, _hi, 2.5)


func _g_baul() -> void:
	_chest(18, 34, 64, 44)
	_diamond(50, 22, 12, Color(0.45, 0.95, 0.85) if not locked else _hi)


func _g_recuerdos10() -> void:
	# álbum con foto
	_rect(18, 22, 64, 56, Color(0.62, 0.2, 0.18) if not locked else _fill.darkened(0.3))
	_rect(28, 30, 44, 34, Color(1.0, 0.96, 0.84) if not locked else _hi, 2.5)
	_poly([32, 60, 44, 44, 52, 54, 58, 48, 68, 60], Color(0.45, 0.7, 0.55) if not locked else _fill, 2.0)
	_circ(60, 38, 4, _fill, 2.0)
	_text("10", 50, 80, 22, _hi)


func _cat_head(cx: float, cy: float, r: float) -> void:
	var fur := Color(0.95, 0.62, 0.3) if not locked else _fill
	_poly([cx - r * 0.95, cy - r * 0.2, cx - r * 0.85, cy - r * 1.15, cx - r * 0.25, cy - r * 0.75], fur)
	_poly([cx + r * 0.95, cy - r * 0.2, cx + r * 0.85, cy - r * 1.15, cx + r * 0.25, cy - r * 0.75], fur)
	_circ(cx, cy, r, fur)
	# ojitos cerrados y nariz
	draw_arc(_p(cx - r * 0.38, cy - r * 0.05), r * 0.18 * _s, 0.2, PI - 0.2, 10, _ink, 2.6 * _s, true)
	draw_arc(_p(cx + r * 0.38, cy - r * 0.05), r * 0.18 * _s, 0.2, PI - 0.2, 10, _ink, 2.6 * _s, true)
	_poly([cx - r * 0.12, cy + r * 0.2, cx + r * 0.12, cy + r * 0.2, cx, cy + r * 0.34], Color(0.9, 0.45, 0.5), 1.5)
	for sgn: float in [-1.0, 1.0]:
		draw_line(_p(cx + sgn * r * 0.35, cy + r * 0.35), _p(cx + sgn * r * 1.05, cy + r * 0.25), _ink, 1.6 * _s, true)
		draw_line(_p(cx + sgn * r * 0.35, cy + r * 0.45), _p(cx + sgn * r * 1.0, cy + r * 0.55), _ink, 1.6 * _s, true)


func _heart(cx: float, cy: float, r: float, col: Color) -> void:
	var arr := []
	for i in 40:
		var t := TAU * i / 40.0
		var x := 16.0 * pow(sin(t), 3)
		var y := -(13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t))
		arr.append(cx + x * r / 16.0)
		arr.append(cy + y * r / 16.0)
	_poly(arr, col)


func _g_gato() -> void:
	_cat_head(50, 54, 26)


func _g_gato25() -> void:
	_heart(50, 52, 30, _red)
	_text("25", 50, 50, 24, _hi)


func _g_regalo() -> void:
	_rect(22, 44, 56, 36, _red)
	_rect(18, 34, 64, 12, _red.lightened(0.15))
	_rect(45, 34, 10, 46, _fill, 2.5)
	_poly([50, 34, 34, 22, 30, 32], _fill, 2.5)
	_poly([50, 34, 66, 22, 70, 32], _fill, 2.5)
	_key(68, 62, PI * 0.75, 26, _hi, 0.55)


func _radio_body() -> void:
	_line(62, 30, 76, 14, 3, _hi)
	_rect(14, 30, 72, 46, Color(0.62, 0.38, 0.2) if not locked else _fill.darkened(0.3))
	_circ(36, 53, 14, _fill, 2.5)
	for i in 3:
		draw_arc(_p(36, 53), (4 + i * 4) * _s, 0, TAU, 24, _ink, 1.4 * _s, true)
	_rect(56, 40, 22, 10, _hi, 2.0)
	_circ(62, 63, 4, _fill, 2.0)
	_circ(73, 63, 4, _fill, 2.0)


func _g_radio() -> void:
	_radio_body()
	_line(14, 86, 86, 18, 7, _red)


func _g_dial() -> void:
	_poly([36, 28, 74, 20, 74, 28, 36, 36], _fill)
	_line(38, 32, 38, 66, 4, _fill)
	_line(72, 24, 72, 58, 4, _fill)
	_circ(30, 68, 9, _hi)
	_circ(64, 60, 9, _hi)


func _camera() -> void:
	_rect(36, 26, 22, 10, _fill)
	_rect(14, 34, 72, 44, Color(0.3, 0.26, 0.3) if not locked else _fill.darkened(0.35))
	_circ(50, 56, 16, _fill)
	_circ(50, 56, 9, Color(0.35, 0.55, 0.85) if not locked else _hi, 2.5)
	_circ(46, 52, 3, Color(1, 1, 1, 0.9), 0.0)
	_rect(72, 40, 8, 6, _hi, 2.0)


func _g_foto() -> void:
	_camera()
	_star(80, 22, 9, _hi)


func _g_tormenta() -> void:
	# nube y rayo
	var cloud := Color(0.55, 0.55, 0.68) if not locked else _fill.darkened(0.35)
	_circ(36, 36, 14, cloud)
	_circ(56, 30, 18, cloud)
	_circ(70, 40, 12, cloud)
	_rect(28, 38, 50, 14, cloud, 0.0)
	draw_line(_p(26, 52), _p(80, 52), _ink, 3 * _s, true)
	_poly([52, 46, 38, 70, 50, 70, 42, 90, 66, 60, 54, 60, 62, 46], _fill)


func _bell() -> void:
	_poly([28, 64, 30, 46, 38, 34, 50, 30, 62, 34, 70, 46, 72, 64], _fill)
	_rect(18, 64, 64, 10, _hi)
	_circ(50, 26, 5, _hi)


func _g_pedido() -> void:
	_bell()
	draw_arc(_p(50, 50), 40 * _s, deg_to_rad(-160), deg_to_rad(-130), 8, _hi, 3 * _s, true)
	draw_arc(_p(50, 50), 40 * _s, deg_to_rad(-50), deg_to_rad(-20), 8, _hi, 3 * _s, true)


func _house(x: float, y: float, w: float, col: Color) -> void:
	_rect(x, y, w, w * 0.8, col)
	_poly([x - w * 0.15, y + 1, x + w * 0.5, y - w * 0.55, x + w * 1.15, y + 1], _red)
	_rect(x + w * 0.38, y + w * 0.36, w * 0.24, w * 0.44, Color(0.45, 0.28, 0.16) if not locked else _ink.lightened(0.3), 2.0)


func _g_pedidos15() -> void:
	_house(14, 48, 28, _hi)
	_house(58, 48, 28, _hi)
	_house(34, 38, 32, _fill)
	_text("15", 50, 86, 20, _hi)


func _g_maquinas() -> void:
	var arr := []
	var teeth := 10
	for i in teeth * 4:
		var ang := TAU * i / float(teeth * 4)
		var r := 34.0 if (i % 4) in [0, 1] else 26.0
		arr.append(50 + cos(ang) * r)
		arr.append(50 + sin(ang) * r)
	_poly(arr, _fill)
	_circ(50, 50, 11, _bg)


func _notebook(label: String, cover: Color) -> void:
	_rect(26, 16, 52, 68, cover)
	_rect(32, 22, 40, 56, cover.lightened(0.15), 0.0)
	for i in 6:
		_circ(26, 24 + i * 11, 3.2, _hi, 2.0)
	_text(label, 54, 50, 26 if label.length() < 3 else 21, _hi)


func _g_mejoras10() -> void:
	_notebook("10", Color(0.86, 0.45, 0.2) if not locked else _fill.darkened(0.3))


func _g_mejoras100() -> void:
	_notebook("100", Color(0.25, 0.45, 0.8) if not locked else _fill.darkened(0.3))


func _g_rico() -> void:
	_rect(16, 18, 68, 64, Color(0.4, 0.42, 0.48) if not locked else _fill.darkened(0.35))
	_rect(22, 24, 56, 52, Color(0.5, 0.52, 0.58) if not locked else _fill.darkened(0.2), 2.0)
	_circ(48, 50, 15, _fill)
	for i in 8:
		var a := TAU * i / 8.0
		draw_line(_p(48 + cos(a) * 9, 50 + sin(a) * 9), _p(48 + cos(a) * 13, 50 + sin(a) * 13), _ink, 2 * _s, true)
	_circ(48, 50, 4, _hi, 2.0)
	_rect(70, 40, 6, 20, _hi, 2.0)
	_text("$", 78, 22, 22, Color(0.55, 0.95, 0.55) if not locked else _hi)


func _g_hora() -> void:
	# taza de café con vapor
	_ring(70, 54, 9, 5, _fill)
	_poly([22, 40, 78, 40, 72, 76, 28, 76], _fill)
	_rect(22, 38, 56, 6, _hi, 2.5)
	_poly([16, 78, 84, 78, 80, 84, 20, 84], _hi, 2.5)
	for i in 3:
		var x := 36.0 + i * 13.0
		draw_arc(_p(x - 3, 26), 5 * _s, -PI / 2, PI / 2, 8, _hi, 3 * _s, true)
		draw_arc(_p(x + 3, 17), 5 * _s, PI / 2, PI * 1.5, 8, _hi, 3 * _s, true)


# ------------------------------------------------------------------ ramas de la libreta (id "rama_...")

func _g_rama_Fundamentos() -> void:
	# martillo
	_line(30, 78, 62, 40, 9, _hi)
	_poly([44, 30, 62, 16, 84, 40, 66, 54], _fill)


func _g_rama_Manos() -> void:
	# mano abierta
	for i in 4:
		var x := 33.0 + i * 11.0
		_line(x, 52, x, 20 + absf(i - 1.5) * 6.0, 8, _fill)
	_line(26, 58, 14, 44, 8, _fill)
	_poly([26, 46, 74, 46, 72, 72, 60, 84, 38, 84, 28, 70], _fill)
	for i in 3:
		draw_line(_p(38.5 + i * 11, 46), _p(38.5 + i * 11, 52), _fill, 4 * _s)


func _g_rama_Carga() -> void:
	for i in 3:
		var ang := deg_to_rad(60.0 + i * 30.0)
		var o := Vector2(50, 28) + Vector2.from_angle(ang) * 11.0
		_key(o.x, o.y + 7, ang, 46, _fill, 0.8)
	_ring(50, 28, 11, 6, _fill)


func _g_rama_Imanes() -> void:
	# imán de herradura
	draw_arc(_p(50, 44), 24 * _s, 0, PI, 32, _ink, 22 * _s, true)
	draw_arc(_p(50, 44), 24 * _s, 0.02, PI - 0.02, 32, _fill, 16 * _s, true)
	_rect(18, 22, 16, 22, _fill)
	_rect(66, 22, 16, 22, _fill)
	_rect(18, 16, 16, 10, _hi)
	_rect(66, 16, 16, 10, _hi)


func _g_rama_Tableros() -> void:
	_rect(18, 20, 64, 58, _fill)
	for r in 3:
		for c in 4:
			draw_circle(_p(28 + c * 14.5, 32 + r * 16), 3.2 * _s, _ink)


func _g_rama_Llaves_vivas() -> void:
	# llave con patitas
	_line(36, 66, 30, 82, 4, _fill)
	_line(48, 66, 48, 82, 4, _fill)
	_line(60, 66, 66, 82, 4, _fill)
	_line(36, 58, 84, 58, 8, _fill)
	_line(74, 58, 74, 70, 6, _fill)
	_ring(28, 56, 12, 7, _fill)
	draw_circle(_p(25, 50), 3 * _s, _ink)
	draw_circle(_p(32, 50), 3 * _s, _ink)


func _g_rama_Oficio() -> void:
	_diamond(50, 50, 34, _fill)


func _g_rama_Logros() -> void:
	_star(50, 52, 36, _fill)


func _g_rama_Recuerdos() -> void:
	# sobre
	_rect(14, 26, 72, 50, _fill)
	_poly([14, 26, 50, 56, 86, 26], _hi, 3.0)


func _g_rama_Numeros() -> void:
	# lápiz
	_poly([22, 86, 26, 68, 72, 22, 86, 36, 40, 82], _fill)
	_poly([22, 86, 26, 68, 40, 82], _hi, 3.0)
	_poly([72, 22, 86, 36, 80, 42, 66, 28], _red, 3.0)


func _g_puerta() -> void:
	# la puerta del fondo, entreabierta, con luz que se cuela
	_poly([30, 86, 30, 30, 34, 20, 50, 14, 66, 20, 70, 30, 70, 86], Color(1.0, 0.92, 0.6) if not locked else _hi)
	_poly([30, 86, 30, 30, 34, 20, 44, 16, 56, 22, 56, 90], Color(0.55, 0.32, 0.18) if not locked else _fill.darkened(0.3))
	_circ(50, 56, 3.5, _fill, 2.0)
	_poly([56, 87, 70, 86, 80, 88, 74, 91, 56, 91], Color(1.0, 0.85, 0.4, 0.6) if not locked else Color(1, 1, 1, 0.2), 0.0)
