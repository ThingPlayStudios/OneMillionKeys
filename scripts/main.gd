extends Node3D
## Prototipo de la Zona 1: agarrar llaves del montón y colgarlas en el tablero de su tipo.

const KF = preload("res://scripts/key_factory.gd")
const Pile = preload("res://scripts/pile.gd")
const Board = preload("res://scripts/board.gd")
const Player = preload("res://scripts/player.gd")

const ZONE_TOTAL := 2000
const COMBO_TIMEOUT := 6.0

var remaining := ZONE_TOTAL  # llaves sin ordenar (montón + mano + en el aire)
var in_hand: Array[int] = []
var flying := 0
var money := 0.0
var combo := 0
var carry := 1
var pay_mult := 1.0
var last_hang := 0.0
var zone_done := false

var upgrades: Array[Dictionary] = [
	{"name": "Manos grandes", "desc": "+1 llave por viaje", "cost": 12.0, "growth": 1.55, "level": 0, "max": 9},
	{"name": "Pies ligeros", "desc": "+12 % velocidad", "cost": 25.0, "growth": 1.6, "level": 0, "max": 5},
	{"name": "Buen pago", "desc": "+25 % por llave", "cost": 40.0, "growth": 1.7, "level": 0, "max": 5},
]

var pile: Pile
var boards: Array[Board] = []
var player: Player
var rng := RandomNumberGenerator.new()

var counter_label: Label
var sub_label: Label
var money_label: Label
var combo_label: Label
var hint_label: Label
var hand_label: Label
var upgrades_label: Label
var toast_label: Label
var overlay: ColorRect
var overlay_label: Label
var _toast_tween: Tween
var _mats: Dictionary = {}


func _ready() -> void:
	rng.randomize()
	_build_world()
	pile = Pile.new()
	pile.position = Vector3(0, 0, -2)
	add_child(pile)
	for i in KF.TYPES.size():
		var b := Board.new()
		b.setup(i)
		b.position = Vector3(-3.6 + i * 3.6, 0, -8.5)
		add_child(b)
		boards.append(b)
	player = Player.new()
	player.position = Vector3(0, 0.1, 7)
	add_child(player)
	_build_hud()
	_show_overlay("[b]Nota de Don Mateo[/b]")
	_update_hud()
	_handle_cmdline()


# ---------------------------------------------------------------- mundo

func _mat(c: Color, rough := 0.85) -> StandardMaterial3D:
	var key := "%s_%s" % [c.to_html(), rough]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		_mats[key] = m
	return _mats[key]


