extends Control
## Árbol de mejoras en hexágonos (pestaña «Árbol» de la libreta).
## Lo crea upgrade_panel.gd dentro de la libreta; no va en ninguna escena.
##
## - Al principio solo se ve «Primer día» y la mejora que sale de él. Cada compra destapa
##   sus hijas (aparecen con un saltito) y el árbol se va abriendo en 7 direcciones,
##   una por rama.
## - Arrastrar con el mouse mueve el árbol; la rueda acerca y aleja. Con control, el foco
##   salta entre hexágonos y el árbol lo sigue.
## - Click en un hexágono que alcanza = comprar. Al pasar el mouse, la ficha de abajo
##   dice qué hace y cuánto cuesta.

signal buy_requested(id: int)

const UI = preload("res://scripts/ui.gd")
const T = preload("res://scripts/i18n.gd")
const AchIcon = preload("res://scripts/ach_icon.gd")

const HR := 34.0          # radio del hexágono dibujado (px)
const CELL := 50.0        # radio de la celda de la cuadrícula (deja un huequito entre hexágonos)
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)]
const ZOOM_MIN := 0.25
const RING := 86.6        # distancia entre un nivel del árbol y el siguiente
const ZOOM_MAX := 1.6
# estados (los mismos números que el enum de upgrade_panel.gd)
const OWNED := 0
const BUY := 1
const POOR := 2
const GOAL := 5
const INK_SOFT := Color(0.3, 0.22, 0.2)
static var colors: Dictionary = {}   # rama -> color (lo pone upgrade_panel.gd)

var game: Node
var up: RefCounted
var _canvas: Control
var _pos := {}            # id -> Vector2 (centro, sin zoom)
var _hex := {}            # id -> HexNode
var _seen := {}           # ids que ya se mostraron (las nuevas aparecen con un saltito)
var _zoom := 1.0
var _drag := false
var _dragged := 0.0
var _info: PanelContainer
var _info_name: Label
var _info_fx: Label
var _info_cost: Label
var _info_btn: Button
var _info_id := -1
var _t := 0.0
var _need_center := false


func build(g: Node, u: RefCounted) -> void:
	game = g
	up = u
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(400, 300)
	_canvas = Control.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_links)
	add_child(_canvas)
	_layout()
	_build_info()
	resized.connect(func(): _info.position = Vector2(12, size.y - _info.size.y - 12))


# ------------------------------------------------------------------ acomodo en la cuadrícula
static func _px(c: Vector2i) -> Vector2:
	return Vector2(CELL * sqrt(3.0) * (c.x + c.y * 0.5), CELL * 1.5 * c.y)


static func _hex_dist(a: Vector2i, b: Vector2i) -> int:
	var d := a - b
	return (absi(d.x) + absi(d.y) + absi(d.x + d.y)) / 2


## Coloca las 300 mejoras en círculo: la raíz al centro, cada nivel un anillo más afuera y
## cada rama con una rebanada del pastel del tamaño de lo que cuelga de ella. Después cada
## punto se acomoda en la celda hexagonal libre más cercana.
func _layout() -> void:
	var weight := {}
	_weigh(0, weight)
	var want := {}   # id -> Vector2 ideal
	_place(0, 0, 0.0, TAU, weight, want)
	# cada hija va pegada a su madre (líneas cortas), en la celda libre que más se acerque
	# al lugar que le tocaba en el pastel
	var used := {}
	var cell := {0: Vector2i.ZERO}
	used[Vector2i.ZERO] = true
	var queue: Array = [0]
	while not queue.is_empty():
		var pid: int = queue.pop_front()
		var pc: Vector2i = cell[pid]
		var kids: Array = up.children_of(pid)
		kids.sort_custom(func(a, b): return a["costo"] < b["costo"])
		for k in kids:
			var id: int = k["id"]
			var target: Vector2 = want[id]
			var best := pc
			var best_s := INF
			for d in range(1, 8):
				for q in range(-d, d + 1):
					for r in range(maxi(-d, -q - d), mini(d, -q + d) + 1):
						var cc := pc + Vector2i(q, r)
						if used.has(cc) or _hex_dist(cc, pc) != d:
							continue
						var sc := _px(cc).distance_to(target) + (d - 1) * 140.0
						if sc < best_s:
							best_s = sc
							best = cc
				if best_s < INF and d >= 1:
					break
			cell[id] = best
			used[best] = true
			queue.append(id)
	for id in cell:
		_pos[id] = _px(cell[id])


