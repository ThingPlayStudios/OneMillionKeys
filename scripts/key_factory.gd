extends RefCounted
## Malla y materiales compartidos de las llaves (low poly, hechas por código).

const TYPES = [
	{"name": "Plana", "color": Color(0.95, 0.76, 0.27)},
	{"name": "Candado", "color": Color(0.66, 0.72, 0.80)},
	{"name": "Paleta", "color": Color(0.90, 0.46, 0.24)},
]

static var _mesh: ArrayMesh = null
static var _mm_mat: StandardMaterial3D = null
static var _solid: Dictionary = {}


## Llave acostada en el plano XZ: el ojo (aro) en el origen y la punta hacia +X.
static func key_mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bow := TorusMesh.new()
	bow.inner_radius = 0.04
	bow.outer_radius = 0.085
	bow.rings = 14
	bow.ring_segments = 6
	st.append_from(bow, 0, Transform3D.IDENTITY)
	var shaft := BoxMesh.new()
	shaft.size = Vector3(0.24, 0.024, 0.036)
	st.append_from(shaft, 0, Transform3D(Basis.IDENTITY, Vector3(0.2, 0.0, 0.0)))
	var tooth := BoxMesh.new()
	tooth.size = Vector3(0.03, 0.024, 0.036)
	for i in 3:
		var z := 0.03 + (i % 2) * 0.014
		st.append_from(tooth, 0, Transform3D(Basis.IDENTITY, Vector3(0.22 + i * 0.04, 0.0, z)))
	_mesh = st.commit()
	return _mesh


## Material para MultiMesh: toma el color de cada instancia.
static func multimesh_material() -> StandardMaterial3D:
	if _mm_mat == null:
		_mm_mat = StandardMaterial3D.new()
		_mm_mat.vertex_color_use_as_albedo = true
		_mm_mat.metallic = 0.35
		_mm_mat.roughness = 0.38
	return _mm_mat


static func solid_material(type_idx: int) -> StandardMaterial3D:
	if not _solid.has(type_idx):
		var m := StandardMaterial3D.new()
		m.albedo_color = TYPES[type_idx]["color"]
		m.metallic = 0.35
		m.roughness = 0.38
		_solid[type_idx] = m
	return _solid[type_idx]


static func type_color(type_idx: int) -> Color:
	return TYPES[type_idx]["color"]


static func type_name(type_idx: int) -> String:
	return TYPES[type_idx]["name"]
