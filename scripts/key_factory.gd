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


static var _card: PlaneMesh = null
static var _card_mat: StandardMaterial3D = null


## Llave "tarjeta": un rectángulo plano (2 triángulos) con la silueta de la llave recortada
## en la textura. Es el truco de la paja: se pueden dibujar decenas de miles sin costo.
## Misma posición que key_mesh(): ojo en el origen, punta hacia +X, acostada en XZ.
static func key_card() -> PlaneMesh:
	if _card == null:
		_card = PlaneMesh.new()
		_card.size = Vector2(0.43, 0.18)
		_card.center_offset = Vector3(0.125, 0.0, 0.0)
	return _card


static func card_material() -> StandardMaterial3D:
	if _card_mat == null:
		var w := 256
		var h := 108
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		var px := w / 0.43       # píxeles por metro
		var ox := 0.09           # el ojo está a 0.09 m del borde izquierdo
		var cy := h / 2.0
		for y in h:
			for x in w:
				var mx := x / px - ox     # metros, ojo en 0
				var mz := (y - cy) / px
				var r := Vector2(mx, mz).length()
				var v := -1.0
				if r <= 0.085 and r >= 0.038:
					v = 0.78 + 0.22 * (1.0 - absf(r - 0.062) / 0.024)   # aro con brillo
				elif mx >= 0.07 and mx <= 0.33 and absf(mz) <= 0.019:
					v = 0.9 - absf(mz) * 8.0                              # caña
				else:
					for t in 3:
						var tx := 0.22 + t * 0.04
						var tz := 0.034 + (t % 2) * 0.012
						if absf(mx - tx) <= 0.016 and mz >= 0.0 and mz <= tz:
							v = 0.75                                       # dientes
				if v >= 0.0:
					img.set_pixel(x, y, Color(v, v, v, 1.0))
		img.generate_mipmaps()
		var tex := ImageTexture.create_from_image(img)
		_card_mat = StandardMaterial3D.new()
		_card_mat.albedo_texture = tex
		_card_mat.vertex_color_use_as_albedo = true
		_card_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_card_mat.alpha_scissor_threshold = 0.4
		_card_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_card_mat.metallic = 0.2
		_card_mat.roughness = 0.4
	return _card_mat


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
