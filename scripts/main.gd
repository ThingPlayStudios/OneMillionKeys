extends Node3D
## El juego: la trastienda de la cerrajería de Don Mateo, 6 naves que por dentro son
## muchísimo más grandes que por fuera.
## Agarras llaves de la montaña, las cuelgas en el tablero de su tipo, compras mejoras
## y las máquinas terminan ordenando el millón.

const KF = preload("res://scripts/key_factory.gd")
const Pile = preload("res://scripts/pile.gd")
const Board = preload("res://scripts/board.gd")
const Player = preload("res://scripts/player.gd")
const Zones = preload("res://scripts/zones.gd")
const Upgrades = preload("res://scripts/upgrades.gd")
const GameState = preload("res://scripts/game_state.gd")
const Sfx = preload("res://scripts/sfx.gd")
const UpgradePanel = preload("res://scripts/upgrade_panel.gd")
const World = preload("res://scripts/world.gd")
const UI = preload("res://scripts/ui.gd")
const Machines = preload("res://scripts/machines.gd")

const COMBO_TIMEOUT := 6.0
const COMBO_FULL := 25.0
const BASE_SPEED := 4.2
const MAX_COSMETIC := 40

var gs: GameState
var up: Upgrades
var st: Dictionary = {}
var piles: Array[Pile] = []
var boards: Array = []          # [zona] -> Array[Board], en el orden de Zones.types(zona)
var world: World
var machines: Machines
var zone_front: Array[float] = []
var zone_back: Array[float] = []
var player: Player
var sfx: Sfx
var panel: UpgradePanel
var rng := RandomNumberGenerator.new()

var hand: Array[Vector2i] = []  # x = tipo (o MYSTERY), y = zona de origen
var taken: Array[int] = [0, 0, 0, 0, 0, 0]  # llaves fuera de la montaña (mano o en el aire)
var combo := 0
var last_hang := -99.0
var grab_cd := 0.0
var grab_frac := 0.0
var auto_frac := 0.0
var cosmetic := 0
var cosmetic_t := 0.0
var save_t := 0.0
var hud_t := 0.0
var started := false
var paused := false
var ending := false
var selftest := false
var no_save := false


func _ready() -> void:
	rng.randomize()
	selftest = OS.get_cmdline_user_args().has("--selftest")
	no_save = selftest
	up = Upgrades.new()
	up.load_data()
	var loaded = null
	if not GameState.start_new and not selftest:
		loaded = GameState.load_saved()
	GameState.start_new = false
	gs = loaded if loaded != null else GameState.new()
	if gs.owned.is_empty():
		gs.owned.append(0)  # "Primer día" es gratis
	for id in gs.owned:
		up.owned[int(id)] = true

	sfx = Sfx.new()
	add_child(sfx)
	_build_world()
	player = Player.new()
	add_child(player)
	_build_hud()
	panel = UpgradePanel.new()
	panel.build(self, up)
	panel.visible = false
	panel.buy_requested.connect(try_buy)
	$Hud.add_child(panel)

	_recalc()
	_sync_world()
	var z0 := gs.unlocked - 1
	player.teleport(_spawn_point(z0 if gs.total_sorted() > 0 else 0))
	var cmd_shot := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			cmd_shot = true
	if cmd_shot:
		no_save = true  # en modo captura no se guarda nada (no pisa tu partida)
	if gs.total_sorted() == 0 and gs.play_time < 1.0 and not selftest and not cmd_shot:
		_play_intro()
	else:
		world.entry_door.rotation.y = deg_to_rad(96.0)
		world.switch_lever.rotation.x = 0.45
		_show_intro()
	_update_hud()
	_handle_cmdline()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not no_save:
		gs.save()


# ================================================================ reglas

func kpc() -> float:
	return float(st["grab"]) * (1.0 + float(st["mag"]))


func hand_cap() -> int:
	return int(ceil(kpc() * 6.0))


func grab_cooldown() -> float:
	return 0.45 / (1.0 + float(st["vel"]))


func auto_rate() -> float:  # llaves por minuto
	return float(st["auto"]) * (1.0 + float(st["autop"]))


func combo_mult() -> float:
	var cmax: float = st["cmax"]
	if cmax <= 1.0:
		return 1.0
	return 1.0 + (cmax - 1.0) * minf(1.0, combo / COMBO_FULL)


func pay_base() -> float:
	return (1.0 + float(st["pay"])) * combo_mult()


func rare_chance() -> float:
	return 0.005 * (1.0 + float(st["rare"]))


func rare_ev() -> float:
	return 1.0 + 0.045 * (1.0 + float(st["rare"]))


func pile_remaining(z: int) -> int:
	return Zones.size(z) - int(gs.sorted_zone[z]) - taken[z]


func unlocked_zones() -> int:
	return gs.unlocked


func _recalc() -> void:
	st = up.stats()
	player.speed = BASE_SPEED * sqrt(1.0 + float(st["trip"]))
	player.set_reach(minf(12.0, 3.2 + 2.0 * float(st["trip"])))
	_refresh_machines()


# ================================================================ mejoras

func node_state(n: Dictionary) -> int:
	var id: int = n["id"]
	if up.is_owned(id):
		return UpgradePanel.OWNED
	if int(n["zona"]) > gs.unlocked:
		return UpgradePanel.ZONE
	if not up.prereq_ok(n):
		return UpgradePanel.REQ
	if n["tipo"] == "goal":
		for z in 5:
			if not gs.zones_done[z]:
				return UpgradePanel.GOAL
	return UpgradePanel.BUY if _can_afford(n) else UpgradePanel.POOR


func _can_afford(n: Dictionary) -> bool:
	if n["moneda"] == "Recuerdos":
		return gs.recuerdos >= int(n["costo"])
	return gs.money >= float(n["costo"])


