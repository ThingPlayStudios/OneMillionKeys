extends PanelContainer
## Menú de pruebas (F9): adelantar la partida para revisar cosas sin jugar horas.
## Va adjunto a un PanelContainer que main.gd crea dentro de $Hud.
## Se quita al publicar: basta con poner ENABLED en false.

const ENABLED := true
const UI = preload("res://scripts/ui.gd")
const Zones = preload("res://scripts/zones.gd")

var game: Node   # main.gd


func build(g: Node) -> void:
	game = g
	theme = UI.theme(15)
	add_theme_stylebox_override("panel", UI.shadowed(UI.box(Color(0.08, 0.06, 0.10, 0.96), UI.GOLD, 3, 14, Vector2(18, 14))))
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	v.add_child(UI.label("MENÚ DE PRUEBAS · F9", 22, UI.GOLD, UI.display(), 4))
	v.add_child(UI.label("Solo para desarrollo: se quita al publicar el juego.", 13, UI.CREAM, UI.body()))
	_section(v, "Dinero y recuerdos", [
		["+$1,000", func(): _money(1000.0)],
		["+$100,000", func(): _money(100000.0)],
		["+$10,000,000", func(): _money(10000000.0)],
		["+10 Recuerdos", func(): game.gs.recuerdos += 10; _done("+10 Recuerdos")],
	])
	_section(v, "Ordenar llaves al instante", [
		["+1,000", func(): _sort(1000)],
		["+10,000", func(): _sort(10000)],
		["+100,000", func(): _sort(100000)],
		["Dejar 100", func(): _sort(game.remaining_total() - 100)],
	])
	_section(v, "Mejoras", [
		["Comprar todas", _buy_all],
		["Comprar 25 baratas", func(): _buy_cheap(25)],
		["Quitar todas", _reset_upgrades],
	])
	_section(v, "Eventos", [
		["Baúl (llave verde)", _mystery],
		["Pedido de vecino", func(): game._new_order(); _done("Pedido nuevo")],
		["Tormenta", func(): game.world.lightning(game); _done("Trueno")],
		["Regalo de Candado", func(): game._gift_t = 0.0; _done("Candado va por una llave")],
		["Ir al final", func(): toggle(); game._finish_game()],
	])
	var close := Button.new()
	close.text = "Cerrar (F9)"
	close.pressed.connect(toggle)
	v.add_child(close)
	visible = false


func _section(v: VBoxContainer, title: String, items: Array) -> void:
	v.add_child(UI.label(title.to_upper(), 14, UI.TEAL, UI.display(), 3))
	var row := GridContainer.new()
	row.columns = 4
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	v.add_child(row)
	for it in items:
		var b := Button.new()
		b.text = it[0]
		b.custom_minimum_size = Vector2(150, 34)
		b.pressed.connect(it[1])
		row.add_child(b)


func toggle() -> void:
	visible = not visible
	if visible:
		reset_size()
		var vs := get_viewport().get_visible_rect().size
		position = (vs - size) / 2.0
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not game.panel.visible and not game.paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _done(msg: String) -> void:
	game._toast("(pruebas) " + msg)
	game._update_hud()
	if game.panel.visible:
		game.panel.refresh()


func _money(v: float) -> void:
	game.gs.money += v
	_done("+$" + game.fmt(int(v)))


func _sort(n: int) -> void:
	n = mini(n, game.remaining_total())
	if n <= 0:
		_done("No quedan llaves")
		return
	var did: int = game._auto_sort(n, 0.0)
	_done("Se ordenaron %s llaves" % game.fmt(did))


func _buy_all() -> void:
	var k := 0
	for n in game.up.nodes:
		var id := int(n["id"])
		if n["tipo"] != "goal" and not game.up.is_owned(id):
			game.up.owned[id] = true
			game.gs.owned.append(id)
			k += 1
	game._recalc()
	_done("Compradas %d mejoras" % k)


func _buy_cheap(count: int) -> void:
	var k := 0
	for i in count:
		var best: Dictionary = {}
		for n in game.up.nodes:
			if n["tipo"] == "goal" or game.up.is_owned(int(n["id"])) or not game.up.prereq_ok(n):
				continue
			if best.is_empty() or float(n["costo"]) < float(best["costo"]):
				best = n
		if best.is_empty():
			break
		game.up.owned[int(best["id"])] = true
		game.gs.owned.append(int(best["id"]))
		k += 1
	game._recalc()
	_done("Compradas %d mejoras" % k)


func _reset_upgrades() -> void:
	game.up.owned.clear()
	game.up.owned[0] = true
	game.gs.owned = [0]
	game._recalc()
	_done("Sin mejoras")


func _mystery() -> void:
	game.gs.pending_mystery.append(game._tramo())
	game.pile.set_mystery(true)
	_done("Hay una llave verde en la montaña")