func _box(size: Vector3, pos: Vector3, col: Color, rot := Vector3.ZERO, collide := true) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation = rot
	add_child(body)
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
	env.fog_density = 0.025
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var wood := Color(0.55, 0.36, 0.22)
	var dark := Color(0.30, 0.19, 0.12)
	var wall := Color(0.62, 0.48, 0.40)
	# Piso y tablones
	_box(Vector3(20, 0.2, 32), Vector3(0, -0.1, 0), wood)
	for i in 34:
		_box(Vector3(0.03, 0.01, 32), Vector3(-9.9 + i * 0.6, 0.0, 0), dark, Vector3.ZERO, false)
	# Paredes bajas y hastiales
	_box(Vector3(0.3, 2.0, 32), Vector3(-10.15, 1.0, 0), wall)
	_box(Vector3(0.3, 2.0, 32), Vector3(10.15, 1.0, 0), wall)
	_box(Vector3(20.6, 7.4, 0.3), Vector3(0, 3.7, -16.15), wall)
	_box(Vector3(20.6, 7.4, 0.3), Vector3(0, 3.7, 16.15), wall)
	# Techo a dos aguas
	var ang := atan2(5.0, 10.0)
	_box(Vector3(11.6, 0.25, 32.6), Vector3(-5, 4.62, 0), Color(0.40, 0.27, 0.18), Vector3(0, 0, ang))
	_box(Vector3(11.6, 0.25, 32.6), Vector3(5, 4.62, 0), Color(0.40, 0.27, 0.18), Vector3(0, 0, -ang))
	# Vigas
	for z in range(-15, 16, 3):
		_box(Vector3(11.2, 0.28, 0.22), Vector3(-5, 4.35, z), dark, Vector3(0, 0, ang), false)
		_box(Vector3(11.2, 0.28, 0.22), Vector3(5, 4.35, z), dark, Vector3(0, 0, -ang), false)
		_box(Vector3(8.4, 0.22, 0.2), Vector3(0, 4.9, z), dark, Vector3.ZERO, false)
	_box(Vector3(0.3, 0.3, 32), Vector3(0, 6.85, 0), dark, Vector3.ZERO, false)

	# Ventana redonda (luz de luna)
	var win := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.1
	disc.bottom_radius = 1.1
	disc.height = 0.05
	win.mesh = disc
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.55, 0.7, 1.0)
	wm.emission_enabled = true
	wm.emission = Color(0.45, 0.62, 1.0)
	wm.emission_energy_multiplier = 1.6
	win.material_override = wm
	win.rotation = Vector3(PI / 2, 0, 0)
	win.position = Vector3(0, 4.4, -15.98)
	add_child(win)
	_box(Vector3(0.12, 2.3, 0.1), Vector3(0, 4.4, -15.94), dark, Vector3.ZERO, false)
	_box(Vector3(2.3, 0.12, 0.1), Vector3(0, 4.4, -15.94), dark, Vector3.ZERO, false)

	# Cajas, un ropero viejo y el tubo neumático de Mateo
	var crates := [
		[Vector3(1.2, 1.0, 1.0), Vector3(-8.6, 0.5, -6)], [Vector3(0.8, 0.7, 0.8), Vector3(-8.4, 1.35, -6.1)],
		[Vector3(1.0, 0.9, 1.0), Vector3(8.5, 0.45, 2)], [Vector3(1.4, 1.1, 1.0), Vector3(8.3, 0.55, -11)],
		[Vector3(0.9, 0.8, 0.9), Vector3(-7.8, 0.4, 9)], [Vector3(1.6, 2.2, 0.8), Vector3(6.5, 1.1, -14.8)],
	]
	for c in crates:
		_box(c[0], c[1], Color(0.48, 0.33, 0.2))
	var tube := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.12
	cyl.bottom_radius = 0.12
	cyl.height = 4.0
	tube.mesh = cyl
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.85, 0.65, 0.3)
	brass.metallic = 0.7
	brass.roughness = 0.3
	tube.material_override = brass
	tube.position = Vector3(-9.6, 2.6, 4)
	add_child(tube)

	# Focos colgantes
	for p in [Vector3(0, 3.6, -3), Vector3(0, 3.6, 6), Vector3(0, 3.6, -11)]:
		var light := OmniLight3D.new()
		light.position = p
		light.light_color = Color(1.0, 0.78, 0.5)
		light.light_energy = 2.4
		light.omni_range = 13.0
		light.shadow_enabled = p.z == -3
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
		_box(Vector3(0.02, 3.0, 0.02), p + Vector3(0, 1.7, 0), Color(0.1, 0.1, 0.1), Vector3.ZERO, false)


# ---------------------------------------------------------------- HUD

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
	add_child(layer)

	counter_label = _make_label(layer, 60, Color(1.0, 0.85, 0.4))
	counter_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	counter_label.offset_top = 8
	counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	sub_label = _make_label(layer, 20, Color(1, 1, 1))
	sub_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	sub_label.offset_top = 84
	sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_label.text = "llaves por ordenar · Zona 1: El ático"

	money_label = _make_label(layer, 38, Color(0.55, 1.0, 0.6))
	money_label.position = Vector2(22, 14)
	combo_label = _make_label(layer, 22, Color(1.0, 0.75, 0.35))
	combo_label.position = Vector2(24, 62)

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
	hand_label.offset_left = 520
	hand_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	upgrades_label = _make_label(layer, 18, Color(1, 1, 1))
	upgrades_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	upgrades_label.offset_left = 22
	upgrades_label.offset_top = -150
	upgrades_label.offset_right = 520
	upgrades_label.offset_bottom = -16
	upgrades_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

	toast_label = _make_label(layer, 28, Color(1, 0.95, 0.85))
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	toast_label.offset_top = 130
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.modulate.a = 0.0

	overlay = ColorRect.new()
	overlay.color = Color(0.06, 0.04, 0.09, 0.82)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(overlay)
	overlay_label = _make_label(overlay, 26, Color(1, 0.93, 0.8))
	overlay_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	overlay_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _show_overlay(_kind: String) -> void:
	overlay.visible = true
	if zone_done:
		overlay_label.text = "¡ZONA 1 ORDENADA!\n\n«Nada mal, muchacho. Detrás del ropero hay una puerta.\nNo me preguntes desde cuándo está ahí.»  —M.\n\n(Fin del prototipo · Esc para salir del mouse)"
	else:
		overlay_label.text = "«Muchacho: hoy te toca el depósito del ático.\nSon unas poquitas llaves, nada más.\nCuelga cada una en el tablero de su tipo.»  —M.\n\nWASD moverse · Mouse mirar · Click agarrar / colgar\n1 2 3 comprar mejoras · Esc soltar el mouse\n\nHaz click para empezar"