func cost_text(n: Dictionary) -> String:
	if n["moneda"] == "Recuerdos":
		return "◆ %d Recuerdo%s" % [int(n["costo"]), "" if int(n["costo"]) == 1 else "s"]
	return "$" + fmt(int(n["costo"]))


func stats_text() -> String:
	return "A mano: %s llaves por clic · Capacidad %d · Máquinas: %s llaves/min · Pago: $%.2f por llave · Dinero: $%s · Recuerdos: %d" % [
		_fmt_f(kpc()), hand_cap(), fmt(int(auto_rate())), (1.0 + float(st["pay"])) * rare_ev(), fmt(int(gs.money)), gs.recuerdos]


func try_buy(id: int) -> void:
	var n := up.get_node_data(id)
	if node_state(n) != UpgradePanel.BUY:
		sfx.play("error")
		return
	if n["moneda"] == "Recuerdos":
		gs.recuerdos -= int(n["costo"])
	else:
		gs.money -= float(n["costo"])
	up.owned[id] = true
	gs.owned.append(id)
	_recalc()
	sfx.play("buy", rng.randf_range(0.95, 1.08))
	_toast("Compraste: %s" % n["nombre"])
	if n["tipo"] == "goal":
		_finish_game()
	if panel.visible:
		panel.refresh()
	_update_hud()


# ================================================================ mundo

func _build_world() -> void:
	world = World.new()
	add_child(world)
	world.build()
	zone_front = world.zone_front
	zone_back = world.zone_back
	for i in 6:
		var pile := Pile.new()
		pile.setup(i, Zones.size(i), Zones.types(i))
		pile.position = Vector3(0, 0, world.pile_z(i))
		add_child(pile)
		piles.append(pile)
		# Tableros a los costados de la montaña, mirando hacia ella
		var row: Array = []
		var ts := Zones.types(i)
		var bx := pile.radius + 4.5
		var n_left := int(ceil(ts.size() / 2.0))
		for j in ts.size():
			var b := Board.new()
			b.setup(i, ts[j])
			var left := j < n_left
			var k := j if left else j - n_left
			var n_side := n_left if left else ts.size() - n_left
			var bz := pile.position.z + 2.0 + (k - (n_side - 1) / 2.0) * 4.4
			b.position = Vector3(-bx if left else bx, 0, bz)
			b.rotation.y = PI / 2.0 if left else -PI / 2.0
			add_child(b)
			b.filled.connect(_on_board_filled)
			row.append(b)
		boards.append(row)
	machines = Machines.new()
	add_child(machines)
	machines.setup(piles, boards, world)


## Lo que compraste de las ramas automáticas aparece en el cobertizo.
func _refresh_machines() -> void:
	if machines == null or OS.get_cmdline_user_args().has("--nomachines"):
		return
	var names := {}
	for id in up.owned:
		names[up.get_node_data(id)["nombre"]] = true
	machines.set_owned_names(names)
	machines.refresh(Machines.count_levels(up), gs.unlocked)


## Primera zona a la que todavía le quedan llaves: ahí trabajan las máquinas.
func _machines_zone() -> int:
	if auto_rate() <= 0.0:
		return -1
	for z in gs.unlocked:
		if pile_remaining(z) > 0:
			return z
	return -1


func _spawn_point(z: int) -> Vector3:
	return Vector3(0, 0.1, zone_front[z] - 3.0)


func _open_door(i: int, animate: bool) -> void:
	world.open_door(i, animate)


## Pone el mundo igual que la partida guardada.
func _sync_world() -> void:
	for i in gs.unlocked - 1:
		_open_door(i, false)
	for z in 6:
		var ts := Zones.types(z)
		for j in ts.size():
			(boards[z][j] as Board).set_count(int(gs.board_counts[z][ts[j]]))
		_update_pile(z)
		_show_zone(z, z < gs.unlocked)
		piles[z].set_mystery(gs.pending_mystery.has(z))


## Zonas cerradas: ni la nave, ni la montaña, ni los tableros se dibujan.
func _show_zone(z: int, on: bool) -> void:
	world.set_zone_shown(z, on)
	piles[z].set_active(on)
	for b in boards[z]:
		(b as Board).visible = on


func _update_pile(z: int) -> void:
	piles[z].set_fraction(float(pile_remaining(z)) / Zones.size(z))


# ================================================================ HUD

var hud: CanvasLayer
var counter_label: Label
var zone_label: Label
var zone_bar: ProgressBar
var money_pill: PanelContainer
var rec_pill: PanelContainer
var combo_pill: PanelContainer
var auto_pill: PanelContainer
var hint_pill: PanelContainer
var toast_pill: PanelContainer
var cap_pill: PanelContainer
var chips: Dictionary = {}
var cross: Panel
var note_card: PanelContainer
var note_title: Label
var note_label: Label
var overlay: ColorRect
var overlay_title: Label
var overlay_label: Label
var overlay_hint: Label
var _toast_tween: Tween
var _note_tween: Tween

const PILL_BG := Color(0.11, 0.07, 0.10, 0.86)


