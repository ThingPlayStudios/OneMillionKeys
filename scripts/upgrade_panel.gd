extends Control
## Panel de mejoras (Tab). Lista por rama: primero lo que puedes comprar, al final lo comprado.

signal buy_requested(id: int)

const UI = preload("res://scripts/ui.gd")

enum { OWNED, BUY, POOR, REQ, ZONE, GOAL }

const BRANCH_COLORS = {
	"Fundamentos": Color(0.85, 0.65, 0.3), "Manos": Color(0.85, 0.44, 0.17), "Carga": Color(0.55, 0.43, 0.85),
	"Imanes": Color(0.86, 0.24, 0.3), "Tableros": Color(0.15, 0.62, 0.64), "Llaves vivas": Color(0.3, 0.52, 0.85),
	"Oficio": Color(0.2, 0.72, 0.55),
}

var game  # main.gd: node_state(n), cost_text(n), stats_text()
var up    # upgrades.gd
var branch := "Fundamentos"
var _rows: VBoxContainer
var _stats: Label
var _tabs: HFlowContainer
var _scroll: ScrollContainer


func build(game_ref, up_ref) -> void:
	game = game_ref
	up = up_ref
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = _make_theme()

	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.05, 0.06, 0.93)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 36)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	m.add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)
	var title := Label.new()
	title.text = "MEJORAS"
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_font_override("font", UI.display())
	title.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	head.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var hint := Label.new()
	hint.text = "Tab o Esc para cerrar"
	hint.modulate = Color(1, 1, 1, 0.6)
	head.add_child(hint)

	_stats = Label.new()
	_stats.add_theme_color_override("font_color", Color(0.8, 0.95, 0.85))
	v.add_child(_stats)

	_tabs = HFlowContainer.new()
	_tabs.add_theme_constant_override("h_separation", 6)
	_tabs.add_theme_constant_override("v_separation", 6)
	v.add_child(_tabs)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	_scroll.add_child(_rows)


func refresh() -> void:
	_stats.text = game.stats_text()
	for c in _tabs.get_children():
		c.queue_free()
	for b in up.BRANCHES:
		var bt := Button.new()
		var buyable := 0
		for n in up.in_branch(b):
			if game.node_state(n) == BUY:
				buyable += 1
		bt.text = "%s  %d/%d%s" % [b, up.owned_in_branch(b), up.in_branch(b).size(), ("  •%d" % buyable) if buyable > 0 else ""]
		bt.toggle_mode = true
		bt.button_pressed = b == branch
		bt.add_theme_color_override("font_color", BRANCH_COLORS[b].lightened(0.3))
		bt.pressed.connect(_set_branch.bind(b))
		_tabs.add_child(bt)

	for c in _rows.get_children():
		c.queue_free()
	var items: Array = up.in_branch(branch)
	var groups := {BUY: [], POOR: [], REQ: [], ZONE: [], GOAL: [], OWNED: []}
	for n in items:
		groups[game.node_state(n)].append(n)
	var shown := 0
	for st in [BUY, POOR, GOAL, REQ, ZONE]:
		for n in groups[st]:
			if st == ZONE and int(n["zona"]) > game.unlocked_zones() + 1:
				continue
			if shown >= 60:
				break
			_rows.add_child(_row(n, st))
			shown += 1
	var owned_n: int = groups[OWNED].size()
	if owned_n > 0:
		var l := Label.new()
		var names := PackedStringArray()
		for n in groups[OWNED].slice(-8):
			names.append(n["nombre"])
		l.text = "✓ %d compradas en esta rama%s" % [owned_n, (" — últimas: " + ", ".join(names)) if names.size() > 0 else ""]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.modulate = Color(0.7, 1.0, 0.75, 0.8)
		_rows.add_child(l)
	if shown == 0 and owned_n == 0:
		var l2 := Label.new()
		l2.text = "Esta rama se abre en una zona más adelante."
		_rows.add_child(l2)


func _set_branch(b: String) -> void:
	branch = b
	refresh()
	_scroll.scroll_vertical = 0


func _row(n: Dictionary, st: int) -> Control:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.2, 0.14, 0.22) if st != BUY else Color(0.3, 0.2, 0.12)
	sb.border_color = BRANCH_COLORS[n["rama"]] if st == BUY else Color(0.3, 0.25, 0.35)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 14
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)

	var zl := Label.new()
	zl.text = "Z%d" % int(n["zona"])
	zl.custom_minimum_size.x = 34
	zl.add_theme_color_override("font_color", BRANCH_COLORS[n["rama"]])
	h.add_child(zl)
	var nl := Label.new()
	nl.text = ("★ " if n["estrella"] else "") + str(n["nombre"])
	nl.custom_minimum_size.x = 300
	nl.add_theme_font_override("font", UI.display())
	nl.add_theme_color_override("font_color", Color(1, 0.86, 0.45) if n["estrella"] else Color(1, 1, 1))
	h.add_child(nl)
	var el := Label.new()
	el.text = n["efecto"]
	el.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	el.modulate = Color(1, 1, 1, 0.8)
	h.add_child(el)
	var b := Button.new()
	b.custom_minimum_size = Vector2(230, 40)
	match st:
		BUY:
			b.text = "Comprar · " + game.cost_text(n)
			b.pressed.connect(func(): buy_requested.emit(int(n["id"])))
		POOR:
			b.text = game.cost_text(n)
			b.disabled = true
		REQ:
			b.text = "Requiere: " + str(n["requiere"])
			b.disabled = true
			b.clip_text = true
		ZONE:
			b.text = "Se abre en la Zona %d" % int(n["zona"])
			b.disabled = true
		GOAL:
			b.text = "Termina las zonas 1–5"
			b.disabled = true
	h.add_child(b)
	return p


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = UI.body()
	t.default_font_size = 18
	t.set_font("font", "Button", UI.display())
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.55, 0.33, 0.17)
	normal.border_color = Color(0.14, 0.08, 0.12)
	normal.set_border_width_all(3)
	normal.set_corner_radius_all(10)
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6
	var hover := normal.duplicate()
	hover.bg_color = Color(0.95, 0.68, 0.22)
	var pressed := normal.duplicate()
	pressed.bg_color = Color(0.98, 0.78, 0.3)
	var disabled := normal.duplicate()
	disabled.bg_color = Color(0.25, 0.2, 0.24)
	disabled.border_color = Color(0.18, 0.14, 0.2)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", Color(1, 0.95, 0.85))
	t.set_color("font_hover_color", "Button", Color(0.14, 0.08, 0.12))
	t.set_color("font_pressed_color", "Button", Color(0.14, 0.08, 0.12))
	t.set_color("font_hover_pressed_color", "Button", Color(0.14, 0.08, 0.12))
	t.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.45))
	return t
