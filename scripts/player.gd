extends CharacterBody3D
## Jugador en primera persona: WASD + mouse.

var speed := 4.2
const GameState = preload("res://scripts/game_state.gd")
var cam: Camera3D
var ray: RayCast3D
var hand: Node3D
var _pitch := 0.0


func _ready() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	col.shape = cap
	col.position.y = 0.85
	add_child(col)

	cam = Camera3D.new()
	cam.position.y = 1.6
	cam.fov = GameState.fov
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
	_vel_smooth = Vector3.ZERO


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
		rotate_y(-mm.relative.x * GameState.mouse_sens)
		_pitch = clampf(_pitch - mm.relative.y * GameState.mouse_sens * (-1.0 if GameState.invert_y else 1.0), -1.4, 1.4)
		cam.rotation.x = _pitch


func _physics_process(delta: float) -> void:
	if frozen:
		return
	var dir := Vector3.ZERO
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
			dir.z -= 1
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
			dir.z += 1
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			dir.x -= 1
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			dir.x += 1
		# control: palanca izquierda
		var ls := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
		if ls.length() > 0.2:
			dir.x += ls.x
			dir.z += ls.y
	dir = transform.basis * dir
	dir.y = 0
	dir = dir.limit_length(1.0)
	if is_on_floor():
		velocity.y = -0.1
	else:
		velocity.y -= 9.8 * delta
	# Aceleración suave en vez de arrancar y frenar en seco
	# Shift (o apretar la palanca izquierda) para correr: el cuarto crece mucho con las entregas
	running = dir != Vector3.ZERO and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and \
		(Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_STICK))
	var spd := speed * (RUN_MULT if running else 1.0)
	var target := Vector3(dir.x * spd, 0, dir.z * spd)
	var cur := Vector3(_vel_smooth.x, 0, _vel_smooth.z)
	cur = cur.lerp(target, minf(1.0, delta * (12.0 if dir != Vector3.ZERO else 9.0)))
	_vel_smooth = cur
	velocity.x = cur.x
	velocity.z = cur.z
	move_and_slide()


# ---------------------------------------------------------------- sensación (game feel)
var _vel_smooth := Vector3.ZERO
var _bob_t := 0.0
var _shake := 0.0
var _fov_kick := 0.0
var _hand_punch := 0.0
var _run_fov := 0.0
const RUN_MULT := 1.65
## true mientras corres (Shift).
var running := false


## Sacudida de cámara (0.05 = suave, 0.3 = fuerte).
func shake(amount: float) -> void:
	if GameState.motion:
		_shake = maxf(_shake, amount)


func fov_kick(amount := 2.5) -> void:
	_fov_kick = maxf(_fov_kick, amount)


func hand_punch() -> void:
	_hand_punch = 1.0


func _process(delta: float) -> void:
	# control: palanca derecha para mirar (curva suave para apuntar fino)
	if not frozen and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rs := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
		if rs.length() > 0.15:
			rs = rs.normalized() * pow((rs.length() - 0.15) / 0.85, 1.6)
			var k := GameState.mouse_sens / 0.0025 * 2.8 * delta
			rotate_y(-rs.x * k)
			_pitch = clampf(_pitch - rs.y * k * 0.8 * (-1.0 if GameState.invert_y else 1.0), -1.4, 1.4)
			cam.rotation.x = _pitch
	var v := Vector2(velocity.x, velocity.z).length()
	var moving := v > 0.3 and not frozen
	if moving:
		_bob_t += delta * (6.0 + v * 1.2)
	else:
		_bob_t = lerpf(_bob_t, roundf(_bob_t / PI) * PI, minf(1.0, delta * 6.0))
	var amp := clampf(v / maxf(speed, 0.1), 0.0, 1.0) * (1.0 if GameState.motion else 0.0)
	var bob_y := sin(_bob_t * 2.0) * 0.035 * amp
	var bob_x := cos(_bob_t) * 0.025 * amp
	_shake = maxf(0.0, _shake - delta * 2.2)
	var sh := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * _shake * 0.6
	cam.position = Vector3(bob_x, 1.6 + bob_y, 0) + sh
	_fov_kick = lerpf(_fov_kick, 0.0, minf(1.0, delta * 8.0))
	# al correr el campo de visión se abre un poquito (si no apagaste el balanceo por mareo)
	_run_fov = lerpf(_run_fov, 5.0 if running and GameState.motion else 0.0, minf(1.0, delta * 5.0))
	cam.fov = GameState.fov + _fov_kick + _run_fov
	# La mano se balancea al caminar y "golpea" al agarrar
	_hand_punch = lerpf(_hand_punch, 0.0, minf(1.0, delta * 10.0))
	hand.position = Vector3(0.36 + bob_x * 0.8, -0.3 + bob_y * 0.6 - _hand_punch * 0.06, -0.6 + _hand_punch * 0.1)
	hand.rotation = Vector3(_hand_punch * 0.4, 0, bob_x * 2.0)
