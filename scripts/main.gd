extends Node3D
## El juego: 6 zonas en un ático que es más grande por dentro.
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

const COMBO_TIMEOUT := 6.0
const COMBO_FULL := 25.0
const BASE_SPEED := 4.2
const MAX_COSMETIC := 40

var gs: GameState
var up: Upgrades
var st: Dictionary = {}
var piles: Array[Pile] = []
var boards: Array = []          # [zona] -> Array[Board], en el orden de Zones.types(zona)
var doors: Array[Node3D] = []   # bisagra de la puerta entre zona i e i+1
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

var counter_label: Label
var sub_label: Label
var money_label: Label
var rec_label: Label
var combo_label: Label
var auto_label: Label
var hint_label: Label
var hand_label: Label
var help_label: Label
var toast_label: Label
var overlay: ColorRect
var overlay_label: Label
var note_card: PanelContainer
var note_label: Label
var _toast_tween: Tween
var _note_tween: Tween
var _mats: Dictionary = {}


func _ready() -> void:
	rng.randomize()
	selftest = OS.get_cmdline_user_args().has("--selftest")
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
	_show_intro()
	_update_hud()
	_handle_cmdline()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not selftest:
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

func _mat(c: Color, rough := 0.85) -> StandardMaterial3D:
	var key := "%s_%s" % [c.to_html(), rough]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		_mats[key] = m
	return _mats[key]


func _box(size: Vector3, pos: Vector3, col: Color, rot := Vector3.ZERO, collide := true, parent: Node = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation = rot
	(parent if parent != null else self).add_child(body)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(col)
	body.add_child(mi)
	if collide:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		body.add_child(cs)
	return body


func _mm_boxes(size: Vector3, col: Color, xforms: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = size
	mm.mesh = bm
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat(col)
	add_child(mi)


func _ridge(w: float) -> float:
	return 2.0 + w * 0.24


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.05, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.62, 0.52)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.35, 0.25, 0.22)
	env.fog_density = 0.018
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var z := 16.0
	for i in 6:
		var w: float = Zones.ZONES[i]["width"]
		var l: float = Zones.ZONES[i]["length"]
		zone_front.append(z)
		zone_back.append(z - l)
		_build_segment(i, z, z - l, w)
		z -= l
	for i in 5:
		_build_partition(i)
	_build_final_wall()