func _fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	return out


func _update_hud() -> void:
	counter_label.text = _fmt(remaining)
	money_label.text = "$ " + _fmt(int(money))
	combo_label.text = ("Racha x%d  (+%d %%)" % [combo, int(_combo_bonus() * 100)]) if combo > 1 else ""
	var lines: PackedStringArray = []
	for i in upgrades.size():
		var u: Dictionary = upgrades[i]
		if u["level"] >= u["max"]:
			lines.append("[%d] %s  (máx.)" % [i + 1, u["name"]])
		else:
			var cost := _cost(u)
			var mark := "✓ " if money >= cost else ""
			lines.append("[%d] %s%s — %s · $%s" % [i + 1, mark, u["name"], u["desc"], _fmt(int(cost))])
	upgrades_label.text = "\n".join(lines)
	if in_hand.is_empty():
		hand_label.text = "Manos vacías (capacidad %d)" % carry
	else:
		var counts := {}
		for k in in_hand:
			counts[k] = int(counts.get(k, 0)) + 1
		var parts: PackedStringArray = []
		for k in counts:
			parts.append("%d %s" % [counts[k], KF.type_name(k)])
		hand_label.text = "En la mano: %s  (%d/%d)" % [", ".join(parts), in_hand.size(), carry]


func _toast(text: String) -> void:
	toast_label.text = text
	if _toast_tween:
		_toast_tween.kill()
	toast_label.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.2)
	_toast_tween.tween_property(toast_label, "modulate:a", 0.0, 0.5)


# ---------------------------------------------------------------- juego

func _pile_count() -> int:
	return remaining - in_hand.size() - flying


func _combo_bonus() -> float:
	return 0.05 * mini(combo, 20)


func _cost(u: Dictionary) -> float:
	return floorf(float(u["cost"]) * pow(float(u["growth"]), int(u["level"])))


func _target() -> Dictionary:
	if player == null or not player.ray.is_colliding():
		return {}
	var c := player.ray.get_collider()
	if c == null or not c.has_meta("kind"):
		return {}
	return {"kind": c.get_meta("kind"), "node": c}


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if combo > 0 and now - last_hang > COMBO_TIMEOUT:
		combo = 0
		_update_hud()
	if overlay.visible:
		hint_label.text = ""
		return
	var t := _target()
	if t.is_empty():
		hint_label.text = ""
	elif t["kind"] == "pile":
		hint_label.text = "Click: agarrar llaves" if in_hand.size() < carry else "Manos llenas: ve a un tablero"
	else:
		var b: Board = t["node"].get_meta("board")
		var n := in_hand.count(b.type_idx)
		if in_hand.is_empty():
			hint_label.text = "Tablero %s" % KF.type_name(b.type_idx)
		elif n > 0:
			hint_label.text = "Click: colgar %d en %s" % [n, KF.type_name(b.type_idx)]
		else:
			hint_label.text = "No tienes llaves %s" % KF.type_name(b.type_idx)


func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			if not zone_done:
				overlay.visible = false
			return
		_interact()
		return
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo:
		match k.physical_keycode:
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_1:
				_buy(0)
			KEY_2:
				_buy(1)
			KEY_3:
				_buy(2)
			KEY_F9:
				money += 500
				_update_hud()
				_toast("(debug) +$500")


func _interact() -> void:
	if zone_done:
		return
	var t := _target()
	if t.is_empty():
		return
	if t["kind"] == "pile":
		_grab()
	else:
		_hang(t["node"].get_meta("board"))


func _grab() -> void:
	var space := carry - in_hand.size()
	if space <= 0:
		_toast("Tienes las manos llenas")
		return
	var n := mini(space, _pile_count())
	if n <= 0:
		return
	for i in n:
		in_hand.append(rng.randi() % KF.TYPES.size())
	_refresh_hand()
	_update_pile()
	_update_hud()


