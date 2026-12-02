extends Node3D
## La montaña de llaves de una zona. Se dibuja con un MultiMesh (miles de llaves en una
## sola llamada de dibujo) y se encoge según cuántas quedan.

const KF = preload("res://scripts/key_factory.gd")

var zone := 0
var radius := 2.6
var height := 1.5
var shown := 2200
var types: Array = [0, 1]

var _visual: Node3D
var _mm: MultiMesh
var _shape: CylinderShape3D
var _col: CollisionShape3D
var _glow: OmniLight3D


func setup(z: int, size: int, key_types: Array) -> void:
	zone = z
	var k := pow(size / 2000.0, 0.22)
	radius = 2.6 * k
	height = 1.5 * k
	shown = int(clampf(2200.0 * pow(size / 2000.0, 0.16), 2200.0, 4800.0))
	types = key_types


func _ready() -> void:
	_visual = Node3D.new()
	add_child(_visual)

	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius * 0.97
	sphere.height = height * 2.0 * 0.95
	sphere.radial_segments = 28
	sphere.rings = 14
	core.mesh = sphere
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.52, 0.40, 0.20)
	cm.metallic = 0.2
	cm.roughness = 0.6
	core.material_override = cm
	_visual.add_child(core)

	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = KF.key_mesh()
	_mm.instance_count = shown
	var rng := RandomNumberGenerator.new()
	rng.seed = 1961 + zone
	var key_scale := 1.1 * clampf(radius / 2.6, 1.0, 1.8)
	for i in shown:
		var on_floor := rng.randf() < 0.07
		var r: float
		var y: float
		if on_floor:
			r = rng.randf_range(radius * 0.95, radius + 0.9)
			y = 0.015
		else:
			r = radius * sqrt(rng.randf()) * 0.98
			y = height * sqrt(maxf(0.0, 1.0 - pow(r / radius, 2.0))) + rng.randf_range(-0.03, 0.03) * key_scale
		var a := rng.randf() * TAU
		var pos := Vector3(cos(a) * r, y, sin(a) * r)
		var b := Basis(Vector3.UP, rng.randf() * TAU)
		if not on_floor:
			var q := rng.randf() * TAU
			b = Basis(Vector3(cos(q), 0.0, sin(q)), rng.randf_range(0.0, 0.6)) * b
		_mm.set_instance_transform(i, Transform3D(b.scaled(Vector3.ONE * key_scale), pos))
		var t: int = types[rng.randi() % types.size()]
		_mm.set_instance_color(i, KF.type_color(t).darkened(rng.randf_range(0.0, 0.25)))

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.material_override = KF.multimesh_material()
	_visual.add_child(mmi)

	# Brillo verde cuando hay una llave misteriosa esperando.
	_glow = OmniLight3D.new()
	_glow.light_color = Color(0.35, 1.0, 0.6)
	_glow.light_energy = 2.5
	_glow.omni_range = radius * 1.6
	_glow.position = Vector3(radius * 0.3, height * 0.9, radius * 0.3)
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
	_mm.visible_instance_count = int(ceil(shown * f))
	var ys := lerpf(0.06, 1.0, pow(f, 0.7))
	var rs := lerpf(0.75, 1.0, sqrt(f))
	_visual.scale = Vector3(rs, ys, rs)
	_visual.visible = f > 0.0
	var h := maxf(0.4, height * ys)
	_shape.height = h
	_shape.radius = radius * rs + 0.3
	_col.position.y = h * 0.5
	_col.disabled = f <= 0.0
