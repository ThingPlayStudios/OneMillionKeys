extends Node3D
## La trastienda de la cerrajería de Don Mateo: un cobertizo de tablas con techo de lámina
## y cerchas de madera, que por dentro es muchísimo más grande que por fuera.
## Adelante está la tienda (mostrador, llaves vírgenes) y la puerta "PRIVADO" con el
## interruptor de la luz. Es UN solo cuarto: con cada entrega (etapa) se rearma más grande,
## con más montaña y más cosas de la historia de Mateo.

const Zones = preload("res://scripts/zones.gd")
const UI = preload("res://scripts/ui.gd")
const KF = preload("res://scripts/key_factory.gd")

const FRONT := 16.0
const SHOP_DEPTH := 7.0
const AMBIENT_ON := 0.5
const AMBIENT_OFF := 0.015

var zone_front: Array[float] = []
var zone_back: Array[float] = []
var entry_door: Node3D             # bisagra de la puerta tienda → trastienda
var switch_lever: Node3D
var switch_pos := Vector3.ZERO
var env: Environment
var lamps: Array = []              # {light, mat, energy, emission, pos, zone}
var _mats: Dictionary = {}
var _target: Node3D = self      # dónde se agregan las piezas (la nave que se está armando)
var stage := 0


static func wall_h(w: float) -> float:
	return 5.0 + w * 0.08


static func peak(w: float) -> float:
	return wall_h(w) + w * 0.16


func pile_z() -> float:
	return FRONT - (Zones.pile_dims(stage).x + 9.0)


func build(p_stage: int) -> void:
	stage = p_stage
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.025, 0.035)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.68, 0.55)
	env.ambient_light_energy = AMBIENT_ON
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.28, 0.21, 0.17)
	env.fog_density = 0.012
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	var we := WorldEnvironment.new()
	we.environment = env
	_target.add_child(we)

	zone_front.append(FRONT)
	zone_back.append(FRONT - Zones.length(stage))
	_build_segment(stage)
	_build_final_wall()
	_build_front_and_shop()


# ------------------------------------------------------------------ utilidades