func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.name = "Hud"
	add_child(hud)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UI.theme()
	hud.add_child(root)

	# --- Contador grande arriba al centro
	var top := CenterContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_top = 10
	top.offset_bottom = 150
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", UI.shadowed(UI.box(PILL_BG, Color(1, 0.8, 0.3, 0.7), 3, 18, Vector2(26, 6)), 8, Vector2(0, 5)))
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(plate)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(tv)
	counter_label = UI.label("1,000,000", 60, UI.GOLD, UI.numbers(), 10)
	counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(counter_label)
	var cap := UI.label("LLAVES POR ORDENAR", 15, UI.CREAM, UI.display())
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(cap)
	zone_bar = ProgressBar.new()
	zone_bar.show_percentage = false
	zone_bar.custom_minimum_size = Vector2(440, 12)
	zone_bar.add_theme_stylebox_override("background", UI.box(Color(0, 0, 0, 0.55), Color(0, 0, 0, 0), 0, 6, Vector2.ZERO))
	zone_bar.add_theme_stylebox_override("fill", UI.box(UI.GOLD, Color(0, 0, 0, 0), 0, 6, Vector2.ZERO))
	zone_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar_wrap := MarginContainer.new()
	bar_wrap.add_theme_constant_override("margin_top", 6)
	bar_wrap.add_child(zone_bar)
	tv.add_child(bar_wrap)
	zone_label = UI.label("", 15, Color(1, 0.92, 0.78), UI.body())
	zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(zone_label)

	# --- Dinero, recuerdos, racha, máquinas (arriba a la izquierda)
	var left := VBoxContainer.new()
	left.position = Vector2(20, 18)
	left.add_theme_constant_override("separation", 8)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(left)
	money_pill = UI.pill("$ 0", 30, UI.MONEY, PILL_BG, UI.numbers())
	rec_pill = UI.pill("◆ 0", 19, UI.TEAL, PILL_BG)
	combo_pill = UI.pill("", 18, Color(1.0, 0.72, 0.3), PILL_BG)
	auto_pill = UI.pill("", 16, Color(0.75, 0.85, 1.0), PILL_BG)
	for p in [money_pill, rec_pill, combo_pill, auto_pill]:
		p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		left.add_child(p)

	# --- Mira
	cross = Panel.new()
	var cs := UI.box(Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.9), 2, 8, Vector2.ZERO)
	cross.add_theme_stylebox_override("panel", cs)
	cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cross.offset_left = -7
	cross.offset_top = -7
	cross.offset_right = 7
	cross.offset_bottom = 7
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cross)

	# --- Abajo: indicación + llaves en la mano
	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -132
	bottom.offset_bottom = -22
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 10)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)
	hint_pill = UI.pill("", 20, UI.CREAM, PILL_BG)
	hint_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bottom.add_child(hint_pill)
	var hand_row := HBoxContainer.new()
	hand_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hand_row.add_theme_constant_override("separation", 8)
	hand_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(hand_row)
	for t in [0, 1, 2, 3, 4, KF.MYSTERY]:
		var c := UI.pill("", 18, UI.INK, KF.type_color(t))
		c.visible = false
		hand_row.add_child(c)
		chips[t] = c
	cap_pill = UI.pill("", 18, UI.CREAM, PILL_BG)
	hand_row.add_child(cap_pill)

	var help := UI.label("TAB mejoras   ·   1–6 viajar   ·   ESC pausa", 14, Color(1, 1, 1, 0.7), UI.display(), 4)
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	help.offset_left = -440
	help.offset_top = -34
	help.offset_right = -20
	help.offset_bottom = -12
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(help)

	# --- Avisos
	var tc := CenterContainer.new()
	tc.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	tc.offset_top = 168
	tc.offset_bottom = 220
	tc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tc)
	toast_pill = UI.pill("", 22, UI.INK, UI.GOLD)
	toast_pill.modulate.a = 0.0
	tc.add_child(toast_pill)

	# --- Nota de Mateo / baúl: papel arriba a la derecha (no bloquea)
	note_card = PanelContainer.new()
	note_card.add_theme_stylebox_override("panel", UI.shadowed(UI.box(UI.PAPER, UI.INK, 3, 6, Vector2(20, 14)), 10, Vector2(3, 6)))
	note_card.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	note_card.offset_left = -470
	note_card.offset_right = -22
	note_card.offset_top = 22
	note_card.rotation = deg_to_rad(1.5)
	note_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_card.modulate.a = 0.0
	root.add_child(note_card)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 8)
	note_card.add_child(nv)
	note_title = UI.label("", 16, Color(0.62, 0.16, 0.12), UI.display())
	nv.add_child(note_title)
	note_label = UI.label("", 18, Color(0.2, 0.15, 0.08), UI.body())
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_label.custom_minimum_size.x = 405
	nv.add_child(note_label)

	# --- Pantalla de inicio / pausa / final
	overlay = ColorRect.new()
	overlay.color = Color(0.04, 0.03, 0.05, 0.78)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(overlay)
	var oc := CenterContainer.new()
	oc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	oc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(oc)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.shadowed(UI.box(UI.PAPER, UI.INK, 4, 14, Vector2(40, 28)), 14, Vector2(0, 8)))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.rotation = deg_to_rad(-0.6)
	oc.add_child(card)
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 14)
	card.add_child(ov)
	overlay_title = UI.label("", 34, UI.INK, UI.display())
	overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ov.add_child(overlay_title)
	overlay_label = UI.label("", 19, Color(0.22, 0.16, 0.1), UI.body())
	overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	overlay_label.custom_minimum_size.x = 600
	ov.add_child(overlay_label)
	overlay_hint = UI.label("", 20, Color(0.75, 0.38, 0.12), UI.display())
	overlay_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ov.add_child(overlay_hint)


func _overlay(title: String, body: String, hint: String) -> void:
	overlay.visible = true
	overlay_title.text = title
	overlay_label.text = body
	overlay_hint.text = hint
	overlay_hint.visible = hint != ""


func _show_intro() -> void:
	var body := ""
	if gs.total_sorted() == 0:
		body = "«" + Zones.ZONE_NOTES[0] + "»\n—M.\n\n"
	else:
		body = "Bienvenido de vuelta. Quedan %s llaves.\n\n" % fmt(Zones.TOTAL - gs.total_sorted())
	body += "WASD moverse · Mouse mirar · Click agarrar / colgar\nTab mejoras · 1–6 viajar entre zonas · Esc pausa"
	_overlay("LA TRASTIENDA", body, "HAZ CLICK PARA EMPEZAR")


func _show_pause() -> void:
	paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_overlay("PAUSA", "Tu partida se guarda sola cada 10 segundos.", "CLICK PARA SEGUIR  ·  M: MENÚ")


