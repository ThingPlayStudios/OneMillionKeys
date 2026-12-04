extends Control
## Panel de mejoras (Tab): "La libreta de Mateo". Una hoja de papel con pestañas de colores
## por rama y tarjetas en dos columnas: primero lo que puedes comprar, al final lo comprado.

signal buy_requested(id: int)

const UI = preload("res://scripts/ui.gd")
const T = preload("res://scripts/i18n.gd")

enum { OWNED, BUY, POOR, REQ, ZONE, GOAL }

const BRANCH_COLORS = {
	"Fundamentos": Color(0.85, 0.62, 0.25), "Manos": Color(0.9, 0.45, 0.17), "Carga": Color(0.55, 0.43, 0.85),
	"Imanes": Color(0.86, 0.24, 0.3), "Tableros": Color(0.15, 0.62, 0.64), "Llaves vivas": Color(0.3, 0.52, 0.85),
	"Oficio": Color(0.2, 0.68, 0.5), "Árbol": Color(0.85, 0.62, 0.25), "Logros": Color(0.95, 0.75, 0.25), "Números": Color(0.62, 0.55, 0.48), "Recuerdos": Color(0.35, 0.8, 0.75),
}
const BRANCH_DESC = {
	"Fundamentos": "Lo básico del oficio: mejores manos, mejor paga.",
	"Manos": "Agarrar más llaves por clic, y más rápido.",
	"Carga": "Cuántas llaves aguantas en el llavero.",
	"Imanes": "Imanes que jalan llaves solas hacia los tableros.",
	"Tableros": "Tableros que pagan más y se llenan solos.",
	"Llaves vivas": "Llaves con patitas, ratones, carretillas y máquinas.",
	"Oficio": "Se paga con Recuerdos. Lo que Mateo te quiso enseñar.",
	"Árbol": "Compra una mejora y se abren las que salen de ella. Arrastra para moverte, rueda para acercar.",
	"Logros": "Lo que llevas hecho en la trastienda.",
	"Números": "Las cuentas de la trastienda, en la letra apretada de Mateo.",
	"Recuerdos": "Las notas de Mateo y lo que encontraste en los baúles. Para releer con calma.",
}
const INK_SOFT := Color(0.3, 0.22, 0.2)
const ARBOL := "Árbol"
const LOGROS := "Logros"
const HexTree = preload("res://scripts/hex_tree.gd")
const NUMEROS := "Números"
const RECUERDOS := "Recuerdos"
const Zones = preload("res://scripts/zones.gd")
const Achievements = preload("res://scripts/achievements.gd")
const AchIcon = preload("res://scripts/ach_icon.gd")

var game  # main.gd: node_state(n), cost_text(n), stats_text()
var up    # upgrades.gd
var branch := ARBOL
var _tree: HexTree
var _center_tree := true
var _rows: GridContainer
var _after: VBoxContainer
var _stats: Label
var _desc: Label
var _tabs: HFlowContainer
var _tabs_hint: Label
var _close: Button
var _scroll: ScrollContainer
var _book: PanelContainer
var _buy_all: Button


