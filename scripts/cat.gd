extends Node3D
## Candado, el gato de Mateo. Duerme, se despierta, camina entre sus lugares favoritos
## y ronronea si lo acaricias (click).

var spots: Array[Vector3] = []     # lugares donde le gusta echarse
var avoid_center := Vector3.ZERO   # la montaña: la rodea en vez de cruzarla
var avoid_radius := 0.0

var _body: Node3D
var _head: Node3D
var _tail: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _state := "sleep"
var _t := 0.0
var _timer := 8.0
var _target := Vector3.ZERO
var _path: Array[Vector3] = []
var _purr := 0.0
var _rng := RandomNumberGenerator.new()
## Llave perdida que trae en la boca para regalártela.
var has_gift := false
var _gift: MeshInstance3D
var _speed := 0.75
var _face := Vector3.ZERO


func _ready() -> void:
	_rng.seed = 1974
	var fur := StandardMaterial3D.new()
	fur.albedo_color = Color(0.92, 0.55, 0.22)
	fur.roughness = 0.95
	var light_fur := StandardMaterial3D.new()
	light_fur.albedo_color = Color(1.0, 0.88, 0.72)
	light_fur.roughness = 0.95
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.1, 0.08, 0.06)
	var pink := StandardMaterial3D.new()
	pink.albedo_color = Color(0.95, 0.55, 0.6)

	_body = Node3D.new()
	add_child(_body)
	_ball(_body, Vector3(0, 0.2, 0), Vector3(0.2, 0.17, 0.34), fur)
	_ball(_body, Vector3(0, 0.15, 0.08), Vector3(0.15, 0.12, 0.2), light_fur)  # panza
	# rayas de gato atigrado
	for k in 3:
		_ball(_body, Vector3(0, 0.33, -0.12 + k * 0.11), Vector3(0.16, 0.035, 0.04), fur.duplicate())
		(_body.get_child(_body.get_child_count() - 1) as MeshInstance3D).material_override.albedo_color = Color(0.7, 0.35, 0.12)
	_head = Node3D.new()
	_head.position = Vector3(0, 0.3, 0.3)
	_body.add_child(_head)
	_ball(_head, Vector3.ZERO, Vector3(0.14, 0.12, 0.13), fur)
	_ball(_head, Vector3(0, -0.03, 0.08), Vector3(0.07, 0.05, 0.06), light_fur)
	for sx: float in [-1.0, 1.0]:
		var ear := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.05
		cm.height = 0.09
		cm.radial_segments = 4
		ear.mesh = cm
		ear.material_override = fur
		ear.position = Vector3(sx * 0.075, 0.1, -0.01)
		ear.rotation = Vector3(0, PI / 4.0, sx * -0.3)
		_head.add_child(ear)
		_ball(_head, Vector3(sx * 0.05, 0.02, 0.11), Vector3(0.018, 0.024, 0.01), dark)  # ojos
	_ball(_head, Vector3(0, -0.01, 0.135), Vector3(0.015, 0.01, 0.01), pink)  # nariz
	# patas
	for p: Vector3 in [Vector3(-0.1, 0, 0.2), Vector3(0.1, 0, 0.2), Vector3(-0.1, 0, -0.2), Vector3(0.1, 0, -0.2)]:
		var leg := Node3D.new()
		leg.position = p + Vector3(0, 0.14, 0)
		_body.add_child(leg)
		_ball(leg, Vector3(0, -0.08, 0), Vector3(0.045, 0.09, 0.045), fur)
		_ball(leg, Vector3(0, -0.15, 0.015), Vector3(0.045, 0.025, 0.055), light_fur)
		_legs.append(leg)
	# cola en segmentos
	var parent: Node3D = _body
	var pos := Vector3(0, 0.24, -0.32)
	for k in 6:
		var seg := Node3D.new()
		seg.position = pos
		parent.add_child(seg)
		_ball(seg, Vector3(0, 0, -0.05), Vector3(0.035, 0.035, 0.06), fur if k < 5 else light_fur)
		_tail.append(seg)
		parent = seg
		pos = Vector3(0, 0, -0.09)

	var body := StaticBody3D.new()
	body.set_meta("kind", "cat")
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.4
	cs.shape = sh
	cs.position.y = 0.25
	body.add_child(cs)
	add_child(body)
	body.collision_layer = 1
	# la llave del regalo (escondida hasta que la trae)
	_gift = MeshInstance3D.new()
	_gift.mesh = load("res://scripts/key_factory.gd").key_mesh()
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(1.0, 0.8, 0.3)
	gm.metallic = 0.5
	gm.roughness = 0.3
	gm.emission_enabled = true
	gm.emission = Color(1.0, 0.7, 0.2)
	gm.emission_energy_multiplier = 0.8
	_gift.material_override = gm
	_gift.scale = Vector3.ONE * 0.55
	_gift.position = Vector3(0.04, -0.06, 0.13)
	_gift.rotation = Vector3(0, 0.3, 0)
	_gift.visible = false
	_head.add_child(_gift)
	_pose_sleep()


func _ball(parent: Node3D, pos: Vector3, scl: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 10
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = m
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)


func place(p: Vector3) -> void:
	position = p
	_target = p


## Sale corriendo con una llave en la boca hacia donde estás.
func bring_gift(to: Vector3, face: Vector3) -> void:
	_face = face
	has_gift = true
	_gift.visible = true
	_speed = 1.6
	_body.rotation.x = 0.0
	_start_walk(to)
	_state = "walk"