func _finish_game() -> void:
	ending = true
	gs.finished = true
	if not no_save:
		gs.save()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	sfx.play("chest")
	_overlay("LA PUERTA DEL FONDO", Zones.ENDING + "\n\nTiempo de juego: %s" % _fmt_time(gs.play_time), "M: VOLVER AL MENÚ")


func _note(text: String, sign_mateo := true, title := "NOTA DE MATEO") -> void:
	note_title.text = title
	note_label.text = text + ("\n—M." if sign_mateo else "")
	sfx.play("note")
	if _note_tween:
		_note_tween.kill()
	note_card.modulate.a = 0.0
	_note_tween = create_tween()
	_note_tween.tween_property(note_card, "modulate:a", 1.0, 0.3)
	_note_tween.tween_interval(9.0)
	_note_tween.tween_property(note_card, "modulate:a", 0.0, 0.8)


func fmt(n: int) -> String:
	return GameState._fmt(n)


func _fmt_f(v: float) -> String:
	return str(int(v)) if absf(v - roundf(v)) < 0.05 else "%.1f" % v


func _fmt_time(t: float) -> String:
	var m := int(t / 60.0)
	return "%d h %02d min" % [int(m / 60), m % 60] if m >= 60 else "%d min" % m


func _set_pill(p: PanelContainer, text: String) -> void:
	UI.pill_label(p).text = text
	p.visible = text != ""


func _update_hud() -> void:
	var total := gs.total_sorted()
	counter_label.text = fmt(Zones.TOTAL - total)
	var z := gs.unlocked - 1
	var pct := 100.0 * float(gs.sorted_zone[z]) / Zones.size(z)
	zone_bar.value = pct
	var next := ""
	if gs.unlocked < 6:
		var need := Zones.unlock_at(gs.unlocked) - total
		next = "   ·   próxima zona en %s" % fmt(need) if need > 0 else ""
	zone_label.text = "Zona %d · %s · %d %%%s" % [z + 1, Zones.zone_name(z), int(pct), next]
	_set_pill(money_pill, "$ " + fmt(int(gs.money)))
	_set_pill(rec_pill, "◆ %d RECUERDO%s" % [gs.recuerdos, "" if gs.recuerdos == 1 else "S"])
	var cm := combo_mult()
	_set_pill(combo_pill, ("RACHA x%d  +%d %%" % [combo, int((cm - 1.0) * 100.0)]) if combo > 1 and cm > 1.0 else "")
	_set_pill(auto_pill, ("MÁQUINAS +%s/min" % fmt(int(auto_rate()))) if auto_rate() > 0 else "")
	var counts := {}
	for k in hand:
		counts[k.x] = int(counts.get(k.x, 0)) + 1
	for t in chips:
		var n := int(counts.get(t, 0))
		_set_pill(chips[t], ("%d %s" % [n, KF.type_name(t).to_upper()]) if n > 0 else "")
	if hand.is_empty():
		_set_pill(cap_pill, "MANOS VACÍAS · CABEN %d" % hand_cap())
	else:
		_set_pill(cap_pill, "%d / %d" % [hand.size(), hand_cap()])


func _set_hint(text: String, col := Color.WHITE) -> void:
	_set_pill(hint_pill, text)
	cross.modulate = col


func _toast(text: String) -> void:
	UI.pill_label(toast_pill).text = text
	if _toast_tween:
		_toast_tween.kill()
	toast_pill.modulate.a = 1.0
	toast_pill.scale = Vector2(1.08, 1.08)
	toast_pill.pivot_offset = toast_pill.size / 2.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(toast_pill, "scale", Vector2.ONE, 0.15)
	_toast_tween.tween_interval(1.5)
	_toast_tween.tween_property(toast_pill, "modulate:a", 0.0, 0.5)


# ================================================================ intro: la puerta y el interruptor

var in_intro := false
var _intro_tw: Tween
var _intro_layer: CanvasLayer
var _light_tweens: Array[Tween] = []


func _intro_spot() -> Vector3:
	return Vector3(0.3, 0.1, zone_front[0] - 1.3)