func _weigh(id: int, w: Dictionary) -> float:
	var kids: Array = up.children_of(id)
	var leaves := 0.0
	var size := 1.0
	for k in kids:
		leaves += _weigh(int(k["id"]), w)
	if kids.is_empty():
		leaves = 1.0
	w[id] = leaves
	return leaves


func _place(id: int, depth: int, a0: float, a1: float, w: Dictionary, out: Dictionary) -> void:
	var mid := (a0 + a1) * 0.5 - PI / 2.0
	out[id] = Vector2(cos(mid), sin(mid)) * depth * RING
	var kids: Array = up.children_of(id)
	kids.sort_custom(func(a, b): return a["costo"] < b["costo"])
	var tot := 0.0
	for k in kids:
		tot += float(w[int(k["id"])])
	var a := a0
	for k in kids:
		var span := (a1 - a0) * float(w[int(k["id"])]) / tot
		_place(int(k["id"]), depth + 1, a, a + span, w, out)
		a += span


static func _cell_of(p: Vector2) -> Vector2i:
	var q := (sqrt(3.0) / 3.0 * p.x - p.y / 3.0) / CELL
	var r := (2.0 / 3.0 * p.y) / CELL
	var x := q
	var z := r
	var y := -x - z
	var rx := roundf(x)
	var ry := roundf(y)
	var rz := roundf(z)
	var dx := absf(rx - x)
	var dy := absf(ry - y)
	var dz := absf(rz - z)
	if dx > dy and dx > dz:
		rx = -ry - rz
	elif dy > dz:
		ry = -rx - rz
	else:
		rz = -rx - ry
	return Vector2i(int(rx), int(rz))


static func _free_near(c: Vector2i, p: Vector2, used: Dictionary) -> Vector2i:
	if not used.has(c):
		return c
	for d in range(1, 12):
		var best := Vector2i.ZERO
		var best_d := INF
		for q in range(-d, d + 1):
			for r in range(maxi(-d, -q - d), mini(d, -q + d) + 1):
				var cc := c + Vector2i(q, r)
				if used.has(cc) or _hex_dist(cc, c) != d:
					continue
				var dd := _px(cc).distance_to(p)
				if dd < best_d:
					best_d = dd
					best = cc
		if best_d < INF:
			return best
	return c

# ------------------------------------------------------------------ ficha de información
func _build_info() -> void:
	_info = PanelContainer.new()
	_info.add_theme_stylebox_override("panel", UI.shadowed(UI.box(Color(1.0, 0.95, 0.8), Color(0.36, 0.2, 0.12), 3, 12, Vector2(14, 10)), 6, Vector2(0, 4)))
	_info.mouse_filter = Control.MOUSE_FILTER_STOP
	_info.custom_minimum_size = Vector2(420, 0)
	add_child(_info)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	_info.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	_info_name = UI.label("", 19, UI.INK, UI.display())
	v.add_child(_info_name)
	_info_fx = UI.label("", 15, INK_SOFT)
	_info_fx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_fx.custom_minimum_size.x = 260
	v.add_child(_info_fx)
	_info_cost = UI.label("", 14, Color(0.62, 0.3, 0.05), UI.display())
	v.add_child(_info_cost)
	_info_btn = Button.new()
	_info_btn.custom_minimum_size = Vector2(130, 44)
	_info_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_info_btn.add_theme_font_size_override("font_size", 16)
	_info_btn.pressed.connect(func():
		if _info_id >= 0:
			buy_requested.emit(_info_id))
	h.add_child(_info_btn)


func _show_info(id: int) -> void:
	_info_id = id
	if id < 0:
		_info.visible = false
		return
	var n: Dictionary = up.get_node_data(id)
	var st: int = game.node_state(n)
	_info.visible = true
	_info_name.text = ("★ " if n["estrella"] else "") + T.t(str(n["nombre"]))
	_info_fx.text = T.t(str(n["efecto"]))
	var rama := T.t(str(n["rama"]))
	match st:
		OWNED:
			_info_cost.text = rama + "  ·  " + T.t("Comprada")
			_info_btn.visible = false
		BUY:
			_info_cost.text = rama
			_info_btn.visible = true
			_info_btn.disabled = false
			_info_btn.text = T.t("Comprar") + "\n" + game.cost_text(n)
		GOAL:
			_info_cost.text = rama
			_info_btn.visible = true
			_info_btn.disabled = true
			_info_btn.text = T.t("Termina el millón")
		_:
			_info_cost.text = rama
			_info_btn.visible = true
			_info_btn.disabled = true
			_info_btn.text = T.t("Faltan") + "\n" + game.cost_text(n)
	_info_btn.text = _info_btn.text.to_upper()  # Luckiest Guy: siempre en mayúsculas
	_info.reset_size()
	_info.position = Vector2(12, size.y - _info.size.y - 12)