func mat(c: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var key := "%s_%s_%s" % [c.to_html(), rough, metal]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic = metal
		_mats[key] = m
	return _mats[key]


## Caja con colisión.
func box(size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO, parent: Node = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation = rot
	(parent if parent != null else _target).add_child(body)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	return body


## Caja solo decorativa (sin colisión).
func deco(size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	(parent if parent != null else _target).add_child(mi)
	return mi


## Muchas cajas iguales en una sola llamada de dibujo, con color por instancia.
func mm_boxes(size: Vector3, xforms: Array, colors: Array = [], rough := 0.85, metal := 0.0) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	var bm := BoxMesh.new()
	bm.size = size
	mm.mesh = bm
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i % colors.size()])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = mm.use_colors
	m.albedo_color = Color.WHITE if mm.use_colors else (colors[0] if not colors.is_empty() else Color.GRAY)
	m.roughness = rough
	m.metallic = metal
	mi.material_override = m
	_target.add_child(mi)


func sign_label(text: String, pos: Vector3, size := 96, col := UI.GOLD, rot_y := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = UI.display()
	l.font_size = size
	l.pixel_size = 0.006
	l.outline_size = 18
	l.modulate = col
	l.outline_modulate = UI.INK
	l.position = pos
	l.rotation.y = rot_y
	_target.add_child(l)
	return l


func _wood_tones(rng: RandomNumberGenerator, n: int, base: Color) -> Array:
	var out := []
	for i in n:
		out.append(base.darkened(rng.randf_range(-0.12, 0.3)).lerp(Color(0.5, 0.42, 0.33), rng.randf_range(0.0, 0.25)))
	return out


# ------------------------------------------------------------------ naves

func _build_segment(i: int) -> void:
	var zf: float = zone_front[0]
	var zb: float = zone_back[0]
	var w := Zones.width(i)
	var l := zf - zb
	var cz := (zf + zb) / 2.0
	var half := w / 2.0
	var hw := wall_h(w)
	var pk := peak(w)
	var rise := pk - hw
	var slope := sqrt(half * half + rise * rise)
	var ang := atan2(rise, half)
	var rng := RandomNumberGenerator.new()
	rng.seed = 500 + i
	var wood_dark := Color(0.27, 0.17, 0.10)

	# Piso de cemento con juntas
	box(Vector3(w, 0.2, l), Vector3(0, -0.1, cz), mat(Color(0.47, 0.44, 0.41), 0.95))
	var seams := []
	var x := -half + 3.0
	while x < half:
		seams.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.004, cz)))
		x += 3.0
	mm_boxes(Vector3(0.05, 0.01, l), seams, [Color(0.33, 0.31, 0.29)])
	var seams2 := []
	var zz := zf - 3.0
	while zz > zb:
		seams2.append(Transform3D(Basis.IDENTITY, Vector3(0, 0.004, zz)))
		zz -= 3.0
	mm_boxes(Vector3(w, 0.01, 0.05), seams2, [Color(0.33, 0.31, 0.29)])
	# Manchas de aceite en el piso
	for k in 5:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = rng.randf_range(0.6, 1.6)
		cm.bottom_radius = cm.top_radius
		cm.height = 0.01
		mi.mesh = cm
		mi.material_override = mat(Color(0.32, 0.29, 0.26), 0.6)
		mi.position = Vector3(rng.randf_range(-half + 2, half - 2), 0.006, rng.randf_range(zb + 2, zf - 2))
		mi.scale = Vector3(1, 1, rng.randf_range(0.5, 1.0))
		_target.add_child(mi)

	# Paredes: estructura + tablas verticales
	var wall_m := mat(Color(0.42, 0.29, 0.19))
	box(Vector3(0.3, hw, l), Vector3(-half - 0.15, hw / 2.0, cz), wall_m)
	box(Vector3(0.3, hw, l), Vector3(half + 0.15, hw / 2.0, cz), wall_m)
	var planks := []
	zz = zf - 0.15
	while zz > zb:
		planks.append(Transform3D(Basis.IDENTITY, Vector3(-half + 0.02, hw / 2.0, zz)))
		planks.append(Transform3D(Basis.IDENTITY, Vector3(half - 0.02, hw / 2.0, zz)))
		zz -= 0.32
	mm_boxes(Vector3(0.05, hw, 0.3), planks, _wood_tones(rng, 9, Color(0.62, 0.42, 0.26)))
	var beams := []
	var posts := []
	for side in [-1.0, 1.0]:
		for y in [1.1, hw - 0.35]:
			beams.append(Transform3D(Basis.IDENTITY, Vector3(side * (half - 0.1), y, cz)))
		zz = zf - 0.2
		while zz > zb:
			posts.append(Transform3D(Basis.IDENTITY, Vector3(side * (half - 0.14), hw / 2.0, zz)))
			zz -= 4.5
	mm_boxes(Vector3(0.14, 0.22, l), beams, [wood_dark])
	mm_boxes(Vector3(0.26, hw, 0.26), posts, [wood_dark])

	# Techo de lámina acanalada
	var roof_m := mat(Color(0.5, 0.52, 0.54), 0.5, 0.5)
	deco(Vector3(slope + 0.6, 0.1, l), Vector3(-half / 2.0, hw + rise / 2.0 + 0.1, cz), roof_m, Vector3(0, 0, ang))
	deco(Vector3(slope + 0.6, 0.1, l), Vector3(half / 2.0, hw + rise / 2.0 + 0.1, cz), roof_m, Vector3(0, 0, -ang))
	var ridges := []
	zz = zf - 0.2
	while zz > zb:
		ridges.append(Transform3D(Basis(Vector3(0, 0, 1), ang), Vector3(-half / 2.0, hw + rise / 2.0 + 0.02, zz)))
		ridges.append(Transform3D(Basis(Vector3(0, 0, 1), -ang), Vector3(half / 2.0, hw + rise / 2.0 + 0.02, zz)))
		zz -= 0.5
	mm_boxes(Vector3(slope, 0.07, 0.14), ridges, [Color(0.42, 0.44, 0.46)], 0.5, 0.5)
	# Correas (vigas a lo largo) bajo la lámina
	var purlins := []
	for k in 5:
		var t := (k + 0.5) / 5.0
		for side in [-1.0, 1.0]:
			purlins.append(Transform3D(Basis.IDENTITY, Vector3(side * half * (1.0 - t), hw + rise * t - 0.12, cz)))
	mm_boxes(Vector3(0.14, 0.16, l), purlins, [wood_dark])

	# Cerchas de madera
	var ties := []
	var rafters := []
	var kings := []
	var struts := []
	var strut_len := sqrt(pow(half / 2.0, 2) + pow(rise / 2.0, 2))
	var strut_ang := atan2(rise / 2.0, half / 2.0)
	zz = zf - 2.25
	while zz > zb:
		ties.append(Transform3D(Basis.IDENTITY, Vector3(0, hw, zz)))
		rafters.append(Transform3D(Basis(Vector3(0, 0, 1), ang), Vector3(-half / 2.0, hw + rise / 2.0 - 0.2, zz)))
		rafters.append(Transform3D(Basis(Vector3(0, 0, 1), -ang), Vector3(half / 2.0, hw + rise / 2.0 - 0.2, zz)))
		kings.append(Transform3D(Basis.IDENTITY, Vector3(0, hw + rise / 2.0, zz)))
		struts.append(Transform3D(Basis(Vector3(0, 0, 1), -strut_ang), Vector3(-half / 4.0, hw + rise / 4.0, zz)))
		struts.append(Transform3D(Basis(Vector3(0, 0, 1), strut_ang), Vector3(half / 4.0, hw + rise / 4.0, zz)))
		zz -= 4.5
	mm_boxes(Vector3(w, 0.3, 0.22), ties, [wood_dark])
	mm_boxes(Vector3(slope, 0.34, 0.22), rafters, [wood_dark])
	mm_boxes(Vector3(0.22, rise, 0.22), kings, [wood_dark])
	mm_boxes(Vector3(strut_len, 0.2, 0.18), struts, [wood_dark])

	# Ventanas altas (afuera es de noche)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.1, 0.14, 0.26)
	glass.emission_enabled = true
	glass.emission = Color(0.16, 0.24, 0.5)
	glass.emission_energy_multiplier = 0.7
	zz = zf - 5.0
	while zz > zb + 3.0:
		for side in [-1.0, 1.0]:
			var wx: float = side * (half - 0.06)
			deco(Vector3(0.12, 1.5, 2.2), Vector3(wx, hw - 1.6, zz), mat(wood_dark))
			deco(Vector3(0.14, 1.24, 1.94), Vector3(wx - side * 0.02, hw - 1.6, zz), glass)
			deco(Vector3(0.16, 0.07, 1.94), Vector3(wx - side * 0.03, hw - 1.6, zz), mat(wood_dark))
			deco(Vector3(0.16, 1.24, 0.07), Vector3(wx - side * 0.03, hw - 1.6, zz), mat(wood_dark))
		zz -= 9.0

	# Lámparas colgantes de fábrica: sobre los pasillos y una grande sobre la montaña
	var pdim := Zones.pile_dims(i)
	var pz := pile_z()
	var n_rows := maxi(2, int(round(l / 11.0)))
	for k in n_rows:
		var lz := zf - l * (k + 0.5) / n_rows
		for side in [-1.0, 1.0]:
			var lx: float = side * minf(half - 3.0, pdim.x + 3.0)
			_lamp(0, Vector3(lx, hw - 0.9, lz), pk - rise * absf(lx) / half, 1.7)
		if absf(lz - pz) > pdim.x + 2.0:
			_lamp(0, Vector3(0, hw - 0.6, lz), pk, 1.5)
	_lamp(i, Vector3(0, minf(pk - 1.2, pdim.y + 2.6), pz), pk, 3.2, true)

	# Estanterías, cajas y barriles contra las paredes (lejos de los tableros)
	for k in 4 + i:
		var side := -1.0 if k % 2 == 0 else 1.0
		var front := k % 4 < 2
		var sz := rng.randf_range(zf - 3.0, pz + pdim.x * 0.6 + 2.5) if front else rng.randf_range(pz - pdim.x * 0.6 - 2.5, zb + 2.0)
		if front and side < 0:
			continue  # ahí va el banco de trabajo
		if rng.randf() < 0.55:
			_shelf(Vector3(side * (half - 0.7), 0, sz), side, rng)
		else:
			_crates(Vector3(side * (half - 1.2), 0, sz), rng)
	for k in 2 + i:
		var bx := rng.randf_range(-half + 1.2, half - 1.2)
		if absf(bx) < pdim.x + 6.5:
			bx = signf(bx + 0.01) * (half - 1.0)
		_barrel(Vector3(bx, 0, rng.randf_range(zb + 2.0, zf - 3.0)), rng)

	# Cartel de la zona colgado de la cercha
	var sy := minf(hw - 1.2, 4.4)
	deco(Vector3(7.6, 1.3, 0.12), Vector3(0, sy, zf - 2.25 - 0.2), mat(Color(0.2, 0.12, 0.08)))
	deco(Vector3(7.3, 1.05, 0.14), Vector3(0, sy, zf - 2.25 - 0.2), mat(Color(0.62, 0.38, 0.2)))
	for cx in [-3.0, 3.0]:
		deco(Vector3(0.03, hw - sy - 0.6, 0.03), Vector3(cx, (hw + sy + 0.6) / 2.0, zf - 2.45), mat(Color(0.15, 0.15, 0.15)))
	sign_label("LA TRASTIENDA · %s" % Zones.zone_name(i).to_upper(), Vector3(0, sy, zf - 2.25 - 0.2 + 0.09), 80, UI.CREAM)
	if not OS.get_cmdline_user_args().has("--nodecor"):
		_decorate(i, half, hw, pk, zf, zb, pz, pdim.x)
	_target = self


