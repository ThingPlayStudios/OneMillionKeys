extends Node3D
## La montaña de llaves. Se dibuja con un MultiMesh (miles de llaves en una sola
## llamada de dibujo) y se encoge según cuántas quedan.

const KF = preload("res://scripts/key_factory.gd")
const SHOWN := 2200

var radius := 2.6
var height := 1.5

var _visual: Node3D
var _mm: MultiMesh
var _shape: CylinderShape3D
var _col: CollisionShape3D


func _ready() -> void:
	_visual = Node3D.new()
	add_child(_visual)

	# Núcleo: tapa los huecos entre llaves.
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius * 0.97
	sphere.height = height * 2.0 * 0.95
	sphere.radial_segments = 24
	sphere.rings = 12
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
	_mm.instance_count = SHOWN
	var rng := RandomNumberGenerator.new()
	rng.seed = 1961
	for i in SHOWN:
		var on_floor := rng.randf() < 0.08
		var r: float
		var y: float
		if on_floor:
			r = rng.randf_range(radius * 0.95, radius + 0.9)
			y = 0.015
		else:
			r = radius * sqrt(rng.randf()) * 0.98
			y = height * sqrt(maxf(0.0, 1.0 - pow(r / radius, 2.0))) + rng.randf_range(-0.03, 0.03)
		var a := rng.randf() * TAU
		var pos := Vector3(cos(a) * r, y, sin(a) * r)
		var b := Basis(Vector3.UP, rng.randf() * TAU)
		if not on_floor:
			var q := rng.randf() * TAU
			b = Basis(Vector3(cos(q), 0.0, sin(q)), rng.randf_range(0.0, 0.6)) * b
		_mm.set_instance_transform(i, Transform3D(b.scaled(Vector3.ONE * 1.1), pos))
		var t := rng.randi() % KF.TYPES.size()
		_mm.set_instance_color(i, KF.type_color(t).darkened(rng.randf_range(0.0, 0.25)))

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.material_override = KF.multimesh_material()
	_visual.add_child(mmi)

	var body := StaticBody3D.new()
	body.set_meta("kind", "pile")
	_shape = CylinderShape3D.new()
	_shape.radius = radius + 0.3
	_col = CollisionShape3D.new()
	_col.shape = _shape
	body.add_child(_col)
	add_child(body)
	set_fraction(1.0)


## f = fracción de llaves que quedan en el montón (1 = lleno, 0 = vacío).
func set_fraction(f: float) -> void:
	f = clampf(f, 0.0, 1.0)
	_mm.visible_instance_count = int(ceil(SHOWN * f))
	var ys := lerpf(0.06, 1.0, pow(f, 0.7))
	var rs := lerpf(0.75, 1.0, sqrt(f))
	_visual.scale = Vector3(rs, ys, rs)
	_visual.visible = f > 0.0
	var h := maxf(0.4, height * ys)
	_shape.height = h
	_shape.radius = radius * rs + 0.3
	_col.position.y = h * 0.5
	_col.disabled = f <= 0.0