func build(game_ref, up_ref) -> void:
	game = game_ref
	up = up_ref
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UI.theme(17)

	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.03, 0.04, 0.78)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var outer := MarginContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		outer.add_theme_constant_override("margin_" + side, 56)
	for side in ["top", "bottom"]:
		outer.add_theme_constant_override("margin_" + side, 28)
	add_child(outer)

	# La libreta: papel crema con borde de cuero
	# papel cuadriculado de puntos (dirección «Libreta»), con el borde de cuero de siempre
	var paper := UI.shadowed(UI.box(UI.PAPER, Color(0.36, 0.2, 0.12), 8, 18, Vector2(30, 20)), 18, Vector2(0, 10))
	var book := UI.LinedPaper.new(Vector2(30, 20), paper)
	book.dots = true
	book.margin_x = 0.0
	book.tapes = [[0.12, -5.0], [0.88, 4.0]]
	book.mouse_filter = Control.MOUSE_FILTER_PASS
	_book = book
	outer.add_child(_book)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_book.add_child(v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	v.add_child(head)
	var title := UI.label(T.t("LA LIBRETA DE MATEO"), 38, UI.INK, UI.display())
	head.add_child(title)
	var sub := UI.label(T.t("mejoras"), 22, Color(0.7, 0.3, 0.18), UI.display())
	sub.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(sub)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	_tabs_hint = UI.label(T.t("Q / E  pestañas"), 15, INK_SOFT, UI.display())
	_tabs_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_tabs_hint)
	var close := Button.new()
	_close = close
	close.text = "✕  TAB"
	close.pressed.connect(func(): game.call("_toggle_panel") if game.has_method("_toggle_panel") else hide())
	head.add_child(close)

	_stats = UI.label("", 16, INK_SOFT)
	_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_stats)
	var rule := ColorRect.new()
	rule.color = Color(0.36, 0.2, 0.12, 0.35)
	rule.custom_minimum_size.y = 2
	v.add_child(rule)

	_tabs = HFlowContainer.new()
	_tabs.add_theme_constant_override("h_separation", 8)
	_tabs.add_theme_constant_override("v_separation", 8)
	v.add_child(_tabs)
	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 12)
	v.add_child(drow)
	_desc = UI.label("", 17, INK_SOFT)
	_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_desc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	drow.add_child(_desc)
	# Comprar de un jalón todo lo que alcance en esta rama (lo más barato primero).
	_buy_all = Button.new()
	_buy_all.add_theme_font_size_override("font_size", 15)
	_buy_all.tooltip_text = T.t("Compra en esta rama lo más barato primero, hasta que no alcance el dinero.")
	_buy_all.pressed.connect(func():
		if game.has_method("buy_all_in"):
			game.buy_all_in("" if branch == ARBOL else branch))
	drow.add_child(_buy_all)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	v.add_child(_scroll)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 10)
	_scroll.add_child(inner)
	_rows = GridContainer.new()
	_rows.columns = 2
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("h_separation", 12)
	_rows.add_theme_constant_override("v_separation", 10)
	inner.add_child(_rows)
	_after = VBoxContainer.new()
	inner.add_child(_after)

	# El árbol de hexágonos (pestaña Árbol)
	HexTree.colors = BRANCH_COLORS
	_tree = HexTree.new()
	_tree.build(game, up)
	_tree.buy_requested.connect(func(id: int): buy_requested.emit(id))
	v.add_child(_tree)
	visibility_changed.connect(func(): _center_tree = true)


func refresh() -> void:
	_stats.text = game.stats_text()
	for c in _tabs.get_children():
		c.queue_free()
	_tabs.add_child(_tab(ARBOL))
	_tabs.add_child(_tab(LOGROS))
	_tabs.add_child(_tab(RECUERDOS))
	_tabs.add_child(_tab(NUMEROS))
	_focus_first.call_deferred()
	_desc.text = T.t(BRANCH_DESC.get(branch, ""))
	var nb := 0
	if game.has_method("buyable_in") and branch == ARBOL:
		nb = game.buyable_in("").size()
	_buy_all.visible = nb >= 2
	_buy_all.text = (T.t("Comprar lo que alcance (%d)") % nb + ("  ·  X" if _pad() else "  ·  B")).to_upper()

	for c in _rows.get_children():
		c.queue_free()
	for c in _after.get_children():
		c.queue_free()
	_tree.visible = branch == ARBOL
	_scroll.visible = branch != ARBOL
	if branch == ARBOL:
		_tree.refresh()
		if _center_tree:
			_center_tree = false
			_tree.center_view.call_deferred()
		return
	if branch == LOGROS:
		_fill_achievements()
		return
	if branch == NUMEROS:
		_fill_numbers()
		return
	if branch == RECUERDOS:
		_fill_memories()
		return
	var items: Array = up.in_branch(branch)
	var groups := {BUY: [], POOR: [], REQ: [], ZONE: [], GOAL: [], OWNED: []}
	for n in items:
		groups[game.node_state(n)].append(n)
	var shown := 0
	for st in [BUY, POOR, GOAL, REQ, ZONE]:
		for n in groups[st]:
			if st == ZONE and int(n["zona"]) > game.unlocked_zones() + 1:
				continue
			if shown >= 40:
				break
			_rows.add_child(_card(n, st))
			shown += 1
	var owned_n: int = groups[OWNED].size()
	if owned_n > 0:
		var names := PackedStringArray()
		for n in groups[OWNED].slice(-8):
			names.append(T.t(n["nombre"]))
		var l := UI.label(T.t("✓ %d compradas en esta rama — últimas: %s") % [owned_n, ", ".join(names)], 16, Color(0.2, 0.45, 0.25))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_after.add_child(l)
	if shown == 0 and owned_n == 0:
		_after.add_child(UI.label(T.t("Esta rama llega con una entrega más adelante."), 18, INK_SOFT))


