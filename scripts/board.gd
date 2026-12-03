extends Node3D
## Tablero de ganchos (pegboard) para un tipo de llave. Al llenarse se archiva: aparece una
## caja más en la pila de "archivados" al lado y el tablero queda vacío.

signal filled(board)

const KF = preload("res://scripts/key_factory.gd")
const UI = preload("res://scripts/ui.gd")
const T = preload("res://scripts/i18n.gd")
const COLS := 16
const ROWS := 6
const CAP := COLS * ROWS
const W := 2.7
const H := 2.3
const MAX_CRATES := 14

static var _peg_tex: ImageTexture = null

var zone := 0
var type_idx := 0
var count := 0          # llaves colgadas en total en este tablero
var _reserved := 0      # llaves en el aire hacia este tablero
var _mm: MultiMesh
var _crates: MultiMesh
var _name: Label3D
var _num: Label3D
var _arch: Label3D
var _panel: Node3D
var _fill: MeshInstance3D
var _sign_mat: StandardMaterial3D
var _highlight := false
var _lamp: OmniLight3D
var _lamp_mat: StandardMaterial3D


## Para que la intro prenda esta lámpara junto con las del cobertizo.
func lamp_info() -> Dictionary:
	if _lamp == null:
		return {}
	return {"light": _lamp, "mat": _lamp_mat, "energy": 1.3, "emission": 3.0, "pos": global_position + Vector3(0, 3.3, 0), "zone": 0}
var _t := 0.0


func setup(z: int, t: int) -> void:
	zone = z
	type_idx = t


static func _pegboard() -> ImageTexture:
	if _peg_tex == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
		img.fill(Color(0.74, 0.58, 0.40))
		for y in 64:
			for x in 64:
				var d := Vector2(x % 16 - 7.5, y % 16 - 7.5).length()
				if d < 2.6:
					img.set_pixel(x, y, Color(0.16, 0.1, 0.06))
				elif d < 3.6:
					img.set_pixel(x, y, Color(0.6, 0.45, 0.3))
		img.generate_mipmaps()
		_peg_tex = ImageTexture.create_from_image(img)
	return _peg_tex