# ------------------------------------------------------------------ qué se ve
func _visible_ids() -> Array:
	var out := []
	for n in up.nodes:
		var id: int = n["id"]
		if up.is_owned(id) or up.prereq_ok(n):
			out.append(id)
	return out


func refresh() -> void:
	var vis := _visible_ids()
	var keep := {}
	var fresh: Array = []
	for id in vis:
		keep[id] = true
		var n: Dictionary = up.get_node_data(id)
		var st: int = game.node_state(n)
		var hx: HexNode = _hex.get(id)
		if hx == null:
			hx = HexNode.new()
			hx.setup(self, n, colors[n["rama"]])
			_canvas.add_child(hx)
			_hex[id] = hx
		hx.position = _pos[id] - hx.size * 0.5
		hx.set_state(st, game.cost_text(n))
		if not _seen.has(id):
			_seen[id] = true
			fresh.append(hx)
	for id in _hex.keys():
		if not keep.has(id):
			(_hex[id] as Node).queue_free()
			_hex.erase(id)
	# las recién destapadas aparecen con un saltito (no la primera vez que abres la libreta)
	if _seen.size() > fresh.size():
		for k in fresh.size():
			var hx: HexNode = fresh[k]
			hx.pivot_offset = hx.size * 0.5
			hx.scale = Vector2.ZERO
			var tw := hx.create_tween()
			tw.tween_interval(0.06 * k)
			tw.tween_property(hx, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_canvas.queue_redraw()
	if _info_id >= 0 and _hex.has(_info_id):
		_show_info(_info_id)
	else:
		_show_info(-1)


## Encuadra todo lo que se ve del árbol (lo comprado y lo que se puede comprar).
func center_view() -> void:
	_need_center = true   # se hace en _process, cuando la libreta ya tiene su tamaño


func _do_center() -> void:
	var box := Rect2()
	var first := true
	for id in _hex:
		var p: Vector2 = _pos[id]
		if first:
			box = Rect2(p, Vector2.ZERO)
			first = false
		else:
			box = box.expand(p)
	box = box.grow(HR * 2.0)
	var avail := size - Vector2(40, 120)   # deja lugar a la ficha de abajo
	_zoom = clampf(minf(avail.x / maxf(box.size.x, 1.0), avail.y / maxf(box.size.y, 1.0)), ZOOM_MIN, 1.0)
	_canvas.scale = Vector2.ONE * _zoom
	_canvas.position = Vector2(size.x * 0.5, (size.y - 100.0) * 0.5) - box.get_center() * _zoom

func _draw_links() -> void:
	for id in _hex:
		var n: Dictionary = up.get_node_data(id)
		if n["requiere"] == "":
			continue
		var pid: int = up.by_name[n["requiere"]]["id"]
		if not _hex.has(pid):
			continue
		var a: Vector2 = _pos[pid]
		var b: Vector2 = _pos[id]
		var col: Color = colors[n["rama"]]
		if up.is_owned(id):
			_canvas.draw_line(a, b, UI.INK, 9.0, true)
			_canvas.draw_line(a, b, col, 5.0, true)
		else:
			_canvas.draw_dashed_line(a, b, Color(0.36, 0.2, 0.12, 0.7), 3.0, 8.0, true)


func _process(dt: float) -> void:
	_t += dt
	if _need_center and is_visible_in_tree() and size.x > 200.0 and size.y > 150.0:
		_need_center = false
		_do_center()
	if visible:
		for id in _hex:
			var hx: HexNode = _hex[id]
			if hx.state == BUY:
				hx.glow = 0.5 + 0.5 * sin(_t * 5.0 + float(id))
				hx.queue_redraw()


# ------------------------------------------------------------------ mover y acercar
func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(mb.position, 1.12)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(mb.position, 1.0 / 1.12)
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_drag = mb.pressed
			_dragged = 0.0
		accept_event()
	var mm := event as InputEventMouseMotion
	if mm != null and _drag:
		_canvas.position += mm.relative
		_dragged += mm.relative.length()
		accept_event()


func _zoom_at(p: Vector2, f: float) -> void:
	var z := clampf(_zoom * f, ZOOM_MIN, ZOOM_MAX)
	var local := (p - _canvas.position) / _zoom
	_zoom = z
	_canvas.scale = Vector2.ONE * z
	_canvas.position = p - local * z


## Con control: el árbol sigue al hexágono que tiene el foco.
func follow(hx: Control) -> void:
	var target := size * 0.5 - (hx.position + hx.size * 0.5) * _zoom
	var tw := create_tween()
	tw.tween_property(_canvas, "position", target, 0.18).set_trans(Tween.TRANS_SINE)


func _hex_pressed(id: int) -> void:
	if _dragged > 6.0:
		return   # fue un arrastre, no un click
	_show_info(id)
	if game.node_state(up.get_node_data(id)) == BUY:
		buy_requested.emit(id)


func focus_first() -> void:
	for id in _hex:
		var hx: HexNode = _hex[id]
		if hx.state == BUY:
			hx.grab_focus()
			return
	if _hex.has(0):
		(_hex[0] as Control).grab_focus()


# ------------------------------------------------------------------ un hexágono
class HexNode extends Control:
	const UI = preload("res://scripts/ui.gd")
	const OWNED := 0
	const BUY := 1
	const AchIcon = preload("res://scripts/ach_icon.gd")
	var tree: Control
	var id := 0
	var col := Color.WHITE
	var star := false
	var state := 0
	var glow := 0.0
	var _icon: Control
	var _cost: Label

	func setup(t: Control, n: Dictionary, c: Color) -> void:
		tree = t
		id = n["id"]
		col = c
		star = n["estrella"]
		var hr: float = tree.HR
		size = Vector2(hr * 2.0, hr * 2.0)
		custom_minimum_size = size
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_icon = AchIcon.branch(str(n["rama"]), int(hr * 0.95), UI.CREAM)
		_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_icon.position = size * 0.5 - Vector2(hr * 0.475, hr * 0.475)
		add_child(_icon)
		_cost = UI.label("", 13, UI.INK, UI.display(), 0)
		_cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_cost.position = Vector2(-20, size.y - 6)
		_cost.size = Vector2(size.x + 40, 18)
		add_child(_cost)
		mouse_entered.connect(func(): tree._show_info(id))
		focus_entered.connect(func():
			tree._show_info(id)
			tree.follow(self))

	func set_state(st: int, cost: String) -> void:
		state = st
		_cost.text = "" if st == OWNED else cost
		_cost.add_theme_color_override("font_color", Color(0.15, 0.45, 0.2) if st == BUY else Color(0.45, 0.36, 0.3))
		_icon.modulate = Color.WHITE if st == OWNED or st == BUY else Color(1, 1, 1, 0.55)
		queue_redraw()

	func _hex_pts(r: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		var c := size * 0.5
		for k in 6:
			var a := -PI / 2.0 + TAU * k / 6.0
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		return pts

	func _draw() -> void:
		var hr: float = tree.HR
		var fill: Color
		match state:
			OWNED:
				fill = col
			BUY:
				fill = col.lerp(Color(1.0, 0.95, 0.8), 0.25)
			_:
				fill = col.lerp(Color(0.85, 0.8, 0.72), 0.7)
		if state == BUY:
			draw_colored_polygon(_hex_pts(hr + 5.0 + glow * 3.0), Color(1.0, 0.82, 0.3, 0.35 + 0.4 * glow))
		if has_focus():
			draw_colored_polygon(_hex_pts(hr + 6.0), Color(1, 1, 1, 0.9))
		var outer := _hex_pts(hr)
		draw_colored_polygon(outer, UI.INK)
		draw_colored_polygon(_hex_pts(hr - 4.0), fill)
		if star:
			draw_polyline(_hex_pts(hr - 8.0) + PackedVector2Array([_hex_pts(hr - 8.0)[0]]), Color(1.0, 0.85, 0.35), 2.5, true)
		if state == OWNED:
			# palomita en la esquina
			var c := size * 0.5 + Vector2(hr * 0.5, hr * 0.45)
			draw_circle(c, 9.0, UI.INK)
			draw_circle(c, 7.0, Color(0.35, 0.8, 0.4))
			draw_polyline(PackedVector2Array([c + Vector2(-3.5, 0), c + Vector2(-1, 3), c + Vector2(4, -3)]), Color.WHITE, 2.0, true)

	func _has_point(p: Vector2) -> bool:
		return p.distance_to(size * 0.5) <= tree.HR

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				tree._drag = true
				tree._dragged = 0.0
			else:
				tree._drag = false
				tree._hex_pressed(id)
			accept_event()
			return
		var mm := event as InputEventMouseMotion
		if mm != null and tree._drag:
			tree._canvas.position += mm.relative
			tree._dragged += mm.relative.length()
			accept_event()
			return
		if event.is_action_pressed("ui_accept"):
			tree._hex_pressed(id)
			accept_event()
