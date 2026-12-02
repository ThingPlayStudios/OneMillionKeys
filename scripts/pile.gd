extends Node3D
## La montaña de llaves de una zona: INMENSA y hecha solo de llaves.
##
## Truco (igual que los juegos de "aguja en un pajar" con millones de pajas):
## - Solo se dibuja la "piel" de la montaña: una capa gruesa de llaves revueltas
##   (unas 15-20 mil instancias en un MultiMesh = una llamada de dibujo).
## - Debajo hay un núcleo con textura de llaves que solo se ve por los huecos,
##   y de lejos parece montaña llena.
## - Cada llave de la capa sabe "con qué fracción desaparece"; están ordenadas,
##   así que vaciar la montaña es solo dibujar menos instancias (se van las de arriba).
## - Cuando la capa se gasta, se genera otra más abajo en un hilo aparte (sin tirones).

const KF = preload("res://scripts/key_factory.gd")
const MAX_KEYS := 60000
const REBUILD_AT := 0.45

var zone := 0
var radius := 9.0
var height := 7.0
var key_scale := 1.1
var count := 0
var types: Array = [0, 1]

var _mm: MultiMesh
var _mmi: MultiMeshInstance3D
var _core: MeshInstance3D
var _f := 1.0
var _f_lo := 0.0
var _f_hi := -1.0
var _task := -1
var _pending := -1.0
var _builds := 0
var _shape: ConvexPolygonShape3D
var _shape_f := -1.0
var _col: CollisionShape3D
var _glow: OmniLight3D


## Radio y alto de la montaña llena según cuántas llaves tiene la zona.
static func dims(size: int) -> Vector2:
	var k := pow(size / 2000.0, 0.13)
	return Vector2(10.5 * k, 8.5 * k)


func setup(z: int, size: int, key_types: Array) -> void:
	zone = z
	var d := dims(size)
	radius = d.x
	height = d.y
	key_scale = 1.1 * pow(radius / 10.5, 0.45)
	types = key_types
	var area := PI * radius * (radius + height)
	var foot := 0.085 * key_scale * key_scale
	count = int(clampf(area / foot * 6.0, 12000.0, MAX_KEYS))


## Radio y alto cuando queda la fracción f (1 = llena).
func shape_at(f: float) -> Vector2:
	return Vector2(radius * lerpf(0.28, 1.0, pow(f, 0.4)), height * lerpf(0.035, 1.0, pow(f, 0.6)))


func current_shape() -> Vector2:
	return shape_at(_f)


## Punto al azar sobre la superficie actual (para las llaves que salen volando).
func surface_point(rng: RandomNumberGenerator) -> Vector3:
	var s := shape_at(_f)
	var y := rng.randf_range(0.3, 1.0)
	var rr := sqrt(1.0 - y * y)
	var a := rng.randf() * TAU
	return global_position + Vector3(cos(a) * rr * s.x, y * s.y, sin(a) * rr * s.x)


func _ready() -> void:
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = KF.key_card()
	_mm.instance_count = count
	_mmi = MultiMeshInstance3D.new()
	_mmi.multimesh = _mm
	_mmi.material_override = KF.card_material()
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.visibility_range_end = 48.0 + radius * 2.5
	add_child(_mmi)

	_core = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 32
	sphere.rings = 16   # la mitad de abajo queda bajo el piso
	_core.mesh = sphere
	_core.material_override = _core_material()
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_core)

	_glow = OmniLight3D.new()
	_glow.light_color = Color(0.35, 1.0, 0.6)
	_glow.light_energy = 4.0
	_glow.omni_range = radius * 0.9
	_glow.visible = false
	add_child(_glow)

	var body := StaticBody3D.new()
	body.set_meta("kind", "pile")
	body.set_meta("pile", self)
	_shape = ConvexPolygonShape3D.new()
	_col = CollisionShape3D.new()
	_update_shape(1.0)
	_col.shape = _shape
	body.add_child(_col)
	add_child(body)

	set_fraction(1.0)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _core_material() -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.09
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	noise.seed = 7 + zone
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.5, 0.75, 0.9, 1.0])
	var base := KF.type_color(int(types[0]))
	var second := KF.type_color(int(types[types.size() - 1]))
	# Muy oscuro: entre las llaves solo se ve "sombra" con algún destello de metal.
	ramp.colors = PackedColorArray([
		Color(0.05, 0.035, 0.025), Color(0.09, 0.065, 0.04), base.darkened(0.7), second.darkened(0.6), base.darkened(0.3)])
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = ramp
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * (0.35 / key_scale)
	m.metallic = 0.3
	m.roughness = 0.6
	return m