func _build_segment(i: int, zf: float, zb: float, w: float) -> void:
	var wood := Color(0.55, 0.36, 0.22)
	var dark := Color(0.30, 0.19, 0.12)
	var wall := Color(0.62, 0.48, 0.40).lerp(Color(0.5, 0.42, 0.55), i / 6.0)
	var l := zf - zb
	var cz := (zf + zb) / 2.0
	var h := _ridge(w)
	var half := w / 2.0
	var rise := h - 2.0
	var slope := sqrt(half * half + rise * rise)
	var ang := atan2(rise, half)

	_box(Vector3(w, 0.2, l), Vector3(0, -0.1, cz), wood)
	_box(Vector3(0.3, 2.0, l), Vector3(-half - 0.15, 1.0, cz), wall)
	_box(Vector3(0.3, 2.0, l), Vector3(half + 0.15, 1.0, cz), wall)
	var roofc := Color(0.40, 0.27, 0.18)
	_box(Vector3(slope + 0.4, 0.25, l), Vector3(-half / 2.0, 2.0 + rise / 2.0 + 0.12, cz), roofc, Vector3(0, 0, ang))
	_box(Vector3(slope + 0.4, 0.25, l), Vector3(half / 2.0, 2.0 + rise / 2.0 + 0.12, cz), roofc, Vector3(0, 0, -ang))
	if i == 0:
		_box(Vector3(w + 0.6, h + 0.4, 0.3), Vector3(0, h / 2.0, zf + 0.15), wall)

	# Tablones, vigas y tirantes en MultiMesh (pocas llamadas de dibujo)
	var seams := []
	for k in int(w / 0.6):
		seams.append(Transform3D(Basis.IDENTITY, Vector3(-half + 0.3 + k * 0.6, 0.0, cz)))
	_mm_boxes(Vector3(0.03, 0.012, l), dark, seams)
	var rafters := []
	var collars := []
	var yc := 2.0 + rise * 0.6
	var collar_len := 2.0 * half * (1.0 - (yc - 2.0) / rise)
	var zz := zf - 1.5
	while zz > zb:
		rafters.append(Transform3D(Basis(Vector3(0, 0, 1), ang), Vector3(-half / 2.0, 2.0 + rise / 2.0 - 0.15, zz)))
		rafters.append(Transform3D(Basis(Vector3(0, 0, 1), -ang), Vector3(half / 2.0, 2.0 + rise / 2.0 - 0.15, zz)))
		collars.append(Transform3D(Basis.IDENTITY, Vector3(0, yc, zz)))
		zz -= 3.0
	_mm_boxes(Vector3(slope, 0.28, 0.22), dark, rafters)
	_mm_boxes(Vector3(collar_len, 0.22, 0.2), dark, collars)

	# Focos colgantes
	var n_lights := maxi(1, int(l / 15.0))
	for k in n_lights:
		var p := Vector3(0, minf(h - 1.2, 3.4 + w * 0.06), zf - l * (k + 0.5) / n_lights)
		var light := OmniLight3D.new()
		light.position = p
		light.light_color = Color(1.0, 0.78, 0.5)
		light.light_energy = 2.4 + w * 0.02
		light.omni_range = 11.0 + w * 0.35
		light.shadow_enabled = i == 0 and k == 0
		add_child(light)
		var bulb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.12
		sm.height = 0.24
		bulb.mesh = sm
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(1, 0.9, 0.6)
		bmat.emission_enabled = true
		bmat.emission = Color(1, 0.8, 0.45)
		bmat.emission_energy_multiplier = 3.0
		bulb.material_override = bmat
		bulb.position = p + Vector3(0, 0.15, 0)
		add_child(bulb)
		var cord := h - p.y
		_box(Vector3(0.02, cord, 0.02), p + Vector3(0, cord / 2.0 + 0.2, 0), Color(0.1, 0.1, 0.1), Vector3.ZERO, false)

	# Cajas viejas contra las paredes
	var crng := RandomNumberGenerator.new()
	crng.seed = 77 + i
	for k in 6 + i:
		var s := Vector3(crng.randf_range(0.8, 1.6), crng.randf_range(0.6, 1.3), crng.randf_range(0.8, 1.4))
		var side := -1.0 if k % 2 == 0 else 1.0
		var pos := Vector3(side * (half - s.x / 2.0 - 0.3), s.y / 2.0, crng.randf_range(zb + 2.0, zf - 2.0))
		_box(s, pos, Color(0.48, 0.33, 0.2).darkened(crng.randf_range(0.0, 0.25)), Vector3(0, crng.randf_range(-0.3, 0.3), 0))

	# Cartel de la zona
	var zsign := Label3D.new()
	zsign.text = "ZONA %d · %s" % [i + 1, Zones.zone_name(i).to_upper()]
	zsign.font_size = 96
	zsign.pixel_size = 0.006
	zsign.outline_size = 18
	zsign.modulate = Color(1, 0.85, 0.4)
	zsign.outline_modulate = Color(0.12, 0.07, 0.15)
	zsign.position = Vector3(0, minf(h - 1.0, 3.6 + w * 0.03), zf - 2.0)
	add_child(zsign)

	# Montaña y tableros
	var pile := Pile.new()
	pile.setup(i, Zones.size(i), Zones.types(i))
	pile.position = Vector3(0, 0, zf - l * 0.36)
	add_child(pile)
	piles.append(pile)
	var row: Array = []
	var ts := Zones.types(i)
	var bz := pile.position.z - (pile.radius + 4.5)
	for j in ts.size():
		var b := Board.new()
		b.setup(i, ts[j])
		b.position = Vector3((j - (ts.size() - 1) / 2.0) * 3.6, 0, bz)
		add_child(b)
		b.filled.connect(_on_board_filled)
		row.append(b)
	boards.append(row)