## Te da la llave (si la trae). Devuelve true si había regalo.
func take_gift() -> bool:
	if not has_gift:
		return false
	has_gift = false
	_gift.visible = false
	_speed = 0.75
	return true


func pet() -> void:
	_purr = 3.0
	if _state == "walk":
		_state = "sit"
		_timer = 4.0


func purring() -> bool:
	return _purr > 0.0


func _pose_sleep() -> void:
	# hecho bolita: cuerpo bajo, cabeza sobre las patas, cola alrededor
	_body.position.y = -0.08
	_head.position = Vector3(0.08, 0.2, 0.28)
	_head.rotation = Vector3(0.3, 0.5, 0.4)
	for k in _tail.size():
		_tail[k].rotation = Vector3(0, 0.45, 0)
	for leg in _legs:
		leg.rotation.x = -1.3


func _pose_stand() -> void:
	_body.position.y = 0.0
	_head.position = Vector3(0, 0.3, 0.3)
	_head.rotation = Vector3.ZERO
	for leg in _legs:
		leg.rotation.x = 0.0


func _process(delta: float) -> void:
	_t += delta
	_purr = maxf(0.0, _purr - delta)
	_timer -= delta
	match _state:
		"sleep":
			# respira
			var br := 1.0 + sin(_t * 1.6) * 0.03
			_body.scale = Vector3(br, br, 1.0)
			if _timer <= 0.0 and _purr <= 0.0:
				_state = "sit"
				_timer = _rng.randf_range(2.0, 4.0)
				_pose_stand()
		"sit":
			_body.scale = Vector3.ONE
			_body.rotation.x = -0.25
			_head.rotation.y = sin(_t * 0.7) * 0.5
			for k in _tail.size():
				_tail[k].rotation = Vector3(0.25, sin(_t * 2.0 + k * 0.6) * 0.3, 0)
			if _timer <= 0.0:
				_body.rotation.x = 0.0
				if _rng.randf() < 0.6 and not spots.is_empty():
					_start_walk(spots[_rng.randi() % spots.size()])
				else:
					_state = "sleep"
					_timer = _rng.randf_range(18.0, 40.0)
					_pose_sleep()
		"walk":
			_body.scale = Vector3.ONE
			if _path.is_empty():
				if has_gift:
					# se sienta a esperar que le recibas la llave
					_state = "wait"
					_timer = 75.0
				else:
					_state = "sleep"
					_timer = _rng.randf_range(20.0, 45.0)
					_pose_sleep()
			else:
				var to := _path[0] - position
				to.y = 0.0
				if to.length() < 0.15:
					position = _path[0]
					_path.remove_at(0)
				else:
					var dir := to.normalized()
					position += dir * minf(to.length(), _speed * delta)
					var want := atan2(dir.x, dir.z)
					rotation.y = lerp_angle(rotation.y, want, minf(1.0, delta * 6.0))
					for i in _legs.size():
						_legs[i].rotation.x = sin(_t * 11.0 + (PI if i % 3 == 0 else 0.0)) * 0.6
					_body.position.y = absf(sin(_t * 11.0)) * 0.015
					for k in _tail.size():
						_tail[k].rotation = Vector3(-0.35 if k == 0 else 0.15, sin(_t * 3.0 + k * 0.5) * 0.2, 0)
		"wait":
			# sentado con la llave en la boca, moviendo la cola
			_body.scale = Vector3.ONE
			_body.rotation.x = -0.25
			_head.rotation = Vector3(-0.15, sin(_t * 1.3) * 0.15, 0)
			var fd := _face - position
			rotation.y = lerp_angle(rotation.y, atan2(fd.x, fd.z), minf(1.0, delta * 4.0))
			for k in _tail.size():
				_tail[k].rotation = Vector3(0.3, sin(_t * 5.0 + k * 0.7) * 0.45, 0)
			if not has_gift or _timer <= 0.0:
				# se aburrió (o ya te la dio): vuelve a sus cosas
				take_gift()
				_body.rotation.x = 0.0
				_state = "sit"
				_timer = 3.0
	if _purr > 0.0:
		_head.rotation.z = sin(_t * 9.0) * 0.08


func _start_walk(dest: Vector3) -> void:
	_path.clear()
	var from := position
	# si la línea recta cruza la montaña, rodea por el costado más cercano
	if avoid_radius > 0.0:
		var a := Vector2(from.x - avoid_center.x, from.z - avoid_center.z)
		var b := Vector2(dest.x - avoid_center.x, dest.z - avoid_center.z)
		var ab := b - a
		var t := clampf(-a.dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var closest := a + ab * t
		if closest.length() < avoid_radius:
			var side := closest.normalized() if closest.length() > 0.01 else Vector2(1, 0)
			var mid := side * (avoid_radius + 1.0)
			_path.append(Vector3(avoid_center.x + mid.x, dest.y if dest.y < 0.1 else 0.0, avoid_center.z + mid.y))
	# baja al piso primero si estaba en un mueble
	if from.y > 0.05:
		_path.insert(0, Vector3(from.x + 0.5, 0, from.z - 0.5))
	if dest.y > 0.05:
		_path.append(Vector3(dest.x + 0.5, 0, dest.z - 0.5))
	_path.append(dest)
	_state = "walk"
	_pose_stand()