var _active := false


## Las montañas de zonas cerradas no se dibujan ni se generan (no se ven: la puerta está cerrada).
func set_active(on: bool) -> void:
	_active = on
	visible = on
	if on:
		set_fraction(_f)


## Bultos: la montaña no es una cúpula perfecta. Solo empuja hacia afuera, así las llaves
## nunca quedan dentro del núcleo.
func _lumpy(p: Vector3, a: float) -> Vector3:
	var ph := zone * 1.7
	var k := 1.0 + 0.045 * (1.0 + sin(3.0 * a + ph)) + 0.03 * (1.0 + sin(7.0 * a + ph * 2.3))
	var ky := 1.0 + 0.06 * (1.0 + sin(2.0 * a + ph * 0.7))
	return Vector3(p.x * k, p.y * ky, p.z * k)


## Fracción hasta la que alcanza una capa que empieza en f_hi (grosor ~ unas llaves).
func _find_lo(f_hi: float) -> float:
	var d := 0.6 * key_scale
	var top := shape_at(f_hi)
	var bottom := shape_at(0.0)
	if top.y - bottom.y < d and top.x - bottom.x < d:
		return 0.0
	var lo := 0.0
	var hi := f_hi
	for i in 18:
		var mid := (lo + hi) * 0.5
		var s := shape_at(mid)
		if top.y - s.y >= d or top.x - s.x >= d:
			lo = mid
		else:
			hi = mid
	return lo