func _hang(b: Board) -> void:
	if in_hand.is_empty():
		_toast("Primero agarra llaves del montón")
		return
	var keep: Array[int] = []
	var matching := 0
	for k in in_hand:
		if k == b.type_idx:
			matching += 1
		else:
			keep.append(k)
	if matching == 0:
		combo = 0
		_toast("Esa no va ahí: fíjate en el color")
		_update_hud()
		return
	in_hand = keep
	_refresh_hand()
	for i in matching:
		_fly_key(b, i * 0.07)
	_update_hud()


func _fly_key(b: Board, delay: float) -> void:
	flying += 1
	var mi := MeshInstance3D.new()
	mi.mesh = KF.key_mesh()
	mi.material_override = KF.solid_material(b.type_idx)
	add_child(mi)
	mi.global_transform = player.hand.global_transform
	var target := b.reserve_slot()
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(mi, "global_transform", target, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_landed.bind(mi, b))


func _landed(mi: MeshInstance3D, b: Board) -> void:
	mi.queue_free()
	flying -= 1
	b.add_key()
	remaining -= 1
	combo += 1
	last_hang = Time.get_ticks_msec() / 1000.0
	money += 1.0 * pay_mult * (1.0 + _combo_bonus())
	_update_hud()
	counter_label.modulate = Color(1.7, 1.7, 1.7)
	create_tween().tween_property(counter_label, "modulate", Color.WHITE, 0.25)
	if remaining <= 0 and not zone_done:
		zone_done = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_show_overlay("fin")


func _buy(i: int) -> void:
	var u: Dictionary = upgrades[i]
	if u["level"] >= u["max"]:
		_toast("%s ya está al máximo" % u["name"])
		return
	var cost := _cost(u)
	if money < cost:
		_toast("Te faltan $%s" % _fmt(int(ceil(cost - money))))
		return
	money -= cost
	u["level"] = int(u["level"]) + 1
	match i:
		0:
			carry += 1
		1:
			player.speed *= 1.12
		2:
			pay_mult += 0.25
	_toast("Compraste: %s" % u["name"])
	_update_hud()


func _update_pile() -> void:
	pile.set_fraction(float(_pile_count()) / ZONE_TOTAL)


func _refresh_hand() -> void:
	for c in player.hand.get_children():
		c.queue_free()
	for i in mini(in_hand.size(), 10):
		var mi := MeshInstance3D.new()
		mi.mesh = KF.key_mesh()
		mi.material_override = KF.solid_material(in_hand[i])
		mi.basis = Basis(Vector3.RIGHT, 0.9) * Basis(Vector3.UP, PI / 2 + (i - in_hand.size() / 2.0) * 0.18)
		mi.position = Vector3(i * 0.012, i * 0.008, -i * 0.004)
		mi.scale = Vector3.ONE * 0.55
		player.hand.add_child(mi)


# ---------------------------------------------------------------- capturas (para pruebas)
# Uso: Godot --path . -- --shot=res_o_ruta.png [--pose=boards]

func _handle_cmdline() -> void:
	var shot := ""
	var pose := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
		elif a.begins_with("--pose="):
			pose = a.substr(7)
	if OS.get_cmdline_user_args().has("--selftest"):
		await _selftest()
		return
	if shot == "":
		return
	overlay.visible = false
	if pose == "boards":
		for b in boards:
			for j in 37 + b.type_idx * 11:
				b.reserve_slot()
				b.add_key()
				remaining -= 1
		money = 63
		combo = 7
		carry = 4
		in_hand = [0, 0, 2, 1]
		_refresh_hand()
		_update_pile()
		player.position = Vector3(1.2, 0.1, -4.6)
		player.rotation.y = 0.25
		player.cam.rotation.x = -0.05
	_update_hud()
	for i in 45:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot)
	get_tree().quit()


func _selftest() -> void:
	overlay.visible = false
	var ok := true
	_grab()
	ok = ok and in_hand.size() == 1
	var k := in_hand[0]
	_hang(boards[(k + 1) % boards.size()])  # tablero equivocado
	ok = ok and in_hand.size() == 1 and combo == 0
	_hang(boards[k])
	await get_tree().create_timer(0.6).timeout
	ok = ok and remaining == ZONE_TOTAL - 1 and in_hand.is_empty() and boards[k].count == 1 and money > 0.9
	money = 100
	_buy(0)
	ok = ok and carry == 2 and money == 88
	_grab()
	ok = ok and in_hand.size() == 2
	print("SELFTEST ", "OK" if ok else "FALLO", " remaining=", remaining, " carry=", carry, " money=", money)
	get_tree().quit()