func _build_partition(i: int) -> void:
	var wa: float = Zones.ZONES[i]["width"]
	var wb: float = Zones.ZONES[i + 1]["width"]
	var wm := maxf(wa, wb)
	var hm := maxf(_ridge(wa), _ridge(wb))
	var z: float = zone_back[i]
	var wall := Color(0.55, 0.42, 0.40)
	var side_w := wm / 2.0 - 2.0
	_box(Vector3(side_w, hm, 0.3), Vector3(-(2.0 + side_w / 2.0), hm / 2.0, z), wall)
	_box(Vector3(side_w, hm, 0.3), Vector3(2.0 + side_w / 2.0, hm / 2.0, z), wall)
	_box(Vector3(4.0, hm - 3.4, 0.3), Vector3(0, 3.4 + (hm - 3.4) / 2.0, z), wall)
	var lbl := Label3D.new()
	lbl.text = "ZONA %d" % (i + 2)
	lbl.font_size = 80
	lbl.pixel_size = 0.006
	lbl.outline_size = 16
	lbl.modulate = Color(1, 0.85, 0.4)
	lbl.outline_modulate = Color(0.12, 0.07, 0.15)
	lbl.position = Vector3(0, 3.9, z + 0.2)
	add_child(lbl)
	var pivot := Node3D.new()
	pivot.position = Vector3(-2.0, 0, z)
	add_child(pivot)
	var door := _box(Vector3(4.0, 3.4, 0.2), Vector3(2.0, 1.7, 0), Color(0.36, 0.2, 0.12), Vector3.ZERO, true, pivot)
	var knob := MeshInstance3D.new()
	var km := SphereMesh.new()
	km.radius = 0.09
	km.height = 0.18
	knob.mesh = km
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.9, 0.7, 0.3)
	brass.metallic = 0.8
	knob.material_override = brass
	knob.position = Vector3(1.5, 0, 0.14)
	door.add_child(knob)
	doors.append(pivot)


func _build_final_wall() -> void:
	var w: float = Zones.ZONES[5]["width"]
	var h := _ridge(w)
	var z: float = zone_back[5]
	_box(Vector3(w + 0.6, h + 0.4, 0.3), Vector3(0, h / 2.0, z - 0.15), Color(0.45, 0.38, 0.5))
	var door := _box(Vector3(2.4, 3.6, 0.25), Vector3(0, 1.8, z + 0.05), Color(0.16, 0.1, 0.12))
	door.set_meta("kind", "final")
	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(2.8, 4.0, 0.1)
	frame.mesh = fm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(1.0, 0.8, 0.4)
	gm.emission_enabled = true
	gm.emission = Color(1.0, 0.75, 0.35)
	gm.emission_energy_multiplier = 1.4
	frame.material_override = gm
	frame.position = Vector3(0, 2.0, z + 0.0)
	add_child(frame)
	var lbl := Label3D.new()
	lbl.text = "LA PUERTA DEL FONDO"
	lbl.font_size = 80
	lbl.pixel_size = 0.006
	lbl.outline_size = 16
	lbl.modulate = Color(1, 0.85, 0.4)
	lbl.outline_modulate = Color(0.12, 0.07, 0.15)
	lbl.position = Vector3(0, 4.6, z + 0.3)
	add_child(lbl)


func _spawn_point(z: int) -> Vector3:
	return Vector3(0, 0.1, zone_front[z] - 3.0)