func _fill_achievements() -> void:
	var got: Array = game.gs.achievements
	for a in Achievements.LIST:
		var has := got.has(a["id"])
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := UI.box(Color(1.0, 0.93, 0.74) if has else Color(0.88, 0.84, 0.76), UI.GOLD.darkened(0.3) if has else Color(0.72, 0.66, 0.58), 3, 12, Vector2(12, 8))
		p.add_theme_stylebox_override("panel", sb)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		p.add_child(h)
		var ic := AchIcon.make(str(a["id"]), 52, not has)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(ic)
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 0)
		h.add_child(tv)
		tv.add_child(UI.label(T.t(str(a["name"])), 19, UI.INK if has else Color(0.45, 0.4, 0.36), UI.display()))
		tv.add_child(UI.label(T.t(str(a["desc"])), 15, INK_SOFT))
		_rows.add_child(p)


## Con control (gamepad) el foco va a la primera mejora que se puede comprar.
func _focus_first() -> void:
	if Input.get_connected_joypads().is_empty() or not visible:
		return
	if branch == ARBOL:
		_tree.focus_first()
		return
	for b in _rows.find_children("*", "Button", true, false):
		if not (b as Button).disabled:
			(b as Button).grab_focus()
			return
	if _tabs.get_child_count() > 0:
		(_tabs.get_child(0) as Button).grab_focus()


func _fill_numbers() -> void:
	var gs = game.gs
	var rows := [
		["Llaves ordenadas", game.fmt(gs.total_sorted()), "de 1,000,000"],
		["Tiempo en la trastienda", game._fmt_time(gs.play_time), "jugando"],
		["Máquinas", "%s /min" % game.fmt(int(game.auto_rate())), "llaves que se ordenan solas"],
		["Ordenadas sin ti", game.fmt(gs.stat("offline")), "mientras no estabas"],
		["Mejor racha", "x%d" % gs.stat("best_combo"), "llaves seguidas sin parar"],
		["Tableros llenos", game.fmt(gs.stat("boards")), "colgados hasta el último clavo"],
		["Mejoras", "%d" % game.up.owned.size(), "apuntadas en la libreta"],
		["Recuerdos", "%d" % gs.recuerdos, T.t("baúles abiertos: %d") % gs.chest_note_idx],
		["Equivocaciones", game.fmt(gs.stat("wrong")), "llaves en el tablero que no era"],
		["Caricias a Candado", game.fmt(gs.stat("pets")), "y ni una mordida"],
		["Regalos de Candado", game.fmt(gs.stat("gifts")), "llaves perdidas que te trajo"],
		["Pedidos entregados", game.fmt(gs.stat("orders")), "vecinos que se fueron contentos"],
		["Truenos", game.fmt(gs.stat("thunder")), "contados desde que llegaste"],
		["Radio apagada", game.fmt(gs.stat("radio_off")), "veces que callaste el bolero"],
	]
	for r in rows:
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_theme_stylebox_override("panel", UI.box(Color(1.0, 0.95, 0.8), Color(0.75, 0.68, 0.58), 2, 10, Vector2(14, 8)))
		var h := HBoxContainer.new()
		p.add_child(h)
		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_theme_constant_override("separation", 0)
		h.add_child(tv)
		tv.add_child(UI.label(T.t(str(r[0])), 17, UI.INK, UI.display()))
		tv.add_child(UI.label(T.t(str(r[2])), 14, INK_SOFT))
		var big := UI.label(str(r[1]), 26, Color(0.62, 0.3, 0.05), UI.display())
		big.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(big)
		_rows.add_child(p)


