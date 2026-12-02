extends Node3D
## Tablero de ganchos para un tipo de llave. Al llenarse se archiva y queda vacío.

signal filled(board)

const KF = preload("res://scripts/key_factory.gd")
const COLS := 16
const ROWS := 6
const CAP := COLS * ROWS

var zone := 0
var type_idx := 0
var count := 0          # llaves colgadas en total en este tablero
var _reserved := 0      # llaves en el aire hacia este tablero
var _mm: MultiMesh
var _label: Label3D
var _sub: Label3D
var _panel: MeshInstance3D


func setup(z: int, t: int) -> void:
	zone = z
	type_idx = t


func _ready() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.26, 0.15)
	wood.roughness = 0.85
	_panel = _add_box(Vector3(2.5, 2.2, 0.08), Vector3(0, 1.38, -0.04), wood)
	_add_box(Vector3(0.12, 2.6, 0.12), Vector3(-1.3, 1.3, -0.06), wood)
	_add_box(Vector3(0.12, 2.6, 0.12), Vector3(1.3, 1.3, -0.06), wood)

	var plate := StandardMaterial3D.new()
	plate.albedo_color = KF.type_color(type_idx)
	plate.metallic = 0.3
	plate.roughness = 0.4
	_add_box(Vector3(1.7, 0.34, 0.06), Vector3(0, 2.68, 0.0), plate)

	_label = Label3D.new()
	_label.font_size = 72
	_label.pixel_size = 0.0035
	_label.outline_size = 14
	_label.modulate = Color(0.14, 0.09, 0.2)
	_label.outline_modulate = Color(1, 1, 1, 0.9)
	_label.position = Vector3(0, 2.68, 0.04)
	add_child(_label)
	_sub = Label3D.new()
	_sub.font_size = 48
	_sub.pixel_size = 0.0035
	_sub.outline_size = 10
	_sub.modulate = Color(1, 0.93, 0.8)
	_sub.outline_modulate = Color(0.14, 0.09, 0.2)
	_sub.position = Vector3(0, 0.12, 0.06)
	add_child(_sub)

	var hook_mm := MultiMesh.new()
	hook_mm.transform_format = MultiMesh.TRANSFORM_3D
	var hook := CylinderMesh.new()
	hook.top_radius = 0.012
	hook.bottom_radius = 0.012
	hook.height = 0.08
	hook.radial_segments = 6
	hook.rings = 1
	hook_mm.mesh = hook
	hook_mm.instance_count = CAP
	for i in CAP:
		hook_mm.set_instance_transform(i, Transform3D(Basis(Vector3.RIGHT, PI / 2), _hook_pos(i)))
	var hook_mi := MultiMeshInstance3D.new()
	hook_mi.multimesh = hook_mm
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.2, 0.18, 0.2)
	hm.metallic = 0.6
	hook_mi.material_override = hm
	add_child(hook_mi)

	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = KF.key_mesh()
	_mm.instance_count = CAP
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + type_idx + zone * 10
	for i in CAP:
		_mm.set_instance_transform(i, _slot_local(i))
		_mm.set_instance_color(i, KF.type_color(type_idx).darkened(rng.randf_range(0.0, 0.2)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.material_override = KF.multimesh_material()
	add_child(mmi)

	var body := StaticBody3D.new()
	body.set_meta("kind", "board")
	body.set_meta("board", self)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.6, 2.6, 0.35)
	cs.shape = bs
	cs.position = Vector3(0, 1.5, 0)
	body.add_child(cs)
	add_child(body)
	_refresh()


func _add_box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi


func _hook_pos(i: int) -> Vector3:
	var s := i % CAP
	var c := s % COLS
	var r := int(s / COLS)
	return Vector3(-1.05 + c * 0.14, 2.3 - r * 0.33, 0.04)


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


func _refresh() -> void:
	if _mm == null:
		return
	_mm.visible_instance_count = count % CAP
	_label.text = KF.type_name(type_idx)
	var archived := int(count / CAP)
	_sub.text = "%d colgadas" % count if archived == 0 else "%d colgadas · %d tableros archivados" % [count, archived]


func _archive_fx() -> void:
	var tw := create_tween()
	tw.tween_property(_panel, "scale", Vector3(1.06, 1.06, 1.0), 0.08)
	tw.tween_property(_panel, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
