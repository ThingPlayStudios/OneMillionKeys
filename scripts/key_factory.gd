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


## Silueta de la llave en metros (ojo en el origen, punta hacia +x).
## Devuelve la altura del relieve (0..1) o -1 si el punto está fuera de la llave.
static func key_height(mx: float, mz: float) -> float:
	var r := Vector2(mx, mz).length()
	if r <= 0.085 and r >= 0.038:
		return 1.0 - pow(absf(r - 0.0615) / 0.0235, 2.0)          # aro redondeado
	if mx >= 0.07 and mx <= 0.33 and absf(mz) <= 0.019:
		var e := minf(1.0, (0.33 - mx) / 0.02)
		return (1.0 - pow(absf(mz) / 0.019, 2.0) * 0.8) * (0.6 + 0.4 * e)  # caña
	for t in 3:
		var tx := 0.22 + t * 0.04
		var tz := 0.034 + (t % 2) * 0.012
		if absf(mx - tx) <= 0.016 and mz >= 0.0 and mz <= tz:
			return 0.45 * (1.0 - absf(mx - tx) / 0.016) + 0.2              # dientes
	return -1.0


const GEN_DIR := "res://assets/gen/"


## Las texturas generadas se guardan una vez en assets/gen (así el juego arranca rápido).
static func _cached(name: String) -> Texture2D:
	var p := GEN_DIR + name + ".res"
	if ResourceLoader.exists(p):
		return load(p)
	return null


static func _store(name: String, tex: Texture2D) -> void:
	if OS.has_feature("editor") or OS.has_feature("template") == false:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(GEN_DIR))
		ResourceSaver.save(tex, GEN_DIR + name + ".res")


static func card_material() -> StandardMaterial3D:
	if _card_mat == null:
		_card_mat = StandardMaterial3D.new()
		var alb := _cached("card_albedo")
		var nrm := _cached("card_normal")
		if alb == null or nrm == null:
			var pair := _make_card_textures()
			alb = pair[0]
			nrm = pair[1]
			_store("card_albedo", alb)
			_store("card_normal", nrm)
		_card_mat.albedo_texture = alb
		_card_mat.normal_enabled = true
		_card_mat.normal_texture = nrm
		_card_mat.normal_scale = 1.4
		_card_mat.vertex_color_use_as_albedo = true
		_card_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_card_mat.alpha_scissor_threshold = 0.4
		_card_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		# Sin cielo que reflejar, el metal muy metálico se ve negro: menos metal + brillo de borde
		_card_mat.metallic = 0.3
		_card_mat.roughness = 0.36
		_card_mat.rim_enabled = true
		_card_mat.rim = 0.35
		_card_mat.rim_tint = 0.6
	return _card_mat


static func _make_card_textures() -> Array:
	if true:
		var w := 256
		var h := 108
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		var hmap := PackedFloat32Array()
		hmap.resize(w * h)
		var px := w / 0.43       # píxeles por metro
		var ox := 0.09           # el ojo está a 0.09 m del borde izquierdo
		var cy := h / 2.0
		for y in h:
			for x in w:
				var v := key_height(x / px - ox, (y - cy) / px)
				hmap[y * w + x] = maxf(v, 0.0)
				if v >= 0.0:
					# metal: centro brillante, bordes más oscuros, un poco de desgaste
					var c := 0.55 + 0.45 * v
					img.set_pixel(x, y, Color(c, c, c, 1.0))
		# Mapa de normales a partir del relieve: así cada llave brilla como metal de verdad.
		var nimg := Image.create(w, h, false, Image.FORMAT_RGB8)
		var k := 3.2
		for y in h:
			for x in w:
				var hl := hmap[y * w + maxi(x - 1, 0)]
				var hr := hmap[y * w + mini(x + 1, w - 1)]
				var hu := hmap[maxi(y - 1, 0) * w + x]
				var hd := hmap[mini(y + 1, h - 1) * w + x]
				var n := Vector3((hl - hr) * k, (hu - hd) * k, 1.0).normalized()
				nimg.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
		img.generate_mipmaps()
		nimg.generate_mipmaps()
		return [ImageTexture.create_from_image(img), ImageTexture.create_from_image(nimg)]
	return []


static var _collage: Dictionary = {}


## Textura "pared de llaves": muchas llaves encimadas en 3 capas (las de abajo más oscuras).
## Es lo que se ve entre los huecos de la montaña, en lugar de un núcleo negro. Se repite sin costuras.
static func key_collage(types: Array) -> Texture2D:
	var key := str(types)
	if _collage.has(key):
		return _collage[key]
	var cname := "collage_" + "_".join(types.map(func(t): return str(t)))
	var cached := _cached(cname)
	if cached != null:
		_collage[key] = cached
		return cached
	var S := 256
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.11, 0.08, 0.05, 1.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + types.size()
	# Sprites de llave en blanco, en 12 ángulos (se pintan una vez y se tiñen al estampar)
	var SP := 40
	var px := 30.0 / 0.43          # una llave mide ~30 px de largo
	var sprites: Array = []        # cada uno: PackedFloat32Array de alturas (-1 = vacío)
	for r in 12:
		var ang := TAU * r / 12.0
		var ca := cos(ang)
		var sa := sin(ang)
		var arr := PackedFloat32Array()
		arr.resize(SP * SP)
		for y in SP:
			for x in SP:
				var dx := (x - SP / 2.0) / px
				var dy := (y - SP / 2.0) / px
				# rotar al revés y centrar la llave (su centro está a 0.12 m del ojo)
				var mx := dx * ca + dy * sa + 0.12
				var mz := -dx * sa + dy * ca
				arr[y * SP + x] = key_height(mx, mz)
		sprites.append(arr)
	var layers := [[150, 0.42], [150, 0.65], [130, 0.95]]
	for layer in layers:
		var bright: float = layer[1]
		for i in int(layer[0]):
			var c := type_color(int(types[rng.randi() % types.size()]))
			c = c.darkened(rng.randf_range(0.0, 0.2))
			var spr: PackedFloat32Array = sprites[rng.randi() % sprites.size()]
			var ox := rng.randi() % S
			var oy := rng.randi() % S
			for y in SP:
				for x in SP:
					var hv := spr[y * SP + x]
					if hv < 0.0:
						continue
					var shade := bright * (0.55 + 0.45 * hv)
					img.set_pixel((ox + x) % S, (oy + y) % S, Color(c.r * shade, c.g * shade, c.b * shade, 1.0))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_collage[key] = tex
	_store(cname, tex)
	return tex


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