func _open_door(i: int, animate: bool) -> void:
	if i < 0 or i >= doors.size():
		return
	var pivot := doors[i]
	if animate:
		create_tween().tween_property(pivot, "rotation:y", deg_to_rad(-100.0), 1.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		pivot.rotation.y = deg_to_rad(-100.0)


## Pone el mundo igual que la partida guardada.
func _sync_world() -> void:
	for i in gs.unlocked - 1:
		_open_door(i, false)
	for z in 6:
		var ts := Zones.types(z)
		for j in ts.size():
			(boards[z][j] as Board).set_count(int(gs.board_counts[z][ts[j]]))
		_update_pile(z)
		piles[z].set_mystery(gs.pending_mystery.has(z))


func _update_pile(z: int) -> void:
	piles[z].set_fraction(float(pile_remaining(z)) / Zones.size(z))


# ================================================================ HUD

func _make_label(parent: Node, size: int, color: Color) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = maxi(4, int(size / 5))
	ls.outline_color = Color(0.12, 0.07, 0.16)
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Hud"
	add_child(layer)

	counter_label = _make_label(layer, 60, Color(1.0, 0.85, 0.4))
	counter_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	counter_label.offset_top = 8
	counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_label = _make_label(layer, 20, Color(1, 1, 1))
	sub_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	sub_label.offset_top = 84
	sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	money_label = _make_label(layer, 38, Color(0.55, 1.0, 0.6))
	money_label.position = Vector2(22, 12)
	rec_label = _make_label(layer, 22, Color(0.55, 1.0, 0.8))
	rec_label.position = Vector2(24, 60)
	combo_label = _make_label(layer, 22, Color(1.0, 0.75, 0.35))
	combo_label.position = Vector2(24, 90)
	auto_label = _make_label(layer, 20, Color(0.8, 0.85, 1.0))
	auto_label.position = Vector2(24, 120)

	var cross := ColorRect.new()
	cross.color = Color(1, 1, 1, 0.85)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cross.offset_left = -3
	cross.offset_top = -3
	cross.offset_right = 3
	cross.offset_bottom = 3
	layer.add_child(cross)

	hint_label = _make_label(layer, 24, Color(1, 1, 1))
	hint_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint_label.offset_top = -64
	hint_label.offset_bottom = -30
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hand_label = _make_label(layer, 20, Color(1.0, 0.92, 0.75))
	hand_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hand_label.offset_top = -100
	hand_label.offset_bottom = -70
	hand_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help_label = _make_label(layer, 16, Color(1, 1, 1, 0.75))
	help_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	help_label.offset_left = -420
	help_label.offset_top = -40
	help_label.offset_right = -20
	help_label.offset_bottom = -14
	help_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	help_label.text = "Tab mejoras · 1–6 viajar · Esc pausa"

	toast_label = _make_label(layer, 28, Color(1, 0.95, 0.85))
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	toast_label.offset_top = 130
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.modulate.a = 0.0

	# Nota de Mateo / baúl: tarjeta de papel arriba a la derecha (no bloquea)
	note_card = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.96, 0.79)
	sb.border_color = Color(0.14, 0.09, 0.2)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 8
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	note_card.add_theme_stylebox_override("panel", sb)
	note_card.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	note_card.offset_left = -470
	note_card.offset_right = -20
	note_card.offset_top = 20
	note_card.rotation = deg_to_rad(1.5)
	note_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_card.modulate.a = 0.0
	layer.add_child(note_card)
	note_label = Label.new()
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_label.custom_minimum_size.x = 410
	note_label.add_theme_color_override("font_color", Color(0.23, 0.18, 0.08))
	note_label.add_theme_font_size_override("font_size", 19)
	note_card.add_child(note_label)

	overlay = ColorRect.new()
	overlay.color = Color(0.06, 0.04, 0.09, 0.84)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(overlay)
	overlay_label = _make_label(overlay, 26, Color(1, 0.93, 0.8))
	overlay_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	overlay_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _show_intro() -> void:
	overlay.visible = true
	var head := ""
	if gs.total_sorted() == 0:
		head = "«" + Zones.ZONE_NOTES[0] + "»  —M.\n\n"
	else:
		head = "Bienvenido de vuelta. Quedan %s llaves.\n\n" % fmt(Zones.TOTAL - gs.total_sorted())
	overlay_label.text = head + "WASD moverse · Mouse mirar · Click agarrar / colgar\nTab mejoras · 1–6 viajar entre zonas · Esc pausa\n\nHaz click para empezar"


func _show_pause() -> void:
	paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	overlay.visible = true
	overlay_label.text = "PAUSA\n\nClick para seguir\nM: guardar y volver al menú"


func _finish_game() -> void:
	ending = true
	gs.finished = true
	if not selftest:
		gs.save()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	overlay.visible = true
	sfx.play("chest")
	overlay_label.text = "LA PUERTA DEL FONDO\n\n" + Zones.ENDING + "\n\nTiempo de juego: %s\n\nM: volver al menú" % _fmt_time(gs.play_time)


func _note(text: String, sign_mateo := true) -> void:
	note_label.text = text + ("\n                                                    —M." if sign_mateo else "")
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


func _update_hud() -> void:
	var total := gs.total_sorted()
	counter_label.text = fmt(Zones.TOTAL - total)
	var z := gs.unlocked - 1
	var pct := 100.0 * float(gs.sorted_zone[z]) / Zones.size(z)
	var next := ""
	if gs.unlocked < 6:
		var need := Zones.unlock_at(gs.unlocked) - total
		next = " · próxima zona en %s llaves" % fmt(need) if need > 0 else ""
	sub_label.text = "llaves por ordenar · Zona %d: %s (%d %%)%s" % [z + 1, Zones.zone_name(z), int(pct), next]
	money_label.text = "$ " + fmt(int(gs.money))
	rec_label.text = "◆ %d Recuerdo%s" % [gs.recuerdos, "" if gs.recuerdos == 1 else "s"]
	var cm := combo_mult()
	combo_label.text = ("Racha x%d  (+%d %%)" % [combo, int((cm - 1.0) * 100.0)]) if combo > 1 and cm > 1.0 else ""
	auto_label.text = ("Máquinas: +%s llaves/min" % fmt(int(auto_rate()))) if auto_rate() > 0 else ""
	if hand.is_empty():
		hand_label.text = "Manos vacías (capacidad %d)" % hand_cap()
	else:
		var counts := {}
		for k in hand:
			counts[k.x] = int(counts.get(k.x, 0)) + 1
		var parts: PackedStringArray = []
		for t in counts:
			parts.append("%d %s" % [counts[t], KF.type_name(t)])
		hand_label.text = "En la mano: %s  (%d/%d)" % [", ".join(parts), hand.size(), hand_cap()]


