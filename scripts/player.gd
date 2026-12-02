extends CharacterBody3D
## Jugador en primera persona: WASD + mouse.

var speed := 4.2
var sensitivity := 0.0025
var cam: Camera3D
var ray: RayCast3D
var hand: Node3D
var _pitch := 0.0


func _ready() -> void:
	sensitivity = load("res://scripts/game_state.gd").mouse_sens
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	col.shape = cap
	col.position.y = 0.85
	add_child(col)

	cam = Camera3D.new()
	cam.position.y = 1.6
	cam.fov = 75.0
	add_child(cam)
	cam.current = true

	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -3.2)
	ray.add_exception(self)
	cam.add_child(ray)

	hand = Node3D.new()
	hand.position = Vector3(0.36, -0.3, -0.6)
	cam.add_child(hand)


func set_reach(r: float) -> void:
	ray.target_position = Vector3(0, 0, -r)


func teleport(pos: Vector3) -> void:
	global_position = pos
	rotation.y = 0.0
	_pitch = 0.0
	cam.rotation.x = 0.0
	velocity = Vector3.ZERO


## Para las animaciones (intro): mirar hacia (yaw, pitch) en radianes.
func set_look(v: Vector2) -> void:
	rotation.y = v.x
	_pitch = v.y
	cam.rotation.x = v.y


func get_look() -> Vector2:
	return Vector2(rotation.y, _pitch)


var frozen := false


func _unhandled_input(event: InputEvent) -> void:
	if frozen:
		return
	var mm := event as InputEventMouseMotion
	if mm != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-mm.relative.x * sensitivity)
		_pitch = clampf(_pitch - mm.relative.y * sensitivity, -1.4, 1.4)
		cam.rotation.x = _pitch


func _physics_process(delta: float) -> void:
	if frozen:
		return
	var dir := Vector3.ZERO
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if Input.is_physical_key_pressed(KEY_W):
			dir.z -= 1
		if Input.is_physical_key_pressed(KEY_S):
			dir.z += 1
		if Input.is_physical_key_pressed(KEY_A):
			dir.x -= 1
		if Input.is_physical_key_pressed(KEY_D):
			dir.x += 1
	dir = transform.basis * dir
	dir.y = 0
	dir = dir.normalized()
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if is_on_floor():
		velocity.y = -0.1
	else:
		velocity.y -= 9.8 * delta
	move_and_slide()