# ------------------------------------------------------------------ decoración

func _cyl_mesh(r_top: float, r_bot: float, h: float, seg := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = seg
	return c


func _mesh(m: Mesh, pos: Vector3, mt: Material, rot := Vector3.ZERO, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mt
	mi.position = pos
	mi.rotation = rot
	(parent if parent != null else _target).add_child(mi)
	return mi


func _glow_mat(c: Color, e := 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	return m


## Un cuarto con vida: guirnalda de focos, polvo en el aire, el rincón de Mateo,
## llaveros colgados y, con cada entrega, las cosas de su historia.
func _decorate(i: int, half: float, hw: float, pk: float, zf: float, zb: float, pz: float, R: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9000 + i
	var wood := mat(Color(0.5, 0.32, 0.18))
	var dark := mat(Color(0.2, 0.13, 0.08))
	var metal := mat(Color(0.4, 0.42, 0.45), 0.45, 0.7)
	var paper := mat(Color(0.95, 0.9, 0.78))

	# --- Guirnalda de focos de colores entre las cerchas (no ilumina: solo brilla)
	var bulbs := []
	var bulb_cols := []
	var cords := []
	var pal := [Color(1.0, 0.75, 0.35), Color(1.0, 0.45, 0.3), Color(0.5, 0.85, 1.0), Color(0.7, 1.0, 0.5), Color(1.0, 0.9, 0.6)]
	var zz := zf - 2.25
	var lines := 0
	while zz > zb + 1.0 and lines < 12:
		var z2 := zz - 4.5
		if z2 < zb + 1.0:
			break
		for side in [-1.0, 1.0]:
			var a := Vector3(side * (half - 0.4), hw - 0.1, zz)
			var b := Vector3(side * 1.5, hw + 0.25, z2 + 2.25)
			var n := 9
			for k in n + 1:
				var t := float(k) / n
				var p := a.lerp(b, t) - Vector3(0, sin(t * PI) * 0.9, 0)
				if k < n:
					var q := a.lerp(b, t + 1.0 / n) - Vector3(0, sin((t + 1.0 / n) * PI) * 0.9, 0)
					var mid := (p + q) / 2.0
					var d := q - p
					cords.append(Transform3D(Basis.looking_at(d.normalized(), Vector3.UP) * Basis.from_scale(Vector3(1, 1, d.length())), mid))
				bulbs.append(Transform3D(Basis.IDENTITY, p - Vector3(0, 0.09, 0)))
				bulb_cols.append(pal[(k + lines) % pal.size()])
		zz -= 9.0
		lines += 1
	if not bulbs.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var sm := SphereMesh.new()
		sm.radius = 0.07
		sm.height = 0.14
		sm.radial_segments = 8
		sm.rings = 4
		mm.mesh = sm
		mm.instance_count = bulbs.size()
		for k in bulbs.size():
			mm.set_instance_transform(k, bulbs[k])
			mm.set_instance_color(k, bulb_cols[k])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		var bm := StandardMaterial3D.new()
		bm.vertex_color_use_as_albedo = true
		bm.emission_enabled = true
		bm.emission = Color(1, 0.85, 0.6)
		bm.emission_energy_multiplier = 2.2
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = bm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_target.add_child(mi)
		lamps.append({"light": null, "mat": bm, "energy": 0.0, "emission": 2.2, "pos": Vector3(0, hw, zf), "zone": i})
		mm_boxes(Vector3(0.012, 0.012, 1.0), cords, [Color(0.08, 0.08, 0.08)])

	# --- Polvo flotando en la luz
	var dust := CPUParticles3D.new()
	dust.amount = 160
	dust.lifetime = 9.0
	dust.preprocess = 9.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(half * 0.8, hw * 0.45, (zf - zb) * 0.4)
	dust.position = Vector3(0, hw * 0.5, (zf + zb) / 2.0)
	dust.direction = Vector3(0.3, 1, 0.1)
	dust.spread = 180.0
	dust.gravity = Vector3(0, -0.01, 0)
	dust.initial_velocity_min = 0.02
	dust.initial_velocity_max = 0.08
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.2
	var dq := QuadMesh.new()
	dq.size = Vector2(0.035, 0.035)
	dust.mesh = dq
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color(1.0, 0.9, 0.7, 0.35)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dust.material_override = dm
	_target.add_child(dust)

	# --- Cartel pintado de la cerrajería sobre la pared del fondo
	var sb := deco(Vector3(9.0, 1.6, 0.12), Vector3(0, minf(hw + 0.4, pk - 1.5), zb + 0.25), mat(Color(0.16, 0.3, 0.26)))
	deco(Vector3(9.3, 1.9, 0.08), Vector3(0, 0, -0.04), mat(Color(0.75, 0.6, 0.3), 0.4, 0.5), Vector3.ZERO, sb)
	var title := sign_label("CERRAJERÍA MATEO", Vector3(0, sb.position.y + 0.18, zb + 0.34), 150, Color(1.0, 0.86, 0.45))
	title.pixel_size = 0.0065
	sign_label("DESDE 1961 · COPIAS AL MINUTO", Vector3(0, sb.position.y - 0.5, zb + 0.34), 70, UI.CREAM)

	# --- Llaveros colgados de clavos en las paredes laterales (entre las ventanas)
	var key_xf := []
	var key_col := []
	for side in [-1.0, 1.0]:
		var nail_z := zf - 7.0
		while nail_z > zb + 4.0:
			if rng.randf() < 0.7:
				var y := rng.randf_range(2.2, 3.0)
				var wx: float = side * (half - 0.09)
				deco(Vector3(0.06, 0.04, 0.04), Vector3(wx, y, nail_z), metal)
				deco(Vector3(0.02, 0.16, 0.16), Vector3(wx - side * 0.02, y - 0.12, nail_z), metal, Vector3(PI / 4.0, 0, 0))
				for k in rng.randi_range(4, 9):
					var b := Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5)) * Basis(Vector3.BACK, -PI / 2.0 + rng.randf_range(-0.3, 0.3)) * Basis(Vector3.RIGHT, PI / 2.0)
					key_xf.append(Transform3D(b.scaled(Vector3.ONE * 0.9), Vector3(wx - side * 0.04, y - 0.18, nail_z + rng.randf_range(-0.08, 0.08))))
					key_col.append(KF.type_color(rng.randi() % 5).darkened(rng.randf_range(0.0, 0.25)))
			nail_z -= rng.randf_range(2.2, 3.5)
	if not key_xf.is_empty():
		var mm2 := MultiMesh.new()
		mm2.transform_format = MultiMesh.TRANSFORM_3D
		mm2.use_colors = true
		mm2.mesh = KF.key_mesh()
		mm2.instance_count = key_xf.size()
		for k in key_xf.size():
			mm2.set_instance_transform(k, key_xf[k])
			mm2.set_instance_color(k, key_col[k])
		var kmi := MultiMeshInstance3D.new()
		kmi.multimesh = mm2
		kmi.material_override = KF.multimesh_material()
		_target.add_child(kmi)

	# --- El rincón de Mateo (adelante a la derecha): sillón, mesita, radio, alfombra, lámpara de pie
	var cx := half - 2.6
	var cz := zf - 3.2
	_mesh(_cyl_mesh(1.5, 1.5, 0.02, 24), Vector3(cx - 0.4, 0.012, cz), mat(Color(0.55, 0.18, 0.15), 0.95), Vector3.ZERO).scale = Vector3(1, 1, 0.7)
	_mesh(_cyl_mesh(1.25, 1.25, 0.022, 24), Vector3(cx - 0.4, 0.014, cz), mat(Color(0.85, 0.68, 0.35), 0.95)).scale = Vector3(1, 1, 0.7)
	var chair := Node3D.new()
	chair.position = Vector3(cx + 0.3, 0, cz)
	chair.rotation.y = -PI / 2.0 - 0.5
	_target.add_child(chair)
	var cloth := mat(Color(0.32, 0.45, 0.38), 0.9)
	box(Vector3(1.0, 0.45, 0.9), Vector3(0, 0.3, 0), cloth, Vector3.ZERO, chair)
	deco(Vector3(1.0, 0.9, 0.22), Vector3(0, 0.85, 0.42), cloth, Vector3(-0.15, 0, 0), chair)
	for sx in [-0.55, 0.55]:
		deco(Vector3(0.2, 0.62, 0.9), Vector3(sx, 0.42, 0), cloth, Vector3.ZERO, chair)
	deco(Vector3(0.85, 0.12, 0.7), Vector3(0, 0.58, -0.05), mat(Color(0.4, 0.55, 0.47), 0.9), Vector3.ZERO, chair)
	# mesita con radio y taza
	var tx := cx - 1.0
	var tz := cz - 0.9
	_mesh(_cyl_mesh(0.38, 0.38, 0.05, 16), Vector3(tx, 0.62, tz), wood)
	_mesh(_cyl_mesh(0.04, 0.06, 0.6, 8), Vector3(tx, 0.3, tz), dark)
	var radio := deco(Vector3(0.42, 0.26, 0.2), Vector3(tx + 0.05, 0.78, tz), mat(Color(0.55, 0.3, 0.16), 0.5), Vector3(0, 0.4, 0))
	deco(Vector3(0.2, 0.16, 0.02), Vector3(-0.08, 0, 0.101), mat(Color(0.85, 0.78, 0.6)), Vector3.ZERO, radio)
	_mesh(_cyl_mesh(0.035, 0.035, 0.03, 10), Vector3(0.12, 0.03, 0.105), mat(Color(0.15, 0.1, 0.08)), Vector3(PI / 2.0, 0, 0), radio)
	_mesh(_cyl_mesh(0.045, 0.04, 0.09, 12), Vector3(tx - 0.2, 0.69, tz + 0.12), mat(Color(0.95, 0.95, 0.92), 0.4))
	_mesh(_cyl_mesh(0.04, 0.04, 0.005, 12), Vector3(tx - 0.2, 0.735, tz + 0.12), mat(Color(0.25, 0.14, 0.07), 0.2))
	# lámpara de pie con luz cálida
	var lx := cx + 0.9
	var lz := cz - 1.0
	_mesh(_cyl_mesh(0.2, 0.22, 0.04, 14), Vector3(lx, 0.02, lz), dark)
	_mesh(_cyl_mesh(0.02, 0.02, 1.6, 6), Vector3(lx, 0.8, lz), metal)
	var shade := _mesh(_cyl_mesh(0.17, 0.3, 0.35, 16), Vector3(lx, 1.68, lz), _glow_mat(Color(1.0, 0.82, 0.55), 0.8))
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fl := OmniLight3D.new()
	fl.position = Vector3(lx, 1.5, lz)
	fl.light_color = Color(1.0, 0.75, 0.45)
	fl.light_energy = 1.2
	fl.omni_range = 5.0
	_target.add_child(fl)
	lamps.append({"light": fl, "mat": shade.material_override, "energy": 1.2, "emission": 0.8, "pos": fl.position, "zone": i})
	# perchero con el sombrero y una bufanda
	var hx := half - 0.6
	var hz := cz + 1.6
	_mesh(_cyl_mesh(0.03, 0.03, 1.8, 6), Vector3(hx, 0.9, hz), dark)
	_mesh(_cyl_mesh(0.25, 0.25, 0.03, 12), Vector3(hx, 0.02, hz), dark)
	_mesh(_cyl_mesh(0.13, 0.15, 0.12, 14), Vector3(hx, 1.86, hz), mat(Color(0.25, 0.2, 0.18)))
	_mesh(_cyl_mesh(0.24, 0.24, 0.015, 16), Vector3(hx, 1.8, hz), mat(Color(0.25, 0.2, 0.18)))
	deco(Vector3(0.08, 0.7, 0.18), Vector3(hx - 0.06, 1.35, hz), mat(Color(0.7, 0.2, 0.18), 0.95), Vector3(0, 0, 0.1))
	# calendario de 1974 y la foto de Mateo con Elena en la pared del frente
	var cal := deco(Vector3(0.6, 0.85, 0.03), Vector3(half - 1.6, 2.0, zf - 0.05), paper)
	deco(Vector3(0.6, 0.3, 0.035), Vector3(0, 0.27, 0), mat(Color(0.7, 0.2, 0.15)), Vector3.ZERO, cal)
	var cl := sign_label("1974", Vector3(half - 1.6, 2.27, zf - 0.1), 46, UI.CREAM, PI)
	cl.outline_size = 6
	var photo := deco(Vector3(0.55, 0.42, 0.04), Vector3(half - 3.0, 2.1, zf - 0.05), mat(Color(0.32, 0.2, 0.1), 0.6))
	deco(Vector3(0.45, 0.32, 0.01), Vector3(0, 0, -0.025), mat(Color(0.82, 0.74, 0.58)), Vector3.ZERO, photo)
	for px in [-0.08, 0.08]:
		deco(Vector3(0.08, 0.18, 0.01), Vector3(px, -0.03, -0.03), mat(Color(0.35, 0.28, 0.22)), Vector3.ZERO, photo)
		_mesh(_cyl_mesh(0.035, 0.035, 0.01, 10), Vector3(px, 0.09, -0.03), mat(Color(0.35, 0.28, 0.22)), Vector3(PI / 2.0, 0, 0), photo)

	# --- Escalera apoyada, escoba y balde junto a la pared izquierda (atrás)
	var lad := Node3D.new()
	lad.position = Vector3(-half + 0.55, 0, pz - R * 0.2)
	lad.rotation = Vector3(0, 0, -0.18)
	_target.add_child(lad)
	for sz in [-0.25, 0.25]:
		deco(Vector3(0.06, 3.6, 0.06), Vector3(0, 1.8, sz), wood, Vector3.ZERO, lad)
	for k in 9:
		deco(Vector3(0.04, 0.04, 0.5), Vector3(0, 0.3 + k * 0.38, 0), wood, Vector3.ZERO, lad)
	_mesh(_cyl_mesh(0.02, 0.02, 1.4, 6), Vector3(-half + 0.3, 0.75, pz - R * 0.2 + 1.2), wood, Vector3(0, 0, 0.12))
	deco(Vector3(0.3, 0.25, 0.08), Vector3(-half + 0.38, 0.12, pz - R * 0.2 + 1.2), mat(Color(0.8, 0.65, 0.3)), Vector3(0, 0, 0.12))
	_mesh(_cyl_mesh(0.2, 0.16, 0.3, 14), Vector3(-half + 0.5, 0.15, pz - R * 0.2 + 1.8), mat(Color(0.35, 0.5, 0.65), 0.5, 0.5))

	# --- Máquina de copiar llaves sobre el banco de trabajo
	var bx := -half + 1.0
	var bz := zf - 4.5
	var km := Node3D.new()
	km.position = Vector3(bx + 0.1, 1.01, bz + 0.4)
	_target.add_child(km)
	deco(Vector3(0.5, 0.22, 0.4), Vector3(0, 0.11, 0), mat(Color(0.2, 0.4, 0.6), 0.5, 0.4), Vector3.ZERO, km)
	_mesh(_cyl_mesh(0.14, 0.14, 0.04, 18), Vector3(0.05, 0.36, -0.1), metal, Vector3(PI / 2.0, 0, 0), km)
	_mesh(_cyl_mesh(0.03, 0.03, 0.25, 8), Vector3(0.05, 0.36, 0.05), dark, Vector3(PI / 2.0, 0, 0), km)
	deco(Vector3(0.18, 0.08, 0.12), Vector3(-0.12, 0.26, 0.08), metal, Vector3.ZERO, km)
	var lampb := _mesh(_cyl_mesh(0.05, 0.12, 0.14, 12), Vector3(bx - 0.2, 1.5, bz - 0.9), _glow_mat(Color(1.0, 0.85, 0.5), 1.0), Vector3(0.6, 0, 0))
	lampb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh(_cyl_mesh(0.015, 0.015, 0.5, 6), Vector3(bx - 0.25, 1.25, bz - 0.95), metal)
	var bl := OmniLight3D.new()
	bl.position = Vector3(bx, 1.4, bz - 0.6)
	bl.light_color = Color(1.0, 0.8, 0.5)
	bl.light_energy = 0.9
	bl.omni_range = 3.5
	_target.add_child(bl)
	lamps.append({"light": bl, "mat": lampb.material_override, "energy": 0.9, "emission": 1.0, "pos": bl.position, "zone": i})

	# --- Con cada entrega llegan cosas de la historia de Mateo (al fondo del cuarto)
	var back_z := pz - R - 2.5
	var slots := []
	for k in 4:
		slots.append(Vector3(lerpf(-half + 4.0, half - 4.0, (k + 0.5) / 4.0), 0, back_z - 2.5 if k % 2 == 0 else back_z - 4.5))
	if i >= 1:
		_story_shelf(slots[0], rng)
	if i >= 2:
		_moving_boxes(slots[1], rng)
	if i >= 3:
		_filing_cabinets(slots[2])
	if i >= 4:
		_vitrine(slots[3], rng)


## La estantería del 68 con las cajas de la escuela.
func _story_shelf(p: Vector3, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.position = p
	_target.add_child(root)
	var wm := mat(Color(0.55, 0.36, 0.2))
	box(Vector3(4.2, 3.4, 0.9), Vector3(0, 1.7, 0), wm, Vector3.ZERO, root).visible = false
	for sx in [-2.05, 2.05]:
		deco(Vector3(0.1, 3.4, 0.9), Vector3(sx, 1.7, 0), wm, Vector3.ZERO, root)
	for k in 5:
		var y := 0.1 + k * 0.78
		deco(Vector3(4.2, 0.06, 0.9), Vector3(0, y, 0), wm, Vector3.ZERO, root)
		if k < 4:
			var x := -1.9
			while x < 1.7:
				var w := rng.randf_range(0.45, 0.7)
				var h := rng.randf_range(0.35, 0.6)
				var c := Color(0.68, 0.5, 0.3).darkened(rng.randf_range(0.0, 0.3))
				deco(Vector3(w, h, 0.6), Vector3(x + w / 2.0, y + h / 2.0 + 0.03, 0), mat(c), Vector3.ZERO, root)
				x += w + 0.06
	var l := sign_label("ESCUELA · 1968", Vector3(0, 3.65, 0.1), 70, UI.CREAM)
	l.reparent(root, false)


## Cajas de mudanza con etiquetas de Elena.
func _moving_boxes(p: Vector3, rng: RandomNumberGenerator) -> void:
	var labels := ["COCINA", "FOTOS", "ELENA", "LIBROS", "LLAVES (?)", "NAVIDAD", "TALLER"]
	var card := Color(0.72, 0.55, 0.34)
	for k in 9:
		var s := Vector3(rng.randf_range(0.7, 1.0), rng.randf_range(0.5, 0.7), rng.randf_range(0.6, 0.8))
		var col := k % 3
		var row := k / 3
		var pos := p + Vector3((col - 1) * 1.05 + rng.randf_range(-0.1, 0.1), s.y / 2.0 + row * 0.62, rng.randf_range(-0.15, 0.15))
		var b := box(s, pos, mat(card.darkened(rng.randf_range(0.0, 0.2))), Vector3(0, rng.randf_range(-0.2, 0.2), 0))
		deco(Vector3(s.x + 0.01, 0.06, 0.12), Vector3(0, s.y / 2.0, 0), mat(Color(0.8, 0.7, 0.45), 0.5), Vector3.ZERO, b)
		var lbl := Label3D.new()
		lbl.text = labels[k % labels.size()]
		lbl.font = UI.display()
		lbl.font_size = 48
		lbl.pixel_size = 0.004
		lbl.modulate = Color(0.12, 0.1, 0.1)
		lbl.outline_size = 0
		lbl.position = Vector3(0, 0, s.z / 2.0 + 0.01)
		b.add_child(lbl)


## Archivadores metálicos del pueblo.
func _filing_cabinets(p: Vector3) -> void:
	var green := mat(Color(0.35, 0.45, 0.38), 0.5, 0.5)
	var handle := mat(Color(0.8, 0.8, 0.78), 0.3, 0.8)
	for k in 4:
		var c := box(Vector3(0.75, 1.6, 0.8), p + Vector3((k - 1.5) * 0.8, 0.8, 0), green)
		for d in 4:
			var y := -0.6 + d * 0.4
			deco(Vector3(0.68, 0.34, 0.02), Vector3(0, y, 0.41), mat(Color(0.4, 0.5, 0.43), 0.5, 0.5), Vector3.ZERO, c)
			deco(Vector3(0.2, 0.04, 0.04), Vector3(0, y + 0.06, 0.44), handle, Vector3.ZERO, c)
			deco(Vector3(0.14, 0.07, 0.01), Vector3(0, y - 0.06, 0.425), mat(Color(0.95, 0.92, 0.8)), Vector3.ZERO, c)
	var l := sign_label("ARCHIVO DEL PUEBLO", p + Vector3(0, 1.95, 0.2), 60, UI.CREAM)
	l.outline_size = 12


## La vitrina de Elena: llaves sobre terciopelo, con luz propia.
func _vitrine(p: Vector3, rng: RandomNumberGenerator) -> void:
	var wood := mat(Color(0.4, 0.22, 0.12), 0.4)
	box(Vector3(2.4, 0.9, 0.9), p + Vector3(0, 0.45, 0), wood)
	deco(Vector3(2.3, 0.04, 0.8), p + Vector3(0, 0.92, 0), mat(Color(0.45, 0.08, 0.12), 0.95))
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.8, 0.95, 1.0, 0.18)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.metallic = 0.2
	deco(Vector3(2.3, 0.7, 0.8), p + Vector3(0, 1.3, 0), glass)
	for sx in [-1.17, 1.17]:
		deco(Vector3(0.05, 0.72, 0.84), p + Vector3(sx, 1.3, 0), wood)
	deco(Vector3(2.4, 0.05, 0.9), p + Vector3(0, 1.67, 0), wood)
	for k in 9:
		var mi := MeshInstance3D.new()
		mi.mesh = KF.key_mesh()
		mi.material_override = KF.solid_material(k % 5)
		mi.position = p + Vector3(-0.95 + k * 0.24, 0.95, rng.randf_range(-0.15, 0.15))
		mi.rotation.y = rng.randf_range(-0.4, 0.4)
		mi.scale = Vector3.ONE * 1.4
		_target.add_child(mi)
	var vl := OmniLight3D.new()
	vl.position = p + Vector3(0, 1.5, 0.2)
	vl.light_color = Color(1.0, 0.85, 0.6)
	vl.light_energy = 1.0
	vl.omni_range = 3.0
	_target.add_child(vl)
	var l := sign_label("LA VITRINA DE ELENA", p + Vector3(0, 2.0, 0.2), 60, UI.CREAM)
	l.outline_size = 12


func _lamp(zone: int, pos: Vector3, ceiling: float, energy: float, big := false) -> void:
	var cord := ceiling - pos.y
	if cord > 0.1:
		deco(Vector3(0.025, cord, 0.025), pos + Vector3(0, cord / 2.0 + 0.2, 0), mat(Color(0.08, 0.08, 0.08)))
	var shade := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.16 if not big else 0.3
	cm.bottom_radius = 0.6 if not big else 1.3
	cm.height = 0.42 if not big else 0.8
	cm.radial_segments = 16
	cm.cap_bottom = false
	shade.mesh = cm
	shade.material_override = mat(Color(0.16, 0.32, 0.27), 0.4, 0.6)
	shade.position = pos + Vector3(0, 0.12 if not big else 0.3, 0)
	_target.add_child(shade)
	var bulb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.13 if not big else 0.26
	sm.height = sm.radius * 2.0
	bulb.mesh = sm
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(1, 0.92, 0.7)
	bm.emission_enabled = true
	bm.emission = Color(1, 0.82, 0.5)
	bm.emission_energy_multiplier = 4.0
	bulb.material_override = bm
	bulb.position = pos
	_target.add_child(bulb)
	var light := OmniLight3D.new()
	light.position = pos - Vector3(0, 0.3, 0)
	light.light_color = Color(1.0, 0.8, 0.55)
	light.light_energy = energy
	light.omni_range = 16.0 if not big else 26.0 + zone * 3.0
	light.omni_attenuation = 0.8
	_target.add_child(light)
	lamps.append({"light": light, "mat": bm, "energy": energy, "emission": 4.0, "pos": pos, "zone": zone})


func _shelf(p: Vector3, side: float, rng: RandomNumberGenerator) -> void:
	var wm := mat(Color(0.45, 0.3, 0.18))
	var h := 2.6
	var w := 3.2
	var root := Node3D.new()
	root.position = p
	_target.add_child(root)
	box(Vector3(0.9, h, w), Vector3(0, h / 2.0, 0), mat(Color(0.2, 0.13, 0.08)), Vector3.ZERO, root).visible = false
	for zs in [-w / 2.0, w / 2.0]:
		deco(Vector3(0.9, h, 0.08), Vector3(0, h / 2.0, zs), wm, Vector3.ZERO, root)
	for k in 4:
		var y := 0.15 + k * 0.78
		deco(Vector3(0.9, 0.06, w), Vector3(0, y, 0), wm, Vector3.ZERO, root)
		var zc := -w / 2.0 + 0.3
		while zc < w / 2.0 - 0.3:
			var s := Vector3(rng.randf_range(0.4, 0.7), rng.randf_range(0.25, 0.55), rng.randf_range(0.3, 0.6))
			if rng.randf() < 0.8:
				var c := Color(0.62, 0.45, 0.28).darkened(rng.randf_range(0.0, 0.35))
				if rng.randf() < 0.2:
					c = KF.type_color(rng.randi() % 5).darkened(0.2)
				deco(s, Vector3(side * 0.05, y + s.y / 2.0 + 0.03, zc + s.z / 2.0), mat(c), Vector3(0, rng.randf_range(-0.2, 0.2), 0), root)
			zc += s.z + rng.randf_range(0.05, 0.25)


func _crates(p: Vector3, rng: RandomNumberGenerator) -> void:
	var y := 0.0
	for k in rng.randi_range(1, 3):
		var s := Vector3(rng.randf_range(1.0, 1.5), rng.randf_range(0.7, 1.0), rng.randf_range(1.0, 1.5))
		var c := Color(0.55, 0.38, 0.22).darkened(rng.randf_range(0.0, 0.3))
		var b := box(s, p + Vector3(rng.randf_range(-0.2, 0.2), y + s.y / 2.0, rng.randf_range(-0.2, 0.2)), mat(c), Vector3(0, rng.randf_range(-0.3, 0.3), 0))
		deco(Vector3(s.x + 0.02, 0.1, s.z + 0.02), Vector3(0, s.y / 2.0 - 0.1, 0), mat(c.darkened(0.3)), Vector3.ZERO, b)
		deco(Vector3(s.x + 0.02, 0.1, s.z + 0.02), Vector3(0, -s.y / 2.0 + 0.1, 0), mat(c.darkened(0.3)), Vector3.ZERO, b)
		y += s.y


func _barrel(p: Vector3, rng: RandomNumberGenerator) -> void:
	var body := StaticBody3D.new()
	body.position = p
	_target.add_child(body)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.45
	cm.bottom_radius = 0.45
	cm.height = 1.15
	mi.mesh = cm
	var cols := [Color(0.25, 0.38, 0.55), Color(0.6, 0.2, 0.15), Color(0.3, 0.45, 0.3)]
	mi.material_override = mat(cols[rng.randi() % cols.size()], 0.6, 0.3)
	mi.position.y = 0.575
	body.add_child(mi)
	for y in [0.2, 0.95]:
		var ring := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.47
		rm.bottom_radius = 0.47
		rm.height = 0.06
		ring.mesh = rm
		ring.material_override = mat(Color(0.2, 0.2, 0.22), 0.4, 0.7)
		ring.position.y = y
		body.add_child(ring)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.45
	sh.height = 1.15
	cs.shape = sh
	cs.position.y = 0.575
	body.add_child(cs)


# ------------------------------------------------------------------ fondo

func _build_final_wall() -> void:
	var w := Zones.width(stage)
	var h := peak(w)
	var z: float = zone_back[0]
	box(Vector3(w + 0.6, h + 0.4, 0.3), Vector3(0, h / 2.0, z - 0.15), mat(Color(0.4, 0.28, 0.2)))
	var door := box(Vector3(2.4, 3.6, 0.25), Vector3(0, 1.8, z + 0.05), mat(Color(0.16, 0.1, 0.12)))
	door.set_meta("kind", "final")
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(1.0, 0.8, 0.4)
	gm.emission_enabled = true
	gm.emission = Color(1.0, 0.75, 0.35)
	gm.emission_energy_multiplier = 1.6
	deco(Vector3(2.8, 4.0, 0.1), Vector3(0, 2.0, z), gm)
	sign_label("LA PUERTA DEL FONDO", Vector3(0, 4.7, z + 0.3), 90)


# ------------------------------------------------------------------ frente: tienda y puerta

func _build_front_and_shop() -> void:
	var w := Zones.width(stage)
	var pk := peak(w)
	var zf := FRONT
	var half := w / 2.0
	var dw := 2.0
	var dh := 2.6
	var wall := mat(Color(0.5, 0.34, 0.22))
	var side_w := half - dw / 2.0
	box(Vector3(side_w, pk, 0.3), Vector3(-(dw / 2.0 + side_w / 2.0), pk / 2.0, zf + 0.15), wall)
	box(Vector3(side_w, pk, 0.3), Vector3(dw / 2.0 + side_w / 2.0, pk / 2.0, zf + 0.15), wall)
	box(Vector3(dw, pk - dh, 0.3), Vector3(0, dh + (pk - dh) / 2.0, zf + 0.15), wall)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var planks := []
	var x := -half + 0.16
	while x < half:
		if absf(x) > dw / 2.0 + 0.1:
			planks.append(Transform3D(Basis.IDENTITY, Vector3(x, pk / 2.0, zf - 0.02)))
		x += 0.32
	mm_boxes(Vector3(0.3, pk, 0.05), planks, _wood_tones(rng, 9, Color(0.62, 0.42, 0.26)))
	var frame := mat(Color(0.22, 0.13, 0.08))
	deco(Vector3(0.14, dh, 0.42), Vector3(-dw / 2.0 - 0.07, dh / 2.0, zf + 0.15), frame)
	deco(Vector3(0.14, dh, 0.42), Vector3(dw / 2.0 + 0.07, dh / 2.0, zf + 0.15), frame)
	deco(Vector3(dw + 0.28, 0.14, 0.42), Vector3(0, dh + 0.07, zf + 0.15), frame)

	# Puerta "PRIVADO" (se abre hacia adentro de la trastienda)
	entry_door = Node3D.new()
	entry_door.position = Vector3(-dw / 2.0, 0, zf + 0.15)
	_target.add_child(entry_door)
	var door := box(Vector3(dw, dh, 0.08), Vector3(dw / 2.0, dh / 2.0, 0), mat(Color(0.33, 0.45, 0.4)), Vector3.ZERO, entry_door)
	var brass := mat(Color(0.9, 0.7, 0.3), 0.3, 0.85)
	for zs in [0.07, -0.07]:
		var knob := MeshInstance3D.new()
		var km := SphereMesh.new()
		km.radius = 0.06
		km.height = 0.12
		knob.mesh = km
		knob.material_override = brass
		knob.position = Vector3(0.8, -0.2, zs)
		door.add_child(knob)
	deco(Vector3(0.9, 0.3, 0.02), Vector3(0, 0.55, 0.05), mat(Color(0.95, 0.92, 0.82)), Vector3.ZERO, door)
	var priv := Label3D.new()
	priv.text = "PRIVADO"
	priv.font = UI.display()
	priv.font_size = 64
	priv.pixel_size = 0.003
	priv.modulate = Color(0.6, 0.12, 0.1)
	priv.position = Vector3(0, 0.55, 0.062)
	door.add_child(priv)

	# Interruptor de luz, por dentro, a la derecha de la puerta
	switch_pos = Vector3(dw / 2.0 + 0.45, 1.35, zf - 0.06)
	deco(Vector3(0.1, 0.15, 0.03), switch_pos, mat(Color(0.93, 0.9, 0.82), 0.5))
	switch_lever = Node3D.new()
	switch_lever.position = switch_pos + Vector3(0, 0, -0.02)
	switch_lever.rotation.x = -0.45
	_target.add_child(switch_lever)
	deco(Vector3(0.025, 0.06, 0.025), Vector3(0, 0.025, 0), mat(Color(0.85, 0.82, 0.75), 0.5), Vector3.ZERO, switch_lever)
	deco(Vector3(0.012, 1.25, 0.012), Vector3(0, switch_pos.y + 0.7, zf - 0.05), mat(Color(0.1, 0.1, 0.1)))

	# Banco de trabajo junto a la entrada
	var bz := zf - 4.5
	var bx := -half + 1.0
	box(Vector3(1.2, 0.12, 3.6), Vector3(bx, 0.95, bz), mat(Color(0.5, 0.33, 0.2)))
	for lz in [-1.6, 1.6]:
		for lx in [-0.5, 0.5]:
			deco(Vector3(0.1, 0.9, 0.1), Vector3(bx + lx, 0.45, bz + lz), mat(Color(0.3, 0.2, 0.12)))
	deco(Vector3(0.3, 0.25, 0.4), Vector3(bx + 0.2, 1.13, bz - 1.1), mat(Color(0.25, 0.3, 0.38), 0.4, 0.6))
	var tools_board := deco(Vector3(0.05, 1.4, 3.4), Vector3(-half + 0.08, 1.9, bz), mat(Color(0.7, 0.55, 0.38)))
	for k in 7:
		deco(Vector3(0.04, rng.randf_range(0.3, 0.6), 0.06), Vector3(0.05, rng.randf_range(-0.3, 0.3), -1.4 + k * 0.45), mat(Color(0.3, 0.3, 0.32), 0.4, 0.7), Vector3(rng.randf_range(-0.3, 0.3), 0, 0), tools_board)
	# Delantal de Mateo colgado
	deco(Vector3(0.04, 0.9, 0.6), Vector3(-half + 0.12, 1.5, bz + 2.4), mat(Color(0.3, 0.38, 0.5)))

	# La tienda (detrás de la puerta): mostrador, llaves vírgenes, luz tenue
	var sw := 9.0
	var sh := 3.2
	var sz0 := zf + 0.3
	var sz1 := zf + SHOP_DEPTH
	var scz := (sz0 + sz1) / 2.0
	box(Vector3(sw, 0.2, SHOP_DEPTH), Vector3(0, -0.1, scz), mat(Color(0.52, 0.34, 0.2)))
	box(Vector3(sw, 0.2, SHOP_DEPTH), Vector3(0, sh + 0.1, scz), mat(Color(0.85, 0.8, 0.7)))
	box(Vector3(0.2, sh, SHOP_DEPTH), Vector3(-sw / 2.0, sh / 2.0, scz), mat(Color(0.62, 0.66, 0.55)))
	box(Vector3(0.2, sh, SHOP_DEPTH), Vector3(sw / 2.0, sh / 2.0, scz), mat(Color(0.62, 0.66, 0.55)))
	box(Vector3(sw, sh, 0.2), Vector3(0, sh / 2.0, sz1), mat(Color(0.62, 0.66, 0.55)))
	box(Vector3(5.0, 1.05, 0.8), Vector3(1.2, 0.525, sz0 + 3.2), mat(Color(0.4, 0.25, 0.15)))
	deco(Vector3(5.1, 0.06, 0.9), Vector3(1.2, 1.08, sz0 + 3.2), mat(Color(0.55, 0.36, 0.2)))
	deco(Vector3(0.5, 0.35, 0.4), Vector3(2.8, 1.3, sz0 + 3.2), mat(Color(0.6, 0.15, 0.12), 0.4, 0.4))
	# Panel con llaves vírgenes en la pared lateral
	var keys := []
	var kcols := []
	for r in 5:
		for c in 12:
			keys.append(Transform3D(Basis(Vector3(0, 0, 1), -PI / 2) * Basis(Vector3(1, 0, 0), PI / 2).scaled(Vector3.ONE * 0.6), Vector3(sw / 2.0 - 0.14, 2.6 - r * 0.32, sz0 + 1.0 + c * 0.42)))
			kcols.append(KF.type_color(rng.randi() % 3))
	deco(Vector3(0.04, 1.8, 5.4), Vector3(sw / 2.0 - 0.1, 1.95, sz0 + 3.3), mat(Color(0.72, 0.58, 0.4)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = KF.key_mesh()
	mm.instance_count = keys.size()
	for k in keys.size():
		mm.set_instance_transform(k, keys[k])
		mm.set_instance_color(k, kcols[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = KF.multimesh_material()
	_target.add_child(mmi)
	var shop_light := OmniLight3D.new()
	shop_light.position = Vector3(0.5, sh - 0.4, scz + 0.5)
	shop_light.light_color = Color(1.0, 0.78, 0.5)
	shop_light.light_energy = 1.1
	shop_light.omni_range = 9.0
	_target.add_child(shop_light)
	var bulb := MeshInstance3D.new()
	var bsm := SphereMesh.new()
	bsm.radius = 0.1
	bsm.height = 0.2
	bulb.mesh = bsm
	var bmat := StandardMaterial3D.new()
	bmat.emission_enabled = true
	bmat.emission = Color(1, 0.8, 0.5)
	bmat.emission_energy_multiplier = 3.0
	bulb.material_override = bmat
	bulb.position = shop_light.position + Vector3(0, 0.25, 0)
	_target.add_child(bulb)


# ------------------------------------------------------------------ luces

## 0 = todo apagado, 1 = todo prendido.
func set_lights(on: float) -> void:
	for lp in lamps:
		set_lamp(lp, on)
	env.ambient_light_energy = lerpf(AMBIENT_OFF, AMBIENT_ON, on)


func set_lamp(lp: Dictionary, on: float) -> void:
	if lp["light"] != null:
		(lp["light"] as OmniLight3D).light_energy = float(lp["energy"]) * on
	(lp["mat"] as StandardMaterial3D).emission_energy_multiplier = float(lp["emission"]) * on
	(lp["mat"] as StandardMaterial3D).albedo_color = Color(0.25, 0.23, 0.2).lerp(Color(1, 0.92, 0.7), on)