## Genera la capa de llaves entre las fracciones f_lo y f_hi. Corre en un hilo aparte:
## solo usa sus argumentos y datos que no cambian.
func _make_buffer(f_hi: float, f_lo: float, build_seed: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1961 + zone * 7919 + build_seed * 104729
	var buf := PackedFloat32Array()
	buf.resize(count * 16)
	var ks := key_scale
	var palette: Array[Color] = []
	for t in types:
		palette.append(KF.type_color(int(t)))
	for i in count:
		var fk := f_lo + (f_hi - f_lo) * (i + 0.5) / count
		var s := shape_at(fk)
		var b: Basis
		var pos: Vector3
		var a := rng.randf() * TAU
		if rng.randf() < 0.045:
			# Llaves que rodaron al piso alrededor de la montaña.
			var r := rng.randf_range(s.x * 0.97, s.x + 1.6 * ks)
			pos = Vector3(cos(a) * r, 0.012 * ks, sin(a) * r)
			b = Basis(Vector3.UP, rng.randf() * TAU)
		else:
			# Punto en la superficie de la montaña de esa fracción, un poco hundido.
			var y := rng.randf()
			var rr := sqrt(maxf(0.0, 1.0 - y * y))
			var p := Vector3(cos(a) * rr * s.x, y * s.y, sin(a) * rr * s.x)
			var n := Vector3(p.x / (s.x * s.x), p.y / (s.y * s.y), p.z / (s.x * s.x)).normalized()
			p = _lumpy(p, a)
			pos = p - n * rng.randf_range(0.0, 0.25 * ks)
			# Acostada sobre la ladera (como la paja), girada al azar y un poco ladeada.
			var ref := Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT
			var tx := n.cross(ref).normalized().rotated(n, rng.randf() * TAU)
			var tz := tx.cross(n)
			b = Basis(tz, rng.randf_range(-0.8, 0.8)) * Basis(tx, n, tz)
			pos -= b * Vector3(0.13 * ks, 0.0, 0.0)
			pos.y = maxf(pos.y, 0.02 * ks)
		var sc := ks * rng.randf_range(0.85, 1.2)
		var bx := b.x * sc
		var by := b.y * sc
		var bz := b.z * sc
		var c := palette[rng.randi() % palette.size()]
		var v := rng.randf()
		if v < 0.12:
			c = c.lightened(rng.randf_range(0.1, 0.35))
		else:
			c = c.darkened(rng.randf_range(0.0, 0.25))
		var o := i * 16
		buf[o] = bx.x
		buf[o + 1] = by.x
		buf[o + 2] = bz.x
		buf[o + 3] = pos.x
		buf[o + 4] = bx.y
		buf[o + 5] = by.y
		buf[o + 6] = bz.y
		buf[o + 7] = pos.y
		buf[o + 8] = bx.z
		buf[o + 9] = by.z
		buf[o + 10] = bz.z
		buf[o + 11] = pos.z
		buf[o + 12] = c.r
		buf[o + 13] = c.g
		buf[o + 14] = c.b
		buf[o + 15] = 1.0
	return buf


func _request_build(f: float) -> void:
	if _task >= 0:
		_pending = f
		return
	_builds += 1
	var lo := _find_lo(f)
	_task = WorkerThreadPool.add_task(_build_task.bind(f, lo, _builds))


func _build_task(f_hi: float, f_lo: float, n: int) -> void:
	var buf := _make_buffer(f_hi, f_lo, n)
	call_deferred("_on_built", buf, f_hi, f_lo)


func _on_built(buf: PackedFloat32Array, f_hi: float, f_lo: float) -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_apply(buf, f_hi, f_lo)
	if _pending >= 0.0:
		var p := _pending
		_pending = -1.0
		if p > _f_hi or p < _f_lo + (_f_hi - _f_lo) * REBUILD_AT:
			_request_build(p)


func _apply(buf: PackedFloat32Array, f_hi: float, f_lo: float) -> void:
	_mm.buffer = buf
	_f_hi = f_hi
	_f_lo = f_lo
	_update_visible()


func _update_visible() -> void:
	if _f <= 0.0 or _f_hi < 0.0:
		_mm.visible_instance_count = 0
		return
	var span := maxf(0.000001, _f_hi - _f_lo)
	_mm.visible_instance_count = int(count * clampf((_f - _f_lo) / span, 0.0, 1.0))


func set_mystery(on: bool) -> void:
	_glow.visible = on


## f = fracción de llaves que quedan en el montón (1 = lleno, 0 = vacío).
func set_fraction(f: float) -> void:
	f = clampf(f, 0.0, 1.0)
	_f = f
	if _active and f > 0.0 and (f > _f_hi + 0.0001 or (_f_lo > 0.0 and f < _f_lo + (_f_hi - _f_lo) * REBUILD_AT)):
		_request_build(f)
	_update_visible()

	var s := shape_at(f)
	var inset := 0.32 * key_scale
	_core.scale = Vector3(maxf(0.05, s.x - inset), maxf(0.02, s.y - inset), maxf(0.05, s.x - inset))
	_core.visible = f > 0.0
	_glow.position = Vector3(s.x * 0.25, s.y * 0.85, s.x * 0.25)
	_glow.omni_range = maxf(4.0, s.x * 0.9)

	if absf(f - _shape_f) > 0.002 or f <= 0.0:
		_update_shape(f)


func _update_shape(f: float) -> void:
	var s := shape_at(f)
	_shape_f = f
	var pts := PackedVector3Array()
	for ring in 5:
		var y := ring / 4.0
		var rr := sqrt(maxf(0.0, 1.0 - y * y))
		var segs := 1 if ring == 4 else 14
		for k in segs:
			var a := TAU * k / segs
			pts.append(Vector3(cos(a) * rr * s.x, y * maxf(0.4, s.y), sin(a) * rr * s.x))
	_shape.points = pts
	_col.disabled = f <= 0.0