func _ready() -> void:
	var col := KF.type_color(type_idx)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.25, 0.15, 0.09)
	dark.roughness = 0.8

	_panel = Node3D.new()
	add_child(_panel)
	# Pegboard
	var peg := StandardMaterial3D.new()
	peg.albedo_texture = _pegboard()
	peg.uv1_scale = Vector3(W / 0.6, H / 0.6, 1)
	peg.roughness = 0.9
	var back := StandardMaterial3D.new()
	back.albedo_color = Color(0.55, 0.42, 0.28)
	_add_box(Vector3(W, H, 0.05), Vector3(0, 1.45, -0.05), back, _panel)
	var face := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(W, H)
	face.mesh = q
	face.material_override = peg
	face.position = Vector3(0, 1.45, -0.02)
	_panel.add_child(face)
	# Marco
	for x in [-W / 2.0 - 0.06, W / 2.0 + 0.06]:
		_add_box(Vector3(0.14, H + 0.25, 0.14), Vector3(x, 1.45, -0.02), dark, _panel)
	for y in [1.45 - H / 2.0 - 0.06, 1.45 + H / 2.0 + 0.06]:
		_add_box(Vector3(W + 0.25, 0.14, 0.14), Vector3(0, y, -0.02), dark, _panel)
	# Patas
	for x in [-W / 2.0 + 0.1, W / 2.0 - 0.1]:
		_add_box(Vector3(0.12, 0.35, 0.12), Vector3(x, 0.17, -0.02), dark)
		_add_box(Vector3(0.14, 0.08, 0.9), Vector3(x, 0.04, -0.02), dark)

	# Letrero esmaltado del tipo, con una llave de muestra
	_sign_mat = StandardMaterial3D.new()
	_sign_mat.albedo_color = col
	_sign_mat.metallic = 0.25
	_sign_mat.roughness = 0.35
	_sign_mat.emission_enabled = true
	_sign_mat.emission = col
	_sign_mat.emission_energy_multiplier = 0.0
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.97, 0.94, 0.86)
	white.roughness = 0.4
	_add_box(Vector3(2.3, 0.62, 0.06), Vector3(0, 2.98, 0.0), white, _panel)
	_add_box(Vector3(2.18, 0.5, 0.08), Vector3(0, 2.98, 0.0), _sign_mat, _panel)
	var sample := MeshInstance3D.new()
	sample.mesh = KF.key_mesh()
	sample.material_override = KF.solid_material(type_idx)
	sample.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2).scaled(Vector3.ONE * 1.1), Vector3(-0.98, 2.98, 0.07))
	_panel.add_child(sample)
	_name = _label3d(T.t(KF.type_name(type_idx)).to_upper(), 76, UI.CREAM, Vector3(0.12, 2.98, 0.05), UI.display())
	_panel.add_child(_name)

	# Barra de progreso y contador
	_add_box(Vector3(W - 0.2, 0.16, 0.04), Vector3(0, 0.42, 0.01), dark, _panel)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = col
	fm.emission_enabled = true
	fm.emission = col
	fm.emission_energy_multiplier = 0.35
	_fill = _add_box(Vector3(W - 0.28, 0.1, 0.05), Vector3(0, 0.42, 0.02), fm, _panel)
	_num = _label3d("", 64, UI.CREAM, Vector3(0, 0.66, 0.05), UI.numbers())
	_panel.add_child(_num)

	# Ganchos
	var hook_mm := MultiMesh.new()
	hook_mm.transform_format = MultiMesh.TRANSFORM_3D
	var hook := CylinderMesh.new()
	hook.top_radius = 0.012
	hook.bottom_radius = 0.012
	hook.height = 0.09
	hook.radial_segments = 6
	hook.rings = 1
	hook_mm.mesh = hook
	hook_mm.instance_count = CAP
	for i in CAP:
		hook_mm.set_instance_transform(i, Transform3D(Basis(Vector3.RIGHT, PI / 2), _hook_pos(i)))
	var hook_mi := MultiMeshInstance3D.new()
	hook_mi.multimesh = hook_mm
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.75, 0.75, 0.78)
	hm.metallic = 0.8
	hm.roughness = 0.3
	hook_mi.material_override = hm
	_panel.add_child(hook_mi)

	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = KF.key_mesh()
	_mm.instance_count = CAP
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + type_idx + zone * 10
	for i in CAP:
		_mm.set_instance_transform(i, _slot_local(i))
		_mm.set_instance_color(i, col.darkened(rng.randf_range(0.0, 0.2)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.material_override = KF.multimesh_material()
	_panel.add_child(mmi)

	# Cajas de tableros archivados, apiladas a la derecha
	_crates = MultiMesh.new()
	_crates.transform_format = MultiMesh.TRANSFORM_3D
	var cb := BoxMesh.new()
	cb.size = Vector3(0.62, 0.34, 0.5)
	_crates.mesh = cb
	_crates.instance_count = MAX_CRATES
	for i in MAX_CRATES:
		var cx := W / 2.0 + 0.6 + (i % 2) * 0.66
		var cy := 0.17 + int(i / 2) * 0.35
		_crates.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf_range(-0.12, 0.12)), Vector3(cx, cy, 0.1)))
	var crate_mi := MultiMeshInstance3D.new()
	crate_mi.multimesh = _crates
	var cm := StandardMaterial3D.new()
	cm.albedo_color = col.lerp(Color(0.6, 0.45, 0.3), 0.55)
	cm.roughness = 0.8
	crate_mi.material_override = cm
	add_child(crate_mi)
	_arch = _label3d("", 44, UI.CREAM, Vector3(W / 2.0 + 0.93, 0.2, 0.37), UI.display())
	add_child(_arch)

	# Piso pintado del color del tipo, frente al tablero (se ve desde lejos)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = col.lerp(Color(0.45, 0.43, 0.4), 0.35)
	paint.roughness = 0.8
	_add_box(Vector3(W + 0.5, 0.012, 1.7), Vector3(0, 0.008, 1.05), paint)
	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = Color(0.95, 0.92, 0.82)
	stripe.roughness = 0.8
	for sx in [-(W + 0.5) / 2.0, (W + 0.5) / 2.0]:
		_add_box(Vector3(0.07, 0.014, 1.7), Vector3(sx, 0.009, 1.05), stripe)
	_add_box(Vector3(W + 0.57, 0.014, 0.07), Vector3(0, 0.009, 1.9), stripe)
	var floor_lbl := _label3d(T.t(KF.type_name(type_idx)).to_upper(), 120, Color(0.95, 0.92, 0.82), Vector3(0, 0.02, 1.3), UI.display())
	floor_lbl.rotation = Vector3(-PI / 2.0, 0, 0)
	floor_lbl.outline_size = 0
	floor_lbl.modulate.a = 0.75
	add_child(floor_lbl)

	# Lámpara de brazo sobre el tablero
	var arm_m := StandardMaterial3D.new()
	arm_m.albedo_color = Color(0.16, 0.32, 0.27)
	arm_m.metallic = 0.5
	arm_m.roughness = 0.4
	_add_box(Vector3(0.05, 0.5, 0.05), Vector3(0, 3.5, -0.05), arm_m, _panel)
	_add_box(Vector3(0.05, 0.05, 0.55), Vector3(0, 3.73, 0.22), arm_m, _panel)
	var shade := MeshInstance3D.new()
	var shm := CylinderMesh.new()
	shm.top_radius = 0.08
	shm.bottom_radius = 0.26
	shm.height = 0.22
	shm.cap_bottom = false
	shade.mesh = shm
	shade.material_override = arm_m
	shade.position = Vector3(0, 3.62, 0.5)
	shade.rotation.x = 0.5
	_panel.add_child(shade)
	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.albedo_color = Color(1, 0.92, 0.7)
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = Color(1, 0.82, 0.5)
	_lamp_mat.emission_energy_multiplier = 3.0
	var bulb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.14
	bulb.mesh = sm
	bulb.material_override = _lamp_mat
	bulb.position = Vector3(0, 3.55, 0.53)
	_panel.add_child(bulb)
	_lamp = OmniLight3D.new()
	_lamp.position = Vector3(0, 3.3, 0.9)
	_lamp.light_color = Color(1.0, 0.82, 0.55)
	_lamp.light_energy = 1.3
	_lamp.omni_range = 4.2
	_panel.add_child(_lamp)

	var body := StaticBody3D.new()
	body.set_meta("kind", "board")
	body.set_meta("board", self)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(W + 0.3, 3.3, 0.4)
	cs.shape = bs
	cs.position = Vector3(0, 1.65, 0)
	body.add_child(cs)
	add_child(body)
	_refresh()