func _play_intro() -> void:
	in_intro = true
	hud.visible = false
	overlay.visible = false
	world.set_lights(0.0)
	player.frozen = true
	var zf: float = zone_front[0]
	player.teleport(Vector3(0, 0.1, zf + 3.4))
	player.set_look(Vector2(0, -0.04))

	_intro_layer = CanvasLayer.new()
	_intro_layer.layer = 5
	add_child(_intro_layer)
	var fade := ColorRect.new()
	fade.color = Color.BLACK
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro_layer.add_child(fade)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	logo.offset_left = -330
	logo.offset_right = 330
	logo.offset_top = 30
	logo.offset_bottom = 300
	logo.modulate.a = 0.0
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro_layer.add_child(logo)
	var skip := UI.label("CLICK: SALTAR", 14, Color(1, 1, 1, 0.5), UI.display(), 4)
	skip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	skip.offset_left = -200
	skip.offset_top = -36
	skip.offset_right = -20
	skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_intro_layer.add_child(skip)

	var spot := _intro_spot()
	var eye := spot + Vector3(0, 1.6, 0)
	var to_sw: Vector3 = world.switch_pos - eye
	var sw_look := Vector2(atan2(-to_sw.x, -to_sw.z), atan2(to_sw.y, Vector2(to_sw.x, to_sw.z).length()))
	var tw := create_tween()
	_intro_tw = tw
	tw.tween_property(fade, "color:a", 0.0, 1.4)
	tw.tween_interval(0.2)
	# Abrir la puerta "PRIVADO"
	tw.tween_callback(sfx.play.bind("creak", 1.0, -3.0))
	tw.tween_property(world.entry_door, "rotation:y", deg_to_rad(96.0), 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# Entrar a la oscuridad
	tw.tween_property(player, "global_position", spot, 1.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# Mirar a los lados
	tw.tween_method(player.set_look, Vector2(0, -0.04), Vector2(0.95, 0.08), 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(0.35)
	tw.tween_method(player.set_look, Vector2(0.95, 0.08), Vector2(-0.95, 0.14), 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(0.3)
	# Buscar el interruptor y prenderlo
	tw.tween_method(player.set_look, Vector2(-0.95, 0.14), sw_look, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(0.25)
	tw.tween_callback(_flip_switch)
	tw.tween_interval(0.3)
	tw.tween_callback(_lights_sequence)
	# Darse vuelta: la montaña
	tw.tween_method(player.set_look, sw_look, Vector2(0.0, 0.2), 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(player, "global_position", spot + Vector3(-0.3, 0, -2.2), 3.4).set_delay(0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(logo, "modulate:a", 1.0, 0.8)
	tw.tween_interval(2.2)
	tw.tween_property(logo, "modulate:a", 0.0, 0.7)
	tw.tween_callback(_end_intro)


func _flip_switch() -> void:
	sfx.play("switch", 1.0, 0.0)
	create_tween().tween_property(world.switch_lever, "rotation:x", 0.45, 0.07)


func _set_ambient(v: float) -> void:
	world.env.ambient_light_energy = lerpf(World.AMBIENT_OFF, World.AMBIENT_ON, v)


func _lights_sequence() -> void:
	var near: Array = []
	for lp in world.lamps:
		if int(lp["zone"]) == 0:
			near.append(lp)
		else:
			world.set_lamp(lp, 1.0)
	var origin: Vector3 = world.switch_pos
	near.sort_custom(func(a, b): return (a["pos"] as Vector3).distance_to(origin) < (b["pos"] as Vector3).distance_to(origin))
	for k in near.size():
		var lp: Dictionary = near[k]
		var tw := create_tween()
		_light_tweens.append(tw)
		tw.tween_interval(0.15 + k * 0.22 + rng.randf_range(0.0, 0.08))
		tw.tween_callback(sfx.play.bind("lamp", rng.randf_range(0.85, 1.15), -4.0 - k * 0.8, 0.05))
		tw.tween_method(func(v): world.set_lamp(lp, v), 0.0, 0.7, 0.05)
		tw.tween_method(func(v): world.set_lamp(lp, v), 0.7, 0.1, 0.07)
		tw.tween_method(func(v): world.set_lamp(lp, v), 0.1, 1.0, 0.12)
	var at := create_tween()
	_light_tweens.append(at)
	at.tween_method(_set_ambient, 0.0, 1.0, 0.4 + near.size() * 0.22)


func _end_intro() -> void:
	if not in_intro:
		return
	in_intro = false
	if _intro_tw:
		_intro_tw.kill()
	for t in _light_tweens:
		t.kill()
	_light_tweens.clear()
	world.set_lights(1.0)
	world.entry_door.rotation.y = deg_to_rad(96.0)
	world.switch_lever.rotation.x = 0.45
	player.global_position = _intro_spot() + Vector3(-0.3, 0, -2.2)
	player.set_look(Vector2(0.0, 0.0))
	player.frozen = false
	if _intro_layer:
		_intro_layer.queue_free()
		_intro_layer = null
	hud.visible = true
	_show_intro()


# ================================================================ bucle

func _target() -> Dictionary:
	if player == null or not player.ray.is_colliding():
		return {}
	var c := player.ray.get_collider()
	if c == null or not c.has_meta("kind"):
		return {}
	return {"kind": c.get_meta("kind"), "node": c}


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if not paused and not ending:
		gs.play_time += delta
		grab_cd = maxf(0.0, grab_cd - delta)
		_tick_auto(delta)
		if combo > 0 and now - last_hang > COMBO_TIMEOUT:
			combo = 0
		save_t += delta
		if save_t > 10.0 and not no_save:
			save_t = 0.0
			gs.save()
	hud_t += delta
	if hud_t > 0.1:
		hud_t = 0.0
		_update_hud()
		machines.working_zone = -1 if (paused or ending) else _machines_zone()
		machines.set_focus(player.global_position)
	if in_intro or overlay.visible or panel.visible:
		_set_hint("")
		return
	var t := _target()
	if t.is_empty():
		_set_hint("")
	elif t["kind"] == "pile":
		var p: Pile = t["node"].get_meta("pile")
		if pile_remaining(p.zone) <= 0:
			_set_hint("Montaña vacía")
		elif hand.size() < hand_cap():
			_set_hint("CLICK · AGARRAR LLAVES", UI.GOLD)
		else:
			_set_hint("MANOS LLENAS · VE A UN TABLERO", Color(1, 0.5, 0.4))
	elif t["kind"] == "final":
		_set_hint("La Puerta del Fondo · se abre con la última mejora de Oficio", UI.GOLD)
	else:
		var b: Board = t["node"].get_meta("board")
		var n := _count_for(b.type_idx)
		var col := KF.type_color(b.type_idx)
		if hand.is_empty():
			_set_hint("Tablero %s" % KF.type_name(b.type_idx), col)
		elif n > 0:
			_set_hint("CLICK · COLGAR %d EN %s" % [n, KF.type_name(b.type_idx).to_upper()], col)
		else:
			_set_hint("No tienes llaves %s" % KF.type_name(b.type_idx), Color(1, 0.5, 0.4))


func _count_for(t: int) -> int:
	var n := 0
	for k in hand:
		if k.x == t or k.x == KF.MYSTERY:
			n += 1
	return n


func _unhandled_input(event: InputEvent) -> void:
	if in_intro:
		if (event is InputEventMouseButton or event is InputEventKey) and event.is_pressed():
			_end_intro()
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		if panel.visible:
			return
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if ending:
				return
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			overlay.visible = false
			paused = false
			started = true
			return
		_interact()
		return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_ESCAPE:
			if panel.visible:
				_toggle_panel()
			elif not ending:
				_show_pause()
		KEY_TAB:
			if not ending and (started or panel.visible):
				_toggle_panel()
		KEY_M:
			if paused or ending:
				_back_to_menu()
		KEY_F9:
			gs.money += 500.0 + gs.money
			_toast("(debug) dinero x2 +$500")
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
			var z := int(k.physical_keycode - KEY_1)
			if z < gs.unlocked and not paused and not panel.visible:
				player.teleport(_spawn_point(z))
				sfx.play("door", 1.4, -6.0)
				_toast("Tubo neumático → Zona %d" % (z + 1))
			elif z >= gs.unlocked:
				_toast("La Zona %d todavía está cerrada" % (z + 1))


func _toggle_panel() -> void:
	panel.visible = not panel.visible
	if panel.visible:
		panel.refresh()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		overlay.visible = false
		paused = false


func _back_to_menu() -> void:
	if not no_save:
		gs.save()
	get_tree().change_scene_to_file("res://menu.tscn")


func _interact() -> void:
	if ending:
		return
	var t := _target()
	if t.is_empty():
		return
	match t["kind"]:
		"pile":
			_grab(t["node"].get_meta("pile"))
		"board":
			_hang(t["node"].get_meta("board"))
		"final":
			_toast("Está cerrada. La última mejora de Oficio la abre.")


func _grab(p: Pile) -> void:
	if grab_cd > 0.0:
		return
	var z := p.zone
	if pile_remaining(z) <= 0:
		return
	var space := hand_cap() - hand.size()
	if space <= 0:
		_toast("Tienes las manos llenas")
		sfx.play("error", 1.3, -8.0)
		return
	grab_frac += kpc()
	var n := int(grab_frac)
	grab_frac -= n
	n = clampi(n, 1, mini(space, pile_remaining(z)))
	if gs.pending_mystery.has(z):
		gs.pending_mystery.erase(z)
		p.set_mystery(gs.pending_mystery.has(z))
		hand.append(Vector2i(KF.MYSTERY, z))
		taken[z] += 1
		n -= 1
		_toast("¡Una llave misteriosa! Cuélgala en cualquier tablero")
	var ts := Zones.types(z)
	for i in n:
		hand.append(Vector2i(ts[rng.randi() % ts.size()], z))
		taken[z] += 1
	grab_cd = grab_cooldown()
	sfx.play("grab", rng.randf_range(0.9, 1.1), -4.0)
	_refresh_hand()
	_update_pile(z)
	_update_hud()


func _hang(b: Board) -> void:
	if hand.is_empty():
		_toast("Primero agarra llaves de la montaña")
		return
	var keep: Array[Vector2i] = []
	var go: Array[Vector2i] = []
	for k in hand:
		if k.x == b.type_idx or k.x == KF.MYSTERY:
			go.append(k)
		else:
			keep.append(k)
	if go.is_empty():
		combo = 0
		sfx.play("error")
		_toast("Esa no va ahí: fíjate en el color")
		_update_hud()
		return
	hand = keep
	_refresh_hand()
	for i in go.size():
		if i < 14:
			_fly_key(b, go[i], i * 0.05)
		else:
			_landed(null, b, go[i])
	_update_hud()


func _fly_key(b: Board, key: Vector2i, delay: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = KF.key_mesh()
	mi.material_override = KF.solid_material(key.x if key.x == KF.MYSTERY else b.type_idx)
	add_child(mi)
	mi.global_transform = player.hand.global_transform
	var target := b.reserve_slot()
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(mi, "global_transform", target, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_landed.bind(mi, b, key))


func _landed(mi: MeshInstance3D, b: Board, key: Vector2i) -> void:
	if mi != null:
		mi.queue_free()
	var z := key.y
	taken[z] -= 1
	gs.sorted_zone[z] = int(gs.sorted_zone[z]) + 1
	b.add_key()
	gs.board_counts[b.zone][b.type_idx] = b.count
	if key.x == KF.MYSTERY:
		_open_chest(z, false)
	combo += 1
	last_hang = Time.get_ticks_msec() / 1000.0
	var p := pay_base()
	if rng.randf() < rare_chance():
		p *= 10.0
		_toast("¡Llave rara! x10")
		sfx.play("buy", 1.5, -4.0)
	gs.money += p
	sfx.play("clink", rng.randf_range(0.92, 1.08) + minf(combo, 30) * 0.008, -2.0, 0.03)
	counter_label.modulate = Color(1.7, 1.7, 1.7)
	create_tween().tween_property(counter_label, "modulate", Color.WHITE, 0.25)
	_after_sorted(z)


func _on_board_filled(b: Board) -> void:
	sfx.play("bell", 1.0, -3.0, 1.0)
	_toast("¡Tablero %s completo! Se archiva solo" % KF.type_name(b.type_idx))


## Las máquinas ordenan solas: primero las zonas viejas.
func _tick_auto(dt: float) -> void:
	var rate := auto_rate() / 60.0
	if rate <= 0.0:
		return
	auto_frac += rate * dt
	var n := int(auto_frac)
	if n <= 0:
		return
	auto_frac -= n
	var left := n
	for z in gs.unlocked:
		var rem := pile_remaining(z)
		if rem <= 0:
			continue
		var k := mini(left, rem)
		left -= k
		gs.sorted_zone[z] = int(gs.sorted_zone[z]) + k
		var ts := Zones.types(z)
		var per := int(k / ts.size())
		var extra := k % ts.size()
		for j in ts.size():
			var b: Board = boards[z][j]
			if b.add_bulk(per + (1 if j < extra else 0)) > 0:
				sfx.play("bell", 1.0, -8.0, 2.5)
			gs.board_counts[z][ts[j]] = b.count
		gs.money += k * (1.0 + float(st["pay"])) * combo_mult() * rare_ev()
		_after_sorted(z)
		_spawn_cosmetic(z, dt)
		if left <= 0:
			break


## Llaves que vuelan solas (solo decoración; el conteo ya se hizo).
func _spawn_cosmetic(z: int, dt: float) -> void:
	cosmetic_t += dt
	if cosmetic_t < 0.09 or cosmetic >= MAX_COSMETIC:
		return
	cosmetic_t = 0.0
	if player.global_position.distance_to(piles[z].global_position) > 45.0 + piles[z].radius:
		return
	var p := piles[z]
	var b: Board = boards[z][rng.randi() % boards[z].size()]
	var mi := MeshInstance3D.new()
	mi.mesh = KF.key_mesh()
	mi.material_override = KF.solid_material(b.type_idx)
	add_child(mi)
	mi.global_position = p.surface_point(rng)
	var target := b.global_transform * Transform3D(Basis.IDENTITY, Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(0.8, 2.2), 0.1))
	cosmetic += 1
	var mid := (mi.global_position + target.origin) / 2.0 + Vector3(0, 2.0, 0)
	var mp = machines.magnet_point(z, rng)
	if mp != null:
		mid = mp  # los imanes las atraen primero y después caen al tablero
	var tw := create_tween()
	tw.tween_property(mi, "global_position", mid, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(mi, "rotation", Vector3(rng.randf() * 6.0, rng.randf() * 6.0, 0), 0.7)
	tw.tween_property(mi, "global_position", target.origin, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(_cosmetic_done.bind(mi))


func _cosmetic_done(mi: MeshInstance3D) -> void:
	mi.queue_free()
	cosmetic -= 1


func _after_sorted(z: int) -> void:
	_update_pile(z)
	_check_chests(z)
	if not gs.zones_done[z] and int(gs.sorted_zone[z]) >= Zones.size(z):
		gs.zones_done[z] = true
		gs.recuerdos += 3
		sfx.play("bell")
		_toast("¡Zona %d ordenada! +3 Recuerdos" % (z + 1))
	_check_unlock()


func _check_chests(z: int) -> void:
	var total_chests: int = Zones.ZONES[z]["chests"]
	var have: int = int(gs.chests_found[z]) + gs.pending_mystery.count(z)
	while have < total_chests:
		var thr := int(Zones.size(z) * (have + 1) / float(total_chests + 1))
		if int(gs.sorted_zone[z]) < thr:
			break
		gs.pending_mystery.append(z)
		have += 1
		piles[z].set_mystery(true)
		sfx.play("note", 1.2)
		_toast("Algo brilla en verde en la montaña de la Zona %d…" % (z + 1))
	# Si la montaña se vació, las máquinas encuentran los baúles que quedaban
	if pile_remaining(z) <= 0 and taken[z] == 0 and gs.pending_mystery.has(z):
		while gs.pending_mystery.has(z):
			gs.pending_mystery.erase(z)
			_open_chest(z, true)
		piles[z].set_mystery(false)


func _open_chest(z: int, by_machines: bool) -> void:
	gs.chests_found[z] = int(gs.chests_found[z]) + 1
	gs.recuerdos += 1
	var txt: String = Zones.CHEST_NOTES[gs.chest_note_idx % Zones.CHEST_NOTES.size()]
	gs.chest_note_idx += 1
	sfx.play("chest")
	var head := "BAÚL ABIERTO · +1 Recuerdo" + (" (lo encontraron las máquinas)" if by_machines else "")
	_note(txt, false, head.to_upper())


func _check_unlock() -> void:
	while gs.unlocked < 6 and gs.total_sorted() >= Zones.unlock_at(gs.unlocked):
		gs.unlocked += 1
		var z := gs.unlocked - 1
		_show_zone(z, true)
		_open_door(z - 1, true)
		sfx.play("door")
		_toast("¡Se abrió la Zona %d: %s!" % [z + 1, Zones.zone_name(z)])
		_note(Zones.ZONE_NOTES[z], true, "POR EL TUBO LLEGA UNA NOTA")
		_refresh_machines()
		if panel.visible:
			panel.refresh()


func _refresh_hand() -> void:
	for c in player.hand.get_children():
		c.queue_free()
	var shown := mini(hand.size(), 10)
	for i in shown:
		var mi := MeshInstance3D.new()
		mi.mesh = KF.key_mesh()
		mi.material_override = KF.solid_material(hand[i].x)
		mi.basis = Basis(Vector3.RIGHT, 0.9) * Basis(Vector3.UP, PI / 2 + (i - shown / 2.0) * 0.18)
		mi.position = Vector3(i * 0.012, i * 0.008, -i * 0.004)
		mi.scale = Vector3.ONE * 0.55
		player.hand.add_child(mi)
	# Los tableros de lo que llevas en la mano brillan
	var has := {}
	for k in hand:
		has[k.x] = true
	for row in boards:
		for b in row:
			(b as Board).set_highlight(has.has(b.type_idx) or has.has(KF.MYSTERY))


# ================================================================ pruebas y capturas
# Godot --headless --path . main.tscn -- --selftest
# Godot --path . main.tscn -- --shot=archivo.png --pose=start|boards|panel|zone3

func _handle_cmdline() -> void:
	if selftest:
		await _selftest()
		return
	var shot := ""
	var pose := ""
	var wait := 0.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
		elif a.begins_with("--pose="):
			pose = a.substr(7)
		elif a.begins_with("--wait="):
			wait = float(a.substr(7))
	if shot == "":
		return
	overlay.visible = false
	started = true
	match pose:
		"intro":
			_play_intro()
			await get_tree().create_timer(wait).timeout
		"boards":
			var b0: Board = boards[0][0]
			b0.set_count(37 + 96 * 3)
			(boards[0][1] as Board).set_count(60)
			gs.money = 63
			hand = [Vector2i(0, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(KF.MYSTERY, 0)]
			_refresh_hand()
			player.teleport(b0.global_position + Vector3(3.2, 0, 0.9))
			player.set_look(Vector2(PI / 2.0 - 0.22, -0.08))
		"pile":
			var p0 := piles[0]
			player.teleport(Vector3(-3.0, 0.1, p0.position.z + p0.radius + 5.0))
			player.set_look(Vector2(-0.1, 0.28))
		"far":
			player.teleport(_spawn_point(0) + Vector3(0, 0, 1.5))
			player.set_look(Vector2(0, 0.12))
		"menu":
			# Fondo del menú principal: la montaña a la derecha, sin HUD.
			hud.visible = false
			var pm := piles[0]
			player.teleport(Vector3(-pm.radius * 0.55, 0.1, pm.position.z + pm.radius + 6.5))
			player.set_look(Vector2(0.12, 0.2))
		"panel":
			gs.money = 900
			for id in range(1, 12):
				up.owned[id] = true
			_recalc()
			_toggle_panel()
			panel.branch = "Manos"
			panel.refresh()
		"zone3":
			gs.sorted_zone = [2000, 18000, 30000, 0, 0, 0]
			for id in range(1, 150):
				var n := up.get_node_data(id)
				if int(n["zona"]) <= 3 and n["moneda"] == "Sueldo":
					up.owned[id] = true
			_recalc()
			_check_unlock()
			_sync_world()
			note_card.modulate.a = 1.0
			if _note_tween:
				_note_tween.kill()
			player.teleport(_spawn_point(2) + Vector3(-4, 0, -2))
			player.rotation.y = -0.15
		"machines", "machines2":
			# Todas las máquinas compradas, parado en la Zona 4 mientras trabajan.
			gs.sorted_zone = [2000, 18000, 80000, 60000, 0, 0]
			for n in up.nodes:
				if int(n["zona"]) <= 5 and n["moneda"] == "Sueldo" and n["tipo"] != "goal":
					up.owned[int(n["id"])] = true
			_check_unlock()
			_recalc()
			_sync_world()
			hud.visible = false
			var pm := piles[3]
			if pose == "machines":
				player.teleport(Vector3(pm.radius * 0.2, 0.1, pm.position.z + pm.radius + 7.5))
				player.set_look(Vector2(0.35, 0.12))
			else:
				player.teleport(Vector3(pm.radius + 2.5, 0.1, pm.position.z + 6.0))
				player.set_look(Vector2(0.5, 0.05))
	_update_hud()
	if wait > 0.0 and pose != "intro":
		await get_tree().create_timer(wait).timeout
	for i in 70:
		await get_tree().process_frame
	print("FPS ", Engine.get_frames_per_second(), " · dibujadas ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " primitivas")
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot)
	get_tree().quit()


func _selftest() -> void:
	overlay.visible = false
	started = true
	var fails: PackedStringArray = []

	if up.nodes.size() != 300: fails.append("300 mejoras")
	if Zones.unlock_at(1) != 1600: fails.append("unlock zona 2 = 1600")
	# agarrar y colgar
	_grab(piles[0])
	if not (hand.size() == 1 and taken[0] == 1): fails.append("agarrar 1")
	var t := hand[0].x
	var wrong: Board = boards[0][0] if t != boards[0][0].type_idx else boards[0][1]
	var right: Board = boards[0][0] if t == boards[0][0].type_idx else boards[0][1]
	_hang(wrong)
	if not (hand.size() == 1 and combo == 0): fails.append("tablero equivocado")
	_hang(right)
	await get_tree().create_timer(0.5).timeout
	if not (gs.total_sorted() == 1 and hand.is_empty() and taken[0] == 0): fails.append("colgar 1")
	if gs.money < 0.9: fails.append("cobrar")
	# comprar una mejora
	gs.money = 1000.0
	var n1 := up.get_node_data(1)
	if node_state(n1) != UpgradePanel.BUY: fails.append("mejora 1 comprable")
	try_buy(1)
	if not (up.is_owned(1) and absf(float(st["vel"]) - float(n1["valor"])) < 0.001): fails.append("efecto vel")
	if node_state(n1) != UpgradePanel.OWNED: fails.append("estado comprada")
	# llave misteriosa y baúl
	gs.sorted_zone[0] = 700
	_after_sorted(0)
	if not gs.pending_mystery.has(0): fails.append("aparece misteriosa")
	grab_cd = 0.0
	_grab(piles[0])
	if not (hand.size() >= 1 and hand[0].x == KF.MYSTERY): fails.append("agarrar misteriosa")
	_hang(boards[0][0])
	await get_tree().create_timer(0.5).timeout
	if gs.recuerdos != 1: fails.append("baúl da recuerdo (%d)" % gs.recuerdos)
	# abrir zona 2
	hand.clear()
	gs.sorted_zone[0] = 1600
	_after_sorted(0)
	if gs.unlocked != 2: fails.append("se abre zona 2")
	# automatización
	for n in up.nodes:
		if n["tipo"] == "auto" and int(n["zona"]) <= 3:
			up.owned[int(n["id"])] = true
	_recalc()
	var before := gs.total_sorted()
	var r := auto_rate()
	for i in 600:
		_tick_auto(0.1)
	var got := gs.total_sorted() - before
	if not (r > 0 and absf(got - r) < r * 0.05 + 2): fails.append("auto ~%d/min (hizo %d)" % [int(r), got])
	# guardar y cargar
	gs.save()
	var g2 = GameState.load_saved()
	if not (g2 != null and g2.total_sorted() == gs.total_sorted() and g2.recuerdos == gs.recuerdos): fails.append("guardar/cargar")
	GameState.delete_save()
	print("SELFTEST ", "OK" if fails.is_empty() else "FALLO: " + ", ".join(fails), " · ordenadas=", gs.total_sorted(), " auto/min=", int(r), " zona=", gs.unlocked, " recuerdos=", gs.recuerdos)
	get_tree().quit()