func _toast(text: String) -> void:
	toast_label.text = text
	if _toast_tween:
		_toast_tween.kill()
	toast_label.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.4)
	_toast_tween.tween_property(toast_label, "modulate:a", 0.0, 0.5)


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
		if save_t > 10.0 and not selftest:
			save_t = 0.0
			gs.save()
	hud_t += delta
	if hud_t > 0.1:
		hud_t = 0.0
		_update_hud()
	if overlay.visible or panel.visible:
		hint_label.text = ""
		return
	var t := _target()
	if t.is_empty():
		hint_label.text = ""
	elif t["kind"] == "pile":
		var p: Pile = t["node"].get_meta("pile")
		if pile_remaining(p.zone) <= 0:
			hint_label.text = "Montaña vacía"
		else:
			hint_label.text = "Click: agarrar llaves" if hand.size() < hand_cap() else "Manos llenas: ve a un tablero"
	elif t["kind"] == "final":
		hint_label.text = "La Puerta del Fondo (se abre con la última mejora de Oficio)"
	else:
		var b: Board = t["node"].get_meta("board")
		var n := _count_for(b.type_idx)
		if hand.is_empty():
			hint_label.text = "Tablero %s" % KF.type_name(b.type_idx)
		elif n > 0:
			hint_label.text = "Click: colgar %d en %s" % [n, KF.type_name(b.type_idx)]
		else:
			hint_label.text = "No tienes llaves %s" % KF.type_name(b.type_idx)


func _count_for(t: int) -> int:
	var n := 0
	for k in hand:
		if k.x == t or k.x == KF.MYSTERY:
			n += 1
	return n


func _unhandled_input(event: InputEvent) -> void:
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
	if not selftest:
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
	if player.global_position.distance_to(piles[z].global_position) > 45.0:
		return
	var p := piles[z]
	var b: Board = boards[z][rng.randi() % boards[z].size()]
	var mi := MeshInstance3D.new()
	mi.mesh = KF.key_mesh()
	mi.material_override = KF.solid_material(b.type_idx)
	add_child(mi)
	var a := rng.randf() * TAU
	mi.global_position = p.global_position + Vector3(cos(a) * p.radius * 0.4, p.height * 0.7, sin(a) * p.radius * 0.4)
	var target := b.global_transform * Transform3D(Basis.IDENTITY, Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(0.8, 2.2), 0.1))
	cosmetic += 1
	var mid := (mi.global_position + target.origin) / 2.0 + Vector3(0, 2.0, 0)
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
	_note(head + "\n\n" + txt, false)


func _check_unlock() -> void:
	while gs.unlocked < 6 and gs.total_sorted() >= Zones.unlock_at(gs.unlocked):
		gs.unlocked += 1
		var z := gs.unlocked - 1
		_open_door(z - 1, true)
		sfx.play("door")
		_toast("¡Se abrió la Zona %d: %s!" % [z + 1, Zones.zone_name(z)])
		_note("Por el tubo llega una nota:\n\n" + Zones.ZONE_NOTES[z])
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


# ================================================================ pruebas y capturas
# Godot --headless --path . main.tscn -- --selftest
# Godot --path . main.tscn -- --shot=archivo.png --pose=start|boards|panel|zone3

func _handle_cmdline() -> void:
	if selftest:
		await _selftest()
		return
	var shot := ""
	var pose := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
		elif a.begins_with("--pose="):
			pose = a.substr(7)
	if shot == "":
		return
	overlay.visible = false
	started = true
	match pose:
		"boards":
			for j in 2:
				var b: Board = boards[0][j]
				b.set_count(37 + j * 23)
			gs.money = 63
			hand = [Vector2i(0, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(KF.MYSTERY, 0)]
			_refresh_hand()
			player.teleport(Vector3(1.0, 0.1, 1.2))
			player.rotation.y = 0.2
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
	_update_hud()
	for i in 70:
		await get_tree().process_frame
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