func _label3d(text: String, size: int, color: Color, pos: Vector3, font: Font) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = size
	l.pixel_size = 0.0035
	l.outline_size = 14
	l.modulate = color
	l.outline_modulate = UI.INK
	l.position = pos
	return l


func _add_box(size: Vector3, pos: Vector3, mat: Material, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	(parent if parent != null else self).add_child(mi)
	return mi


func _hook_pos(i: int) -> Vector3:
	var s := i % CAP
	var c := s % COLS
	var r := int(s / COLS)
	return Vector3(-1.12 + c * 0.15, 2.38 - r * 0.3, 0.04)


func _slot_local(i: int) -> Transform3D:
	var b := Basis(Vector3(0, 0, 1), -PI / 2) * Basis(Vector3(1, 0, 0), PI / 2)
	b = b.scaled(Vector3.ONE * 0.8)
	return Transform3D(b, _hook_pos(i) + Vector3(0, -0.06, 0.04))


## Reserva el siguiente gancho libre y devuelve su transform global (para la animación).
func reserve_slot() -> Transform3D:
	var t := global_transform * _slot_local((count + _reserved) % CAP)
	_reserved += 1
	return t


## Llega una llave a mano (después de volar). Devuelve true si el tablero se llenó.
func add_key() -> bool:
	_reserved = maxi(0, _reserved - 1)
	count += 1
	_refresh()
	if count % CAP == 0:
		_archive_fx()
		filled.emit(self)
		return true
	return false


## Suma muchas llaves de golpe (máquinas). Devuelve cuántos tableros se completaron.
func add_bulk(n: int) -> int:
	if n <= 0:
		return 0
	var before := int(count / CAP)
	count += n
	_refresh()
	var done := int(count / CAP) - before
	if done > 0:
		_archive_fx()
	return done


func set_count(n: int) -> void:
	count = n
	_refresh()


## Brilla cuando llevas llaves de este tipo en la mano.
func set_highlight(on: bool) -> void:
	_highlight = on
	if not on and _sign_mat != null:
		_sign_mat.emission_energy_multiplier = 0.0


## Marca de pedido: un cartelito rojo que flota arriba del tablero mientras un vecino espera.
var _order_tag: Label3D


func set_order(on: bool) -> void:
	if on and _order_tag == null:
		_order_tag = _label3d(T.t("¡PEDIDO!"), 150, Color(1.0, 0.35, 0.28), Vector3(0.1, 3.75, 0.08), UI.display())
		_order_tag.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		_order_tag.outline_size = 30
		_order_tag.no_depth_test = true
		_order_tag.render_priority = 5
		_order_tag.outline_modulate = Color(0.14, 0.06, 0.08)
		add_child(_order_tag)
	if _order_tag:
		_order_tag.visible = on

func _process(delta: float) -> void:
	if _order_tag and _order_tag.visible:
		_order_tag.position.y = 3.75 + sin(Time.get_ticks_msec() / 260.0) * 0.06
	if _highlight:
		_t += delta
		_sign_mat.emission_energy_multiplier = 0.45 + 0.35 * sin(_t * 6.0)


func _refresh() -> void:
	if _mm == null:
		return
	var on_board := count % CAP
	_mm.visible_instance_count = on_board
	var archived := int(count / CAP)
	_crates.visible_instance_count = mini(archived, MAX_CRATES)
	_num.text = "%d / %d" % [on_board, CAP]
	_arch.text = ("× %d" % archived) if archived > 0 else ""
	var f := float(on_board) / CAP
	_fill.scale.x = maxf(0.001, f)
	_fill.position.x = -(W - 0.28) * (1.0 - f) / 2.0


func _archive_fx() -> void:
	var tw := create_tween()
	tw.tween_property(_panel, "scale", Vector3(1.05, 1.05, 1.0), 0.08)
	tw.tween_property(_panel, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