func _tab(b: String) -> Button:
	var bt := Button.new()
	var buyable := 0
	var col: Color = BRANCH_COLORS[b]
	if b == NUMEROS:
		bt.text = T.t("Números")
	elif b == RECUERDOS:
		bt.text = T.t("Recuerdos")
	elif b == ARBOL:
		for n in up.nodes:
			if game.node_state(n) == BUY:
				buyable += 1
		bt.text = T.t("Árbol de mejoras") + "  %d/%d" % [up.owned.size(), up.nodes.size()]
	elif b == LOGROS:
		bt.text = T.t("Logros") + "  %d/%d" % [game.gs.achievements.size(), Achievements.LIST.size()]
	else:
		for n in up.in_branch(b):
			if game.node_state(n) == BUY:
				buyable += 1
		bt.text = "%s  %d/%d" % [T.t(b), up.owned_in_branch(b), up.in_branch(b).size()]
	# dibujito de la rama a la izquierda del texto
	var ic := AchIcon.branch("Fundamentos" if b == ARBOL else b, 20, UI.CREAM)
	ic.position = Vector2(9, 6)
	bt.add_child(ic)
	if buyable > 0:
		bt.text += "  ●%d" % buyable
	bt.text = bt.text.to_upper()  # Luckiest Guy: siempre en mayúsculas
	var sel := b == branch
	var sb := UI.box(col if sel else col.lerp(UI.PAPER, 0.55), UI.INK if sel else col.darkened(0.3), 3, 10, Vector2(12, 5))
	sb.content_margin_left = 34
	if sel:
		UI.shadowed(sb, 4, Vector2(0, 3))
	var hov := sb.duplicate()
	hov.bg_color = col.lightened(0.15)
	for s in ["normal", "focus"]:
		bt.add_theme_stylebox_override(s, sb)
	for s in ["hover", "pressed", "hover_pressed"]:
		bt.add_theme_stylebox_override(s, hov)
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		bt.add_theme_color_override(s, UI.INK)
	bt.add_theme_font_size_override("font_size", 16)
	bt.pressed.connect(_set_branch.bind(b))
	return bt


func _pad() -> bool:
	return game != null and game.has_method("_pad") and game.call("_pad")


func _process(_dt: float) -> void:
	if visible and _tabs_hint:
		_tabs_hint.text = T.t("LB / RB  pestañas") if _pad() else T.t("Q / E  pestañas")
		_close.text = "✕  B" if _pad() else "✕  TAB"


## LB/RB en el control (o Q/E en el teclado) pasan de pestaña.
func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	var step := 0
	if event is InputEventJoypadButton:
		if event.button_index == JOY_BUTTON_LEFT_SHOULDER: step = -1
		elif event.button_index == JOY_BUTTON_RIGHT_SHOULDER: step = 1
		elif event.button_index == JOY_BUTTON_X and _buy_all.visible:
			_buy_all.emit_signal("pressed")
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventKey:
		if event.physical_keycode == KEY_Q: step = -1
		elif event.physical_keycode == KEY_E: step = 1
		elif event.physical_keycode == KEY_B and _buy_all.visible:
			_buy_all.emit_signal("pressed")
			get_viewport().set_input_as_handled()
			return
	if step == 0:
		return
	var order: Array = [ARBOL, LOGROS, RECUERDOS, NUMEROS]
	var i := order.find(branch)
	_set_branch(order[(i + step + order.size()) % order.size()])
	get_viewport().set_input_as_handled()


func _set_branch(b: String) -> void:
	if b != branch and game.get("sfx") != null:
		game.sfx.play("page", randf_range(0.95, 1.2), -6.0)
	branch = b
	refresh()
	_scroll.scroll_vertical = 0


