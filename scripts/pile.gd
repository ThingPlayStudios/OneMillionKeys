extends Node3D
## La montaña de llaves de una zona, hecha SOLO de llaves (como la paja de los juegos de
## "aguja en un pajar"): decenas de miles de llaves revueltas que llenan todo el volumen,
## dibujadas con un MultiMesh (una sola llamada de dibujo).
##
## Cómo se vacía: cada llave guarda "en qué fracción desaparece" según su altura y
## distancia al centro. Las llaves se ordenan por ese valor, así que para encoger la
## montaña basta con dibujar menos instancias: se van las de arriba y aparecen las de abajo.
## No hay escalado ni domo: lo que se ve siempre son llaves.

const KF = preload("res://scripts/key_factory.gd")
const BUCKETS := 1024
const MAX_KEYS := 36000

var zone := 0
var radius := 2.6
var height := 1.5
var count := 0
var key_scale := 1.1
var types: Array = [0, 1]

var _mm: MultiMesh
var _mmi: MultiMeshInstance3D
var _core: MeshInstance3D
var _prefix := PackedInt32Array()   # llaves con umbral en el cubo 0..b
var _shape: CylinderShape3D
var _col: CollisionShape3D
var _glow: OmniLight3D


func setup(z: int, size: int, key_types: Array) -> void:
	zone = z
	var k := pow(size / 2000.0, 0.22)
	radius = 2.6 * k
	height = 1.95 * k
	key_scale = 1.1 * clampf(radius / 2.6, 1.0, 1.9)
	types = key_types
	var vol := TAU / 3.0 * radius * radius * height        # media elipsoide
	count = int(clampf(vol * 900.0 / pow(key_scale, 3.0), 6000.0, MAX_KEYS))


## Radio y alto de la montaña cuando queda la fracción f.
func _shape_at(f: float) -> Vector2:
	return Vector2(radius * lerpf(0.72, 1.0, sqrt(f)), height * lerpf(0.05, 1.0, pow(f, 0.7)))


func _inside(r: float, y: float, f: float) -> bool:
	var s := _shape_at(f)
	if r > s.x:
		return false
	return y <= s.y * sqrt(maxf(0.0, 1.0 - (r / s.x) * (r / s.x)))


## Menor fracción con la que la llave sigue dentro de la montaña.
func _threshold(r: float, y: float) -> float:
	if _inside(r, y, 0.0):
		return 0.0
	var lo := 0.0
	var hi := 1.0
	for i in 11:
		var mid := (lo + hi) * 0.5
		if _inside(r, y, mid):
			hi = mid
		else:
			lo = mid
	return hi


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1961 + zone

	# 1) Repartir llaves por TODO el volumen, revueltas en cualquier ángulo.
	var xf: Array[Transform3D] = []
	var cols := PackedColorArray()
	var bucket := PackedInt32Array()
	xf.resize(count)
	cols.resize(count)
	bucket.resize(count)
	var n_floor := int(count * 0.035)
	for i in count:
		var r: float
		var y: float
		var th: float
		var a := rng.randf() * TAU
		var b: Basis
		if i < n_floor:
			# Llaves sueltas que rodaron al piso; se van recogiendo poco a poco.
			r = rng.randf_range(radius * 0.9, radius + 1.2 * key_scale)
			y = 0.012 * key_scale
			th = rng.randf() * 0.95
			b = Basis(Vector3.UP, rng.randf() * TAU)
		else:
			while true:
				r = radius * sqrt(rng.randf())
				y = rng.randf() * height
				if y <= height * sqrt(maxf(0.0, 1.0 - (r / radius) * (r / radius))):
					break
			th = _threshold(r, y)
			# Orientación revuelta: giro libre + inclinación fuerte (efecto "paja").
			var q := rng.randf() * TAU
			b = Basis(Vector3(cos(q), 0.0, sin(q)), rng.randf_range(0.0, 1.35)) * Basis(Vector3.UP, rng.randf() * TAU)
			# Que la llave quede "metida": su centro, no su ojo, está en el punto.
			y = maxf(y, 0.03 * key_scale)
		var pos := Vector3(cos(a) * r, y, sin(a) * r) - b * Vector3(0.18 * key_scale, 0.0, 0.0)
		pos.y = maxf(pos.y, 0.01)
		xf[i] = Transform3D(b.scaled(Vector3.ONE * key_scale * rng.randf_range(0.85, 1.15)), pos)
		var t: int = types[rng.randi() % types.size()]
		var c := KF.type_color(t)
		var v := rng.randf()
		if v < 0.12:
			c = c.lightened(rng.randf_range(0.1, 0.3))       # destellos
		else:
			c = c.darkened(rng.randf_range(0.0, 0.35))
		cols[i] = c
		bucket[i] = int(round(th * (BUCKETS - 1)))

	# 2) Ordenar por umbral (counting sort): las primeras son las del fondo.
	var counts := PackedInt32Array()
	counts.resize(BUCKETS)
	for i in count:
		counts[bucket[i]] += 1
	_prefix.resize(BUCKETS)
	var start := PackedInt32Array()
	start.resize(BUCKETS)
	var acc := 0
	for bi in BUCKETS:
		start[bi] = acc
		acc += counts[bi]
		_prefix[bi] = acc

	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = KF.key_mesh_lo()
	_mm.instance_count = count
	for i in count:
		var slot := start[bucket[i]]
		start[bucket[i]] += 1
		_mm.set_instance_transform(slot, xf[i])
		_mm.set_instance_color(slot, cols[i])

	_mmi = MultiMeshInstance3D.new()
	_mmi.multimesh = _mm
	_mmi.material_override = KF.multimesh_material()
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.visibility_range_end = 70.0 + radius * 4.0
	add_child(_mmi)

	# 3) Relleno oscuro muy por dentro: solo se ve como "sombra" entre las llaves,
	#    para que no se vea el piso a través de los huecos.
	_core = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = height * 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	_core.mesh = sphere
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.13, 0.10, 0.08)
	cm.roughness = 1.0
	_core.material_override = cm
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_core)

	# Brillo verde cuando hay una llave misteriosa esperando.
	_glow = OmniLight3D.new()
	_glow.light_color = Color(0.35, 1.0, 0.6)
	_glow.light_energy = 2.5
	_glow.omni_range = radius * 1.6
	_glow.visible = false
	add_child(_glow)

	var body := StaticBody3D.new()
	body.set_meta("kind", "pile")
	body.set_meta("pile", self)
	_shape = CylinderShape3D.new()
	_col = CollisionShape3D.new()
	_col.shape = _shape
	body.add_child(_col)
	add_child(body)
	set_fraction(1.0)


func set_mystery(on: bool) -> void:
	_glow.visible = on


## f = fracción de llaves que quedan en el montón (1 = lleno, 0 = vacío).
func set_fraction(f: float) -> void:
	f = clampf(f, 0.0, 1.0)
	if f <= 0.0:
		_mm.visible_instance_count = 0
	else:
		_mm.visible_instance_count = _prefix[int(floor(f * (BUCKETS - 1)))]
	var s := _shape_at(f)
	_core.scale = Vector3(s.x / radius, s.y / height, s.x / radius) * 0.8
	_core.visible = f > 0.0
	_glow.position = Vector3(s.x * 0.3, s.y * 0.9, s.x * 0.3)
	var h := maxf(0.4, s.y)
	_shape.height = h
	_shape.radius = s.x + 0.3
	_col.position.y = h * 0.5
	_col.disabled = f <= 0.0
