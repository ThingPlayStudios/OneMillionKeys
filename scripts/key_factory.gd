extends RefCounted
## Malla y materiales compartidos de las llaves (low poly, hechas por código).

const MYSTERY := -1

const TYPES = [
	{"name": "Plana", "color": Color(0.95, 0.76, 0.27)},
	{"name": "Candado", "color": Color(0.70, 0.75, 0.83)},
	{"name": "Paleta", "color": Color(0.90, 0.46, 0.24)},
	{"name": "Coche", "color": Color(0.27, 0.33, 0.52)},
	{"name": "Seguridad", "color": Color(0.85, 0.27, 0.36)},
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


static var _mesh_lo: ArrayMesh = null


## Versión barata (~80 triángulos) para las decenas de miles de llaves de la montaña.
static func key_mesh_lo() -> ArrayMesh:
	if _mesh_lo != null:
		return _mesh_lo
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bow := TorusMesh.new()
	bow.inner_radius = 0.04
	bow.outer_radius = 0.085
	bow.rings = 8
	bow.ring_segments = 3
	st.append_from(bow, 0, Transform3D.IDENTITY)
	var shaft := BoxMesh.new()
	shaft.size = Vector3(0.24, 0.024, 0.036)
	st.append_from(shaft, 0, Transform3D(Basis.IDENTITY, Vector3(0.2, 0.0, 0.0)))
	var tooth := BoxMesh.new()
	tooth.size = Vector3(0.05, 0.024, 0.04)
	st.append_from(tooth, 0, Transform3D(Basis.IDENTITY, Vector3(0.25, 0.0, 0.035)))
	_mesh_lo = st.commit()
	return _mesh_lo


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
		m.albedo_color = type_color(type_idx)
		m.metallic = 0.35
		m.roughness = 0.38
		if type_idx == MYSTERY:
			m.emission_enabled = true
			m.emission = Color(0.3, 1.0, 0.6)
			m.emission_energy_multiplier = 1.8
		_solid[type_idx] = m
	return _solid[type_idx]


static func type_color(type_idx: int) -> Color:
	if type_idx == MYSTERY:
		return Color(0.45, 1.0, 0.7)
	return TYPES[type_idx]["color"]


static func type_name(type_idx: int) -> String:
	if type_idx == MYSTERY:
		return "Misteriosa"
	return TYPES[type_idx]["name"]