func _card(n: Dictionary, st: int) -> Control:
	var col: Color = BRANCH_COLORS[n["rama"]]
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bgc := Color(1.0, 0.93, 0.74) if st == BUY else Color(0.93, 0.88, 0.76)
	var sb := UI.box(bgc, col.darkened(0.15) if st == BUY else Color(0.75, 0.68, 0.58), 3, 12, Vector2(12, 8))
	if st == BUY:
		UI.shadowed(sb, 5, Vector2(0, 3))
	p.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)

	# Sello redondo con el ícono de la rama
	var seal := PanelContainer.new()
	var ss := UI.box(col if st != ZONE and st != REQ else col.lerp(Color(0.6, 0.6, 0.6), 0.6), UI.INK, 3, 26, Vector2(0, 0))
	seal.add_theme_stylebox_override("panel", ss)
	seal.custom_minimum_size = Vector2(52, 52)
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ic := AchIcon.branch(str(n["rama"]), 34, UI.CREAM)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seal.add_child(ic)
	h.add_child(seal)

	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 0)
	h.add_child(tv)
	var nl := UI.label(("★ " if n["estrella"] else "") + T.t(str(n["nombre"])), 19, Color(0.62, 0.3, 0.05) if n["estrella"] else UI.INK, UI.display())
	tv.add_child(nl)
	var el := UI.label(T.t(str(n["efecto"])), 15, INK_SOFT)
	el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv.add_child(el)
	var zl := UI.label(T.t("Entrega %d") % int(n["zona"]), 12, col.darkened(0.25), UI.display())
	tv.add_child(zl)

	var b := Button.new()
	b.custom_minimum_size = Vector2(150, 44)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 16)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	match st:
		BUY:
			b.text = T.t("Comprar") + "\n" + game.cost_text(n)
			b.pressed.connect(func(): buy_requested.emit(int(n["id"])))
		POOR:
			b.text = T.t("Faltan") + "\n" + game.cost_text(n)
			b.disabled = true
		REQ:
			b.text = T.t("Antes: ") + T.t(str(n["requiere"]))
			b.disabled = true
		ZONE:
			b.text = T.t("Llega en la\nentrega %d") % int(n["zona"])
			b.disabled = true
		GOAL:
			b.text = T.t("Termina las\nentregas 1–5")
			b.disabled = true
	b.text = b.text.to_upper()
	b.custom_minimum_size.x = 150
	b.clip_text = st == REQ
	h.add_child(b)
	return p


## Las notas de Mateo (una por entrega) y lo que había en cada baúl, en papelitos para releer.
func _fill_memories() -> void:
	var gs = game.gs
	_after.add_theme_constant_override("separation", 10)
	_after.add_child(UI.label(T.t("NOTAS DE MATEO"), 20, Color(0.62, 0.16, 0.12), UI.display()))
	for z in Zones.ZONE_NOTES.size():
		if z > 0 and not gs.zones_done[z - 1]:
			break
		_after.add_child(_memo(T.t(str(Zones.ZONES[z]["name"])).to_upper(), T.quote(T.t(Zones.ZONE_NOTES[z])) + "  —M.", z % 2 == 0))
	if gs.finished:
		_after.add_child(_memo(T.t("LA PUERTA DEL FONDO"), T.t(Zones.ENDING), true))
	_after.add_child(UI.label(T.t("LO QUE HABÍA EN LOS BAÚLES"), 20, Color(0.62, 0.16, 0.12), UI.display()))
	var n := mini(gs.chest_note_idx, Zones.CHEST_NOTES.size())
	if n == 0:
		_after.add_child(UI.label(T.t("Todavía no abres ningún baúl. Busca las llaves misteriosas (verdes) en la montaña."), 17, INK_SOFT))
	for i in n:
		_after.add_child(_memo("◆ %d" % (i + 1), T.t(Zones.CHEST_NOTES[i]), i % 2 == 1))


func _memo(head: String, body: String, tilt_left: bool) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.shadowed(UI.box(Color(1.0, 0.98, 0.88), Color(0.75, 0.68, 0.58), 2, 6, Vector2(18, 10)), 5, Vector2(2, 4)))
	p.rotation = deg_to_rad(-0.4 if tilt_left else 0.4)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	v.add_child(UI.label(head, 15, Color(0.45, 0.3, 0.15), UI.display()))
	var b := UI.label(body, 17, Color(0.2, 0.15, 0.08), UI.body())
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(b)
	return p
