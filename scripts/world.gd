extends Node3D
## La trastienda de la cerrajería de Don Mateo: un cobertizo de tablas con techo de lámina
## y cerchas de madera, que por dentro es muchísimo más grande que por fuera.
## Adelante está la tienda (mostrador, llaves vírgenes) y la puerta "PRIVADO" con el
## interruptor de la luz. Es UN solo cuarto, armado desde el principio a su tamaño final,
## con la montaña del millón y las cosas de la historia de Mateo.

const Zones = preload("res://scripts/zones.gd")
const UI = preload("res://scripts/ui.gd")
const KF = preload("res://scripts/key_factory.gd")
const T = preload("res://scripts/i18n.gd")
const CatScript = preload("res://scripts/cat.gd")

const FRONT := 16.0
const SHOP_DEPTH := 7.0
const AMBIENT_ON := 0.38
const AMBIENT_OFF := 0.015

var zone_front: Array[float] = []
var zone_back: Array[float] = []
var entry_door: Node3D             # bisagra de la puerta tienda → trastienda
var switch_lever: Node3D
var switch_pos := Vector3.ZERO
var shop_bell: Node3D           # campanita de la puerta: suena cuando llega un pedido
var env: Environment
var lamps: Array = []              # {light, mat, energy, emission, pos, zone}
var _mats: Dictionary = {}
var _target: Node3D = self      # dónde se agregan las piezas (la nave que se está armando)
var stage := 0
var radio_pos := Vector3(8, 1, 12)   # dónde suena la radio de Mateo
const WINDOW_GLOW := 0.33
var window_mat: StandardMaterial3D   # vidrio de las ventanas (los relámpagos lo encienden)
var candado: Node3D                  # el gato


## Relámpago: las ventanas se ponen blancas un instante (dos destellos) y el cuarto se aclara.
func lightning(host: Node) -> void:
	if window_mat == null or env == null:
		return
	var amb0 := env.ambient_light_energy
	var tw := host.create_tween()
	for k in [5.5, 0.0, 9.0]:
		var e: float = WINDOW_GLOW + k
		tw.tween_property(window_mat, "emission_energy_multiplier", e, 0.05)
		tw.parallel().tween_property(env, "ambient_light_energy", amb0 + k * 0.05, 0.05)
		tw.tween_interval(0.06)
	tw.tween_property(window_mat, "emission_energy_multiplier", WINDOW_GLOW, 0.7).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(env, "ambient_light_energy", amb0, 0.7)
	# a veces el rayo hace parpadear los focos (vuelven a como estaban)
	if randf() < 0.45:
		var snap := []
		for lp in lamps:
			var l: OmniLight3D = lp["light"]
			var m: StandardMaterial3D = lp["mat"]
			snap.append([l, l.light_energy if l else 0.0, m, m.emission_energy_multiplier if m else 0.0])
		var fl := host.create_tween()
		fl.tween_interval(0.12)
		for f in [0.25, 1.0, 0.5, 0.15, 1.0]:
			fl.tween_callback(func():
				for sn in snap:
					if sn[0]:
						(sn[0] as OmniLight3D).light_energy = float(sn[1]) * f
					if sn[2]:
						(sn[2] as StandardMaterial3D).emission_energy_multiplier = float(sn[3]) * f)
			fl.tween_interval(randf_range(0.04, 0.11))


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
	# Ambiente frío y bajo para que las lámparas cálidas hagan charcos de luz
	env.ambient_light_color = Color(0.62, 0.6, 0.68)
	env.ambient_light_energy = AMBIENT_ON
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.16, 0.13, 0.13)
	env.fog_density = 0.014
	env.glow_enabled = load("res://scripts/game_state.gd").quality > 0
	env.glow_intensity = 0.7
	env.glow_bloom = 0.08
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.08
	_cozy_env(env)
	var we := WorldEnvironment.new()
	we.environment = env
	cam_attr = _cozy_camera()
	we.camera_attributes = cam_attr
	_target.add_child(we)
	add_to_group("calidad")

	zone_front.append(FRONT)
	zone_back.append(FRONT - Zones.length(stage))
	_build_segment(stage)
	_build_final_wall()
	_build_front_and_shop()
	_build_window_beam()
	apply_quality.call_deferred()


var cam_attr: CameraAttributesPractical


## Calidad gráfica (Opciones). Se aplica al momento, sin reiniciar: options_panel.gd llama
## a todo el grupo «calidad» cuando cambia.
##   Baja:  resolución 3D al 60 % (FSR), sin antialiasing, sin sombras ni efectos de pantalla.
##   Media: resolución 3D al 80 % (FSR), sin antialiasing, con SSAO, brillo y desenfoque lejano.
##   Alta:  resolución completa, antialiasing 2×, todo prendido (también la niebla volumétrica).
func apply_quality() -> void:
	var q: int = load("res://scripts/game_state.gd").quality
	if env != null:
		_cozy_env(env)
		env.glow_enabled = q >= 1
	if cam_attr != null:
		cam_attr.dof_blur_far_enabled = q >= 1
	if sun_beam != null:
		sun_beam.shadow_enabled = q >= 1
	if not is_inside_tree():
		return
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if q < 2 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = [0.6, 0.8, 1.0][clampi(q, 0, 2)]
	vp.msaa_3d = Viewport.MSAA_2X if q >= 2 else Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if q >= 2 else Viewport.SCREEN_SPACE_AA_FXAA


# ------------------------------------------------------------------ atmósfera cozy
## Forward+: sombras de contacto (SSAO), niebla volumétrica cálida, brillo suave y un
## ambiente azul violáceo para que las luces ámbar resalten. En calidad baja se apaga
## lo caro (opciones → calidad gráfica).
const COZY_AMBIENT := Color("26294A")
const COZY_SUN := Color("FFB86C")


func _cozy_env(e: Environment) -> void:
	var q: int = load("res://scripts/game_state.gd").quality
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.ambient_light_color = COZY_AMBIENT.lerp(Color(0.62, 0.6, 0.68), 0.35)
	e.ssao_enabled = q >= 1
	e.ssao_radius = 1.2
	e.ssao_intensity = 2.2
	e.ssao_power = 1.6
	e.ssao_detail = 0.6
	e.glow_enabled = q >= 1
	e.glow_intensity = 0.55
	e.glow_strength = 0.9
	e.glow_bloom = 0.06
	e.glow_hdr_threshold = 1.1
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	e.volumetric_fog_enabled = q >= 2
	e.volumetric_fog_density = 0.025
	e.volumetric_fog_albedo = Color(0.5, 0.42, 0.34)
	e.volumetric_fog_anisotropy = 0.55
	e.volumetric_fog_length = 48.0
	e.volumetric_fog_ambient_inject = 0.0
	# la niebla clásica queda muy tenue (la volumétrica hace el trabajo)
	e.fog_density = 0.006 if q >= 2 else 0.014


## Profundidad de campo lejana suave: efecto de maqueta en miniatura.
func _cozy_camera() -> CameraAttributesPractical:
	var ca := CameraAttributesPractical.new()
	var q: int = load("res://scripts/game_state.gd").quality
	ca.dof_blur_far_enabled = q >= 1
	ca.dof_blur_far_distance = 26.0
	ca.dof_blur_far_transition = 18.0
	ca.dof_blur_amount = 0.06
	return ca


## Un haz de luz ámbar que entra por una ventana alta del costado y cae sobre la montaña,
## con motas de polvo flotando dentro.
var sun_beam: SpotLight3D


func _build_window_beam() -> void:
	var w := Zones.width(stage)
	var half := w / 2.0
	var pz := pile_z()
	var pd := Zones.pile_dims(stage)
	var src := Vector3(-(half - 0.5), wall_h(w) - 1.2, pz + 4.0)
	var aim := Vector3(0.0, pd.y * 0.35, pz)
	sun_beam = SpotLight3D.new()
	sun_beam.light_color = COZY_SUN
	sun_beam.light_energy = 9.0
	sun_beam.light_volumetric_fog_energy = 6.0
	sun_beam.spot_range = src.distance_to(aim) * 1.6
	sun_beam.spot_angle = 16.0
	sun_beam.spot_angle_attenuation = 0.6
	sun_beam.shadow_enabled = true
	sun_beam.shadow_blur = 2.5
	sun_beam.position = src
	_target.add_child(sun_beam)
	sun_beam.look_at_from_position(src, aim, Vector3.UP)

	# polvo: puntitos cálidos que flotan despacio a lo largo del haz
	var dust := GPUParticles3D.new()
	dust.amount = 220
	dust.lifetime = 14.0
	dust.preprocess = 14.0
	dust.local_coords = false
	var blen := src.distance_to(aim)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.4, 1.4, blen * 0.5)
	pm.gravity = Vector3(0, -0.01, 0)
	pm.initial_velocity_min = 0.02
	pm.initial_velocity_max = 0.08
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.4
	pm.turbulence_noise_speed_random = 0.2
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, 1))
	fade.add_point(0.8, Color(1, 1, 1, 1))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = fade
	pm.color_ramp = gt
	dust.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.025, 0.025)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.vertex_color_use_as_albedo = true
	dm.albedo_color = Color(1.0, 0.85, 0.6, 0.8)
	dm.emission_enabled = true
	dm.emission = Color(1.0, 0.75, 0.45)
	dm.emission_energy_multiplier = 1.5
	q.material = dm
	dust.draw_pass_1 = q
	dust.visibility_aabb = AABB(Vector3(-2, -2, -blen * 0.6), Vector3(4, 4, blen * 1.2))
	_target.add_child(dust)
	dust.look_at_from_position((src + aim) / 2.0, aim, Vector3.UP)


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
	l.text = T.t(text)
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
	box(Vector3(w, 0.2, l), Vector3(0, -0.1, cz), _concrete_mat())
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
	mm_boxes(Vector3(0.05, hw, 0.3), planks, _wood_tones(rng, 9, Color(0.47, 0.36, 0.27)))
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
	if window_mat == null:
		window_mat = StandardMaterial3D.new()
		window_mat.albedo_color = Color(0.1, 0.14, 0.26)
		window_mat.emission_enabled = true
		window_mat.emission = Color(0.55, 0.65, 1.0)
		window_mat.emission_energy_multiplier = WINDOW_GLOW
	var glass := window_mat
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
	_lamp(i, Vector3(0, minf(pk - 1.2, pdim.y + 2.6), pz), pk, 4.2, true)
	# Luces de relleno (invisibles) para que el pie de la montaña brille y no quede negro
	for side: float in [-1.0, 1.0]:
		var fill := OmniLight3D.new()
		fill.position = Vector3(side * pdim.x * 0.55, pdim.y * 0.35 + 1.0, pz + pdim.x + 2.5)
		fill.light_color = Color(1.0, 0.78, 0.5)
		fill.light_energy = 1.4
		fill.omni_range = pdim.x * 1.3 + 3.0
		fill.omni_attenuation = 1.2
		_target.add_child(fill)
		lamps.append({"light": fill, "mat": null, "energy": 1.4, "emission": 0.0, "pos": fill.position, "zone": i})

	# Estanterías, cajas y barriles contra las paredes (lejos de los tableros)
	# Las paredes llenas de cosas de punta a punta (deja libre el banco y el rincón de Mateo)
	for side: float in [-1.0, 1.0]:
		var sz := zf - (7.5 if side < 0 else 6.8)
		while sz > zb + 2.0:
			var r := rng.randf()
			if r < 0.45:
				_shelf(Vector3(side * (half - 0.7), 0, sz - 1.3), side, rng)
				sz -= 3.3
			elif r < 0.75:
				_crates(Vector3(side * (half - 1.0), 0, sz - 0.8), rng)
				sz -= 2.2
			else:
				for b in rng.randi_range(1, 3):
					_barrel(Vector3(side * (half - 0.7 - (b % 2) * 0.5), 0, sz - 0.5 - b * 0.95), rng)
				sz -= 3.4
			sz -= rng.randf_range(0.2, 0.8)

	# Cartel de la zona colgado de la cercha
	var sy := minf(hw - 1.2, 4.4)
	deco(Vector3(7.6, 1.3, 0.12), Vector3(0, sy, zf - 2.25 - 0.2), mat(Color(0.2, 0.12, 0.08)))
	deco(Vector3(7.3, 1.05, 0.14), Vector3(0, sy, zf - 2.25 - 0.2), mat(Color(0.62, 0.38, 0.2)))
	for cx in [-3.0, 3.0]:
		deco(Vector3(0.03, hw - sy - 0.6, 0.03), Vector3(cx, (hw + sy + 0.6) / 2.0, zf - 2.45), mat(Color(0.15, 0.15, 0.15)))
	# mira hacia adentro del cuarto (antes daba a la pared y desde adentro no se leía)
	sign_label("LA TRASTIENDA DE DON MATEO", Vector3(0, sy, zf - 2.25 - 0.2 - 0.09), 64, UI.CREAM, PI)
	if not OS.get_cmdline_user_args().has("--nodecor"):
		_decorate(i, half, hw, pk, zf, zb, pz, pdim.x)
		var frng := RandomNumberGenerator.new()
		frng.seed = 7000 + i
		_floor_props(i, half, zf, pz, pdim.x, frng)
	_target = self


## Cemento con manchas y poros (ruido), en coordenadas de mundo para que no se estire.
static var _concrete: StandardMaterial3D


func _concrete_mat() -> StandardMaterial3D:
	if _concrete != null:
		return _concrete
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.006
	noise.fractal_octaves = 5
	noise.seed = 61
	var grad := Gradient.new()
	grad.set_color(0, Color(0.36, 0.34, 0.32))
	grad.set_color(1, Color(0.55, 0.52, 0.48))
	var alb := NoiseTexture2D.new()
	alb.width = 512
	alb.height = 512
	alb.seamless = true
	alb.noise = noise
	alb.color_ramp = grad
	var pores := FastNoiseLite.new()
	pores.noise_type = FastNoiseLite.TYPE_CELLULAR
	pores.frequency = 0.05
	pores.seed = 7
	var nrm := NoiseTexture2D.new()
	nrm.width = 512
	nrm.height = 512
	nrm.seamless = true
	nrm.as_normal_map = true
	nrm.bump_strength = 3.0
	nrm.noise = pores
	var m := StandardMaterial3D.new()
	m.albedo_texture = alb
	m.normal_enabled = true
	m.normal_texture = nrm
	m.normal_scale = 0.5
	m.roughness = 0.82
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.12
	_concrete = m
	return m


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


# ------------------------------------------------------------------ modelos (CC0: Kenney, KayKit)

## Escala de cada paquete para que queden a tamaño real.
const MODEL_SCALE := {"kaykit": 0.7, "furniture": 0.22, "factory": 1.0}
static var _model_cache := {}   # ruta → {res, off, size}


static func _model_info(path: String) -> Dictionary:
	if _model_cache.has(path):
		return _model_cache[path]
	var res = load("res://assets/models/" + path)
	var info := {}
	if res != null:
		var n := _instance(res)
		var acc: Array = [null]
		_acc_aabb(n, Transform3D.IDENTITY, acc)
		var a: AABB = acc[0] if acc[0] != null else AABB()
		n.free()
		# punto de apoyo: centro de la base
		info = {"res": res, "off": Vector3(a.get_center().x, a.position.y, a.get_center().z), "size": a.size}
	_model_cache[path] = info
	return info


static func _instance(res) -> Node3D:
	if res is PackedScene:
		return (res as PackedScene).instantiate()
	var mi := MeshInstance3D.new()
	mi.mesh = res
	return mi


static func _acc_aabb(n: Node, xf: Transform3D, acc: Array) -> void:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var a: AABB = t * (n as MeshInstance3D).mesh.get_aabb()
		acc[0] = a if acc[0] == null else (acc[0] as AABB).merge(a)
	for c in n.get_children():
		_acc_aabb(c, t, acc)


## Altura de cada repisa (unidades del .obj) para llenar los libreros.
const SHELF_LEVELS := {
	"furniture/bookcaseClosedWide.obj": [0.7, 3.1, 5.5],
	"furniture/bookcaseOpen.obj": [1.3, 3.7, 6.1],
}


## Un librero de Kenney con sus repisas llenas de cajitas y libros.
func shelf_unit(path: String, pos: Vector3, rot: float, s: float, rng: RandomNumberGenerator, parent: Node = null) -> Node3D:
	var n := model(path, pos, rot, s, true, parent)
	var sc := 0.22 * s
	var w := model_size(path, s).x
	var gap := 2.4 * sc * 0.92
	for raw in SHELF_LEVELS.get(path, []):
		var y: float = raw * sc
		var x := -w / 2.0 + 0.1
		while x < w / 2.0 - 0.2:
			var r := rng.randf()
			var item := ""
			var isc := 1.0
			if r < 0.4:
				item = "furniture/cardboardBoxClosed.obj"
				isc = rng.randf_range(0.42, 0.55)
			elif r < 0.75:
				item = "kaykit/book_set.gltf"
				isc = 1.0
			elif r < 0.85:
				item = "kaykit/book_single.gltf"
				isc = 1.0
			else:
				x += rng.randf_range(0.15, 0.4)
				continue
			var sz := model_size(item, isc)
			if sz.y > gap:
				isc *= gap / sz.y
				sz = model_size(item, isc)
			if x + sz.x > w / 2.0 - 0.08:
				break
			var face := PI if item.begins_with("kaykit") else 0.0
			model(item, Vector3(x + sz.x / 2.0, y, 0), face + rng.randf_range(-0.15, 0.15), isc, false, n)
			x += sz.x + rng.randf_range(0.03, 0.12)
	return n


## Tamaño real (ya escalado) de un modelo.
func model_size(path: String, s := 1.0) -> Vector3:
	var info := _model_info(path)
	if info.is_empty():
		return Vector3.ONE
	return (info["size"] as Vector3) * float(MODEL_SCALE.get(path.get_slice("/", 0), 1.0)) * s


## Pone un modelo con la base centrada en `pos`. Con `collide` lleva una caja de colisión.
func model(path: String, pos: Vector3, rot_y := 0.0, s := 1.0, collide := true, parent: Node = null) -> Node3D:
	var info := _model_info(path)
	if info.is_empty():
		push_warning("modelo no encontrado: " + path)
		return null
	var sc := float(MODEL_SCALE.get(path.get_slice("/", 0), 1.0)) * s
	var root: Node3D = StaticBody3D.new() if collide else Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	var inst := _instance(info["res"])
	inst.scale = Vector3.ONE * sc
	inst.position = -(info["off"] as Vector3) * sc
	root.add_child(inst)
	if collide:
		var size: Vector3 = (info["size"] as Vector3) * sc
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		cs.position.y = size.y / 2.0
		root.add_child(cs)
	(parent if parent != null else _target).add_child(root)
	return root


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
	var sb := deco(Vector3(10.6, 1.7, 0.12), Vector3(0, minf(hw + 0.4, pk - 1.5), zb + 0.25), mat(Color(0.16, 0.3, 0.26)))
	deco(Vector3(10.9, 2.0, 0.08), Vector3(0, 0, -0.04), mat(Color(0.75, 0.6, 0.3), 0.4, 0.5), Vector3.ZERO, sb)
	var title := sign_label("CERRAJERÍA MATEO", Vector3(0, sb.position.y + 0.18, zb + 0.34), 150, Color(1.0, 0.86, 0.45))
	title.pixel_size = 0.0056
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
	var cx := half - 4.0
	var cz := zf - 3.6
	model("kaykit/rug_rectangle_stripes_A.gltf", Vector3(cx, 0.004, cz), 0.0, 1.45, false)
	model("kaykit/couch_pillows.gltf", Vector3(cx, 0, zf - 1.0), PI)
	model("kaykit/armchair_pillows.gltf", Vector3(cx + 2.1, 0, cz - 0.1), -PI / 2.0 - 0.35)
	model("furniture/pottedPlant.obj", Vector3(half - 0.7, 0, cz - 2.2), 0.3)
	model("furniture/pottedPlant.obj", Vector3(cx - 2.2, 0, zf - 0.6), 1.3, 0.8)
	# mesa de centro con radio y taza
	var tx := cx
	var tz := cz
	model("kaykit/table_low.gltf", Vector3(tx, 0, tz), 0.0, 0.8)
	var th := model_size("kaykit/table_low.gltf", 0.8).y
	var radio_body := model("furniture/radio.obj", Vector3(tx + 0.25, th, tz), 0.3, 0.55, true)
	radio_body.set_meta("kind", "radio")
	radio_pos = Vector3(tx + 0.25, th + 0.15, tz)
	# Candado, el gato de Mateo: duerme en el sofá y pasea entre sus lugares
	var cat := CatScript.new()
	cat.spots = [
		Vector3(cx + 0.3, model_size("kaykit/couch_pillows.gltf").y * 0.47, zf - 1.05),
		Vector3(cx - 0.6, 0.01, cz + 0.9),
		Vector3(-half + 3.0, 0, zf - 3.0),
		Vector3(R * 0.5 + 1.5, 0, pz + R + 2.0),
		Vector3(-R * 0.7 - 2.0, 0, pz + R * 0.5 + 1.5),
	]
	cat.avoid_center = Vector3(0, 0, pz)
	cat.avoid_radius = R + 0.8
	_target.add_child(cat)
	cat.place(cat.spots[0])
	cat.rotation.y = 1.2
	candado = cat
	_mesh(_cyl_mesh(0.045, 0.04, 0.09, 12), Vector3(tx - 0.3, th + 0.045, tz + 0.15), mat(Color(0.95, 0.95, 0.92), 0.4))
	_mesh(_cyl_mesh(0.04, 0.04, 0.005, 12), Vector3(tx - 0.3, th + 0.088, tz + 0.15), mat(Color(0.25, 0.14, 0.07), 0.2))
	# tele vieja sobre un mueble, mirando al sillón
	var cab := "kaykit/cabinet_medium_decorated.gltf"
	model(cab, Vector3(cx, 0, cz - 2.4), 0.0, 0.9)
	model("furniture/televisionVintage.obj", Vector3(cx + 0.15, model_size(cab, 0.9).y, cz - 2.4), PI + 0.1, 0.6, false)
	# lámpara de pie con luz cálida
	var lx := cx - 1.7
	var lz := zf - 1.0
	var lamp_path := "kaykit/lamp_standing.gltf"
	model(lamp_path, Vector3(lx, 0, lz), 0.0, 0.9, false)
	var lh := model_size(lamp_path, 0.9).y
	var shade := _mesh(SphereMesh.new(), Vector3(lx, lh - 0.32, lz), _glow_mat(Color(1.0, 0.82, 0.55), 0.8))
	shade.scale = Vector3.ONE * 0.18
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fl := OmniLight3D.new()
	fl.position = Vector3(lx, lh - 0.45, lz)
	fl.light_color = Color(1.0, 0.75, 0.45)
	fl.light_energy = 2.2
	fl.omni_range = 7.0
	_target.add_child(fl)
	lamps.append({"light": fl, "mat": shade.material_override, "energy": 2.2, "emission": 0.8, "pos": fl.position, "zone": i})
	# perchero con el sombrero y una bufanda
	var hx := half - 0.6
	var hz := cz + 1.6
	model("furniture/coatRackStanding.obj", Vector3(hx, 0, hz), 0.0, 1.0, false)
	var ch := model_size("furniture/coatRackStanding.obj").y
	_mesh(_cyl_mesh(0.13, 0.15, 0.12, 14), Vector3(hx, ch + 0.02, hz), mat(Color(0.25, 0.2, 0.18)))
	_mesh(_cyl_mesh(0.24, 0.24, 0.015, 16), Vector3(hx, ch - 0.04, hz), mat(Color(0.25, 0.2, 0.18)))
	deco(Vector3(0.08, 0.7, 0.18), Vector3(hx - 0.12, ch - 0.45, hz), mat(Color(0.7, 0.2, 0.18), 0.95), Vector3(0, 0, 0.1))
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

	# --- Libreros contra la pared del frente, a los dos lados de la puerta
	var wide := "furniture/bookcaseClosedWide.obj"
	var wsz := model_size(wide, 1.25)
	for side: float in [-1.0, 1.0]:
		var fx := 2.0 + wsz.x / 2.0
		var lim := (half - 2.4) if side < 0 else (cx - 2.8)
		while fx + wsz.x / 2.0 < lim:
			shelf_unit(wide, Vector3(side * fx, 0, zf - 0.4), 0.0, 1.25, rng)
			if rng.randf() < 0.6:
				model("furniture/cardboardBoxClosed.obj", Vector3(side * fx + rng.randf_range(-0.4, 0.4), wsz.y, zf - 0.45), rng.randf_range(-0.3, 0.3), 0.8, false)
			fx += wsz.x + 0.05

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
	# bote de basura y cafetera junto al banco de trabajo
	model("furniture/trashcan.obj", Vector3(-half + 1.9, 0, zf - 2.2), 0.4, 0.8)
	model("furniture/kitchenCoffeeMachine.obj", Vector3(-half + 0.9, 1.01, zf - 6.0), -PI / 2.0, 0.8, false)
	model("furniture/plantSmall1.obj", Vector3(-half + 0.85, 1.01, zf - 2.95), 0.0, 1.2, false)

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


## El piso del centro: línea de seguridad alrededor de la montaña, mesa de clasificar,
## tarimas con costales de llaves y cubetas llenas.
func _floor_props(i: int, half: float, zf: float, pz: float, R: float, rng: RandomNumberGenerator) -> void:
	# Línea amarilla punteada alrededor de la montaña
	var dashes := []
	var rr := R + 1.3
	var n := int(TAU * rr / 0.9)
	for k in n:
		var a := TAU * k / n
		var p := Vector3(sin(a) * rr, 0.006, pz + cos(a) * rr)
		dashes.append(Transform3D(Basis(Vector3.UP, a), p))
	mm_boxes(Vector3(0.12, 0.012, 0.5), dashes, [Color(0.95, 0.72, 0.12)], 0.6)

	# Mesa de clasificar a la izquierda del frente: charolas con llaves, banquito y lámpara
	var sx := -half + 4.6
	var sz := zf - 5.2
	var tbl := "kaykit/table_medium_long.gltf"
	model(tbl, Vector3(sx, 0, sz), PI / 2.0, 0.85)
	var th := model_size(tbl, 0.85).y
	model("kaykit/chair_stool_wood.gltf", Vector3(sx + 1.0, 0, sz + 0.4), 0.4, 0.9)
	model("kaykit/chair_stool_wood.gltf", Vector3(sx - 1.0, 0, sz - 0.6), -0.3, 0.9)
	var tray_m := mat(Color(0.3, 0.32, 0.35), 0.5, 0.5)
	var key_xf := []
	var key_col := []
	for t in 4:
		var tp := Vector3(sx + rng.randf_range(-0.25, 0.25), th, sz - 1.0 + t * 0.65)
		deco(Vector3(0.5, 0.06, 0.4), tp + Vector3(0, 0.03, 0), tray_m)
		var col := KF.type_color(t % 5)
		for k in rng.randi_range(5, 10):
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.15, 0.15))
			key_xf.append(Transform3D(b.scaled(Vector3.ONE * 0.8), tp + Vector3(rng.randf_range(-0.18, 0.18), 0.07, rng.randf_range(-0.13, 0.13))))
			key_col.append(col.darkened(rng.randf_range(0.0, 0.2)))
	model("kaykit/lamp_table.gltf", Vector3(sx - 0.2, th, sz + 1.6), 0.0, 0.8, false)

	# Tarimas con costales de llaves al pie de la montaña (a los lados del frente)
	var sack_m := mat(Color(0.56, 0.48, 0.36), 0.95)
	var tie_m := mat(Color(0.35, 0.25, 0.15), 0.9)
	var pallet_m := mat(Color(0.58, 0.44, 0.28))
	for side: float in [-1.0, 1.0]:
		var pp := Vector3(side * (R * 0.55 + 2.6), 0, pz + R + 2.6)
		var pr := rng.randf_range(-0.3, 0.3)
		var pal := box(Vector3(1.4, 0.14, 1.2), pp + Vector3(0, 0.07, 0), pallet_m, Vector3(0, pr, 0))
		for k in 3:
			deco(Vector3(1.4, 0.04, 0.12), Vector3(0, 0.09, -0.5 + k * 0.5), pallet_m.duplicate(), Vector3.ZERO, pal)
		for k in rng.randi_range(3, 5):
			var sp := Vector3(rng.randf_range(-0.4, 0.4), 0.14 + 0.32, rng.randf_range(-0.35, 0.35))
			if k >= 3:
				sp.y += 0.5
			var sack := _mesh(_sphere_mesh(0.34, 0.72), sp, sack_m, Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2)), pal)
			sack.scale = Vector3(1.0, 0.85, 0.9)
			_mesh(_cyl_mesh(0.06, 0.1, 0.12, 8), Vector3(0, 0.36, 0), tie_m, Vector3.ZERO, sack)
		# llaves que se salieron del costal
		for k in 14:
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.15, 0.15))
			key_xf.append(Transform3D(b, pp + Vector3(rng.randf_range(-1.3, 1.3), 0.015, rng.randf_range(0.5, 1.5))))
			key_col.append(KF.type_color(rng.randi() % 2).darkened(rng.randf_range(0.0, 0.25)))

	# Cubetas llenas de llaves
	var bucket_m := mat(Color(0.55, 0.6, 0.66), 0.45, 0.3)
	bucket_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var fill_m := StandardMaterial3D.new()
	fill_m.albedo_texture = KF.key_collage([0, 1])
	fill_m.metallic = 0.3
	fill_m.roughness = 0.4
	var spots := [Vector3(-R * 0.4 - 1.5, 0, pz + R + 3.8), Vector3(R * 0.5 + 0.8, 0, pz + R + 4.2), Vector3(sx + 1.2, 0, sz - 1.6)]
	for bp: Vector3 in spots:
		var bm := _cyl_mesh(0.3, 0.24, 0.45, 16)
		bm.cap_top = false
		_mesh(bm, bp + Vector3(0, 0.225, 0), bucket_m)
		_mesh(_cyl_mesh(0.28, 0.28, 0.02, 16), bp + Vector3(0, 0.38, 0), fill_m)
		# unas llaves asomando por arriba
		for k in 5:
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.BACK, rng.randf_range(0.3, 0.9))
			key_xf.append(Transform3D(b, bp + Vector3(rng.randf_range(-0.12, 0.12), 0.42, rng.randf_range(-0.12, 0.12))))
			key_col.append(KF.type_color(rng.randi() % 2))

	if not key_xf.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = KF.key_mesh()
		mm.instance_count = key_xf.size()
		for k in key_xf.size():
			mm.set_instance_transform(k, key_xf[k])
			mm.set_instance_color(k, key_col[k])
		var kmi := MultiMeshInstance3D.new()
		kmi.multimesh = mm
		kmi.material_override = KF.multimesh_material()
		_target.add_child(kmi)


func _sphere_mesh(r: float, h: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.radial_segments = 12
	s.rings = 6
	return s


## La estantería del 68 con las cajas de la escuela.
func _story_shelf(p: Vector3, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.position = p
	_target.add_child(root)
	var wide := "furniture/bookcaseClosedWide.obj"
	var ws := model_size(wide, 1.3)
	for sx in [-ws.x / 2.0, ws.x / 2.0]:
		shelf_unit(wide, Vector3(sx, 0, 0), PI, 1.3, rng, root)
		for k in 3:
			var path := "furniture/cardboardBoxClosed.obj"
			var bs := rng.randf_range(0.65, 0.85)
			model(path, Vector3(sx + (k - 1) * 0.5, ws.y, rng.randf_range(-0.05, 0.05)), rng.randf_range(-0.2, 0.2), bs, false, root)
	var l := sign_label("ESCUELA · 1968", Vector3(0, ws.y + 1.1, 0.1), 70, UI.CREAM)
	l.reparent(root, false)


## Cajas de mudanza con etiquetas de Elena.
func _moving_boxes(p: Vector3, rng: RandomNumberGenerator) -> void:
	var labels := ["COCINA", "FOTOS", "ELENA", "LIBROS", "LLAVES (?)", "NAVIDAD", "TALLER"]
	var path := "furniture/cardboardBoxClosed.obj"
	var bsz := model_size(path, 1.5)
	for k in 9:
		var col := k % 3
		var row := k / 3
		var pos := p + Vector3((col - 1) * (bsz.x + 0.08) + rng.randf_range(-0.08, 0.08), row * bsz.y, rng.randf_range(-0.12, 0.12))
		var b := model(path, pos, rng.randf_range(-0.2, 0.2), 1.5)
		var s := Vector3(bsz.x, 0, bsz.z)
		var lbl := Label3D.new()
		lbl.text = T.t(labels[k % labels.size()])
		lbl.font = UI.display()
		lbl.font_size = 48
		lbl.pixel_size = 0.0022
		lbl.modulate = Color(0.12, 0.1, 0.1)
		lbl.outline_size = 0
		lbl.position = Vector3(0, bsz.y * 0.5, s.z / 2.0 + 0.01)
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


## Libreros contra la pared con cajas encima (miran hacia el centro del cuarto).
func _shelf(p: Vector3, side: float, rng: RandomNumberGenerator) -> void:
	var rot := side * PI / 2.0  # los muebles de Kenney miran hacia -z
	var wide := "furniture/bookcaseClosedWide.obj"
	var open := "furniture/bookcaseOpen.obj"
	var s := 1.25
	var ws := model_size(wide, s)
	var os := model_size(open, s)
	var x := side * (absf(p.x) + 0.7 - ws.z / 2.0 - 0.08)
	var z0 := p.z - (ws.x + os.x) / 2.0
	shelf_unit(wide, Vector3(x, 0, z0 + ws.x / 2.0), rot, s, rng)
	shelf_unit(open, Vector3(x, 0, z0 + ws.x + os.x / 2.0), rot, s, rng)
	# cajas de cartón y libros arriba
	var zc := z0 + 0.3
	while zc < z0 + ws.x - 0.3:
		var bs := rng.randf_range(0.6, 0.9)
		var path := "furniture/cardboardBoxClosed.obj" if rng.randf() < 0.7 else "furniture/cardboardBoxOpen.obj"
		model(path, Vector3(x, ws.y, zc), rot + rng.randf_range(-0.3, 0.3), bs, false)
		zc += model_size(path, bs).x + 0.05
	model("kaykit/book_set.gltf", Vector3(x, os.y, z0 + ws.x + os.x / 2.0), rot, 1.1, false)


## Pilas de cajas: huacales naranjas de la fábrica y cajas de cartón.
func _crates(p: Vector3, rng: RandomNumberGenerator) -> void:
	var y := 0.0
	var pool := ["factory/box-large.glb", "factory/box-wide.glb", "furniture/cardboardBoxClosed.obj", "factory/box-long.glb"]
	for k in rng.randi_range(1, 3):
		var path: String = pool[rng.randi() % pool.size()]
		var s := rng.randf_range(0.9, 1.25) * (2.4 if path.begins_with("furniture") else 1.0)
		model(path, p + Vector3(rng.randf_range(-0.15, 0.15), y, rng.randf_range(-0.15, 0.15)), rng.randf_range(-0.4, 0.4), s)
		y += model_size(path, s).y
	if rng.randf() < 0.5:
		model("furniture/cardboardBoxOpen.obj", p + Vector3(0.9, 0, 0.6), rng.randf_range(0, TAU), 2.0)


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
	# Pared con un hueco para la puerta (2.4 x 3.6)
	var wm := mat(Color(0.4, 0.28, 0.2))
	var dw := 2.4
	var dh := 3.6
	var side_w := (w + 0.6 - dw) / 2.0
	for sx: float in [-1.0, 1.0]:
		box(Vector3(side_w, h + 0.4, 0.3), Vector3(sx * (dw / 2.0 + side_w / 2.0), h / 2.0, z - 0.15), wm)
	box(Vector3(dw, h + 0.4 - dh, 0.3), Vector3(0, dh + (h + 0.4 - dh) / 2.0, z - 0.15), wm)
	# La puerta, con bisagra a la izquierda (se abre hacia adentro del cuartito)
	final_door = Node3D.new()
	final_door.position = Vector3(-dw / 2.0, 0, z - 0.05)
	_target.add_child(final_door)
	var door := box(Vector3(dw, dh, 0.2), Vector3(dw / 2.0, dh / 2.0, 0), mat(Color(0.16, 0.1, 0.12)), Vector3.ZERO, final_door)
	door.set_meta("kind", "final")
	var brass := mat(Color(0.9, 0.7, 0.3), 0.3, 0.85)
	deco(Vector3(0.1, 0.1, 0.1), Vector3(dw / 2.0 - 0.95, -0.1, 0.13), brass, Vector3.ZERO, door)
	deco(Vector3(0.22, 0.32, 0.04), Vector3(dw / 2.0 - 0.95, -0.05, 0.11), brass, Vector3.ZERO, door)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(1.0, 0.8, 0.4)
	gm.emission_enabled = true
	gm.emission = Color(1.0, 0.75, 0.35)
	gm.emission_energy_multiplier = 1.6
	# marco que brilla (la luz se cuela por las rendijas)
	for sx: float in [-1.0, 1.0]:
		deco(Vector3(0.14, dh + 0.2, 0.12), Vector3(sx * (dw / 2.0 + 0.07), (dh + 0.2) / 2.0, z + 0.02), gm)
	deco(Vector3(dw + 0.28, 0.14, 0.12), Vector3(0, dh + 0.07, z + 0.02), gm)
	sign_label("LA PUERTA DEL FONDO", Vector3(0, 4.7, z + 0.3), 90)
	_build_final_room(z)


var final_door: Node3D
var final_light: OmniLight3D
var final_focus := Vector3.ZERO


## El cuartito detrás de la Puerta del Fondo: el banco de 1961, el delantal y la llave de la tienda.
func _build_final_room(z: float) -> void:
	var rw := 6.0
	var rd := 6.0
	var rh := 3.4
	var cz := z - 0.3 - rd / 2.0
	var wall := mat(Color(0.55, 0.42, 0.3))
	box(Vector3(rw, 0.2, rd), Vector3(0, -0.1, cz), mat(Color(0.42, 0.28, 0.17), 0.7))
	box(Vector3(rw, 0.2, rd), Vector3(0, rh + 0.1, cz), mat(Color(0.3, 0.22, 0.16)))
	box(Vector3(0.2, rh, rd), Vector3(-rw / 2.0, rh / 2.0, cz), wall)
	box(Vector3(0.2, rh, rd), Vector3(rw / 2.0, rh / 2.0, cz), wall)
	box(Vector3(rw, rh, 0.2), Vector3(0, rh / 2.0, z - 0.3 - rd), wall)
	# tablas del piso
	var planks := []
	var x := -rw / 2.0 + 0.15
	while x < rw / 2.0:
		planks.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.003, cz)))
		x += 0.3
	mm_boxes(Vector3(0.02, 0.006, rd), planks, [Color(0.3, 0.19, 0.11)])
	# El banco de trabajo de 1961
	var bz := z - 0.3 - rd + 0.7
	var wood := mat(Color(0.5, 0.32, 0.18), 0.6)
	box(Vector3(3.0, 0.12, 0.9), Vector3(0, 0.95, bz), wood)
	for lx: float in [-1.35, 1.35]:
		for lz: float in [-0.35, 0.35]:
			deco(Vector3(0.1, 0.9, 0.1), Vector3(lx, 0.45, bz + lz), mat(Color(0.32, 0.2, 0.11)))
	deco(Vector3(2.9, 0.06, 0.8), Vector3(0, 0.25, bz), wood)
	# herramientas viejas en la pared, sobre el banco
	var tb := deco(Vector3(2.6, 1.2, 0.05), Vector3(0, 1.9, z - 0.3 - rd + 0.13), mat(Color(0.62, 0.48, 0.32)))
	var steel := mat(Color(0.45, 0.45, 0.48), 0.4, 0.7)
	for k in 9:
		deco(Vector3(0.05, 0.35 + (k % 3) * 0.12, 0.04), Vector3(-1.1 + k * 0.27, 0.0, 0.05), steel, Vector3(0, 0, (k % 2) * 0.2 - 0.1), tb)
	# el delantal colgado de un clavo
	var denim := mat(Color(0.12, 0.26, 0.58), 0.95)
	# peto
	var apron := deco(Vector3(0.38, 0.36, 0.03), Vector3(rw / 2.0 - 0.13, 1.75, bz + 1.4), denim, Vector3(0, -PI / 2.0, 0))
	# falda más ancha, un poco inclinada como si colgara
	deco(Vector3(0.62, 0.62, 0.03), Vector3(0, -0.48, 0.0), denim, Vector3(0.04, 0, 0), apron)
	# bolsillo y costuras
	deco(Vector3(0.34, 0.18, 0.012), Vector3(0, -0.5, 0.025), mat(Color(0.09, 0.2, 0.46), 0.95), Vector3.ZERO, apron)
	for sx in [-1.0, 1.0]:
		# tirantes al clavo y cintas de la cintura
		deco(Vector3(0.025, 0.32, 0.015), Vector3(sx * 0.12, 0.3, 0.0), denim, Vector3(0, 0, sx * 0.55), apron)
		deco(Vector3(0.22, 0.03, 0.015), Vector3(sx * 0.38, -0.2, 0.0), denim, Vector3(0, 0, sx * -0.9), apron)
	deco(Vector3(0.05, 0.05, 0.08), Vector3(0, 0.44, -0.03), mat(Color(0.35, 0.33, 0.3), 0.4, 0.8), Vector3.ZERO, apron)
	var lbl := Label3D.new()
	lbl.text = "M."
	lbl.font = UI.display()
	lbl.font_size = 64
	lbl.pixel_size = 0.0035
	lbl.modulate = Color(0.97, 0.92, 0.78)
	lbl.position = Vector3(0, 0.0, 0.02)
	apron.add_child(lbl)
	# cojín de terciopelo con LA llave de la tienda
	final_focus = Vector3(0, 1.08, bz)
	deco(Vector3(0.7, 0.08, 0.45), Vector3(0, 1.05, bz), mat(Color(0.5, 0.06, 0.1), 0.95))
	var key := MeshInstance3D.new()
	key.mesh = KF.key_mesh()
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.78, 0.3)
	gold.metallic = 0.4
	gold.roughness = 0.25
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.7, 0.25)
	gold.emission_energy_multiplier = 0.6
	gold.rim_enabled = true
	key.material_override = gold
	key.position = Vector3(-0.3, 1.11, bz)
	key.scale = Vector3.ONE * 2.2
	key.rotation.y = 0.15
	_target.add_child(key)
	# la última nota
	var note := deco(Vector3(0.3, 0.005, 0.38), Vector3(0.75, 1.015, bz + 0.1), mat(Color(0.97, 0.93, 0.8)), Vector3(0, 0.2, 0))
	note.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# foto vieja de la tienda en 1961
	var ph := deco(Vector3(0.7, 0.5, 0.04), Vector3(-1.9, 1.8, z - 0.3 - rd + 0.13), mat(Color(0.32, 0.2, 0.1), 0.6))
	deco(Vector3(0.6, 0.4, 0.01), Vector3(0, 0, 0.025), mat(Color(0.82, 0.74, 0.58)), Vector3.ZERO, ph)
	# una sola lámpara, apagada hasta el final (la luz no traspasa paredes en este renderer)
	final_light = OmniLight3D.new()
	final_light.position = Vector3(0, 2.6, bz + 0.6)
	final_light.light_color = Color(1.0, 0.78, 0.5)
	final_light.light_energy = 2.4
	final_light.omni_range = 7.0
	final_light.visible = false
	_target.add_child(final_light)
	var bulb := MeshInstance3D.new()
	bulb.mesh = _sphere_mesh(0.1, 0.2)
	bulb.material_override = _glow_mat(Color(1.0, 0.85, 0.55), 3.0)
	bulb.position = final_light.position + Vector3(0, 0.2, 0)
	_target.add_child(bulb)
	deco(Vector3(0.02, rh - final_light.position.y - 0.25, 0.02), Vector3(0, (rh + final_light.position.y + 0.3) / 2.0, bz + 0.6), mat(Color(0.1, 0.1, 0.1)))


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
	mm_boxes(Vector3(0.3, pk, 0.05), planks, _wood_tones(rng, 9, Color(0.47, 0.36, 0.27)))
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
	priv.text = T.t("PRIVADO")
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
	deco(Vector3(0.012, 1.25, 0.012), Vector3(switch_pos.x, switch_pos.y + 0.7, zf - 0.05), mat(Color(0.1, 0.1, 0.1)))
	# Campanita de resorte arriba de la puerta: avisa los pedidos del mostrador
	var bell_brass := mat(Color(0.95, 0.72, 0.3), 0.35, 0.8)
	var bpos := Vector3(dw / 2.0 + 0.4, dh + 0.05, zf - 0.2)
	deco(Vector3(0.05, 0.05, 0.12), bpos + Vector3(0, 0, 0.03), mat(Color(0.2, 0.15, 0.12)))
	shop_bell = Node3D.new()
	shop_bell.position = bpos + Vector3(0, -0.03, -0.06)
	shop_bell.scale = Vector3.ONE * 1.6
	_target.add_child(shop_bell)
	deco(Vector3(0.012, 0.16, 0.012), Vector3(0, -0.08, 0), bell_brass, Vector3.ZERO, shop_bell)
	var bm := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.025
	cyl.bottom_radius = 0.075
	cyl.height = 0.1
	bm.mesh = cyl
	bm.material_override = bell_brass
	bm.position = Vector3(0, -0.2, 0)
	shop_bell.add_child(bm)
	var clap := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.018
	sph.height = 0.036
	clap.mesh = sph
	clap.material_override = bell_brass
	clap.position = Vector3(0, -0.26, 0)
	shop_bell.add_child(clap)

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
	if lp["mat"] == null:
		return
	(lp["mat"] as StandardMaterial3D).emission_energy_multiplier = float(lp["emission"]) * on
	(lp["mat"] as StandardMaterial3D).albedo_color = Color(0.25, 0.23, 0.2).lerp(Color(1, 0.92, 0.7), on)


## La campanita se sacude (pedido nuevo).
func ring_bell(host: Node) -> void:
	if shop_bell == null:
		return
	var tw := host.create_tween()
	var amp := 0.55
	for i in 7:
		tw.tween_property(shop_bell, "rotation:x", amp, 0.07).set_trans(Tween.TRANS_SINE)
		tw.tween_property(shop_bell, "rotation:x", -amp, 0.07).set_trans(Tween.TRANS_SINE)
		amp *= 0.72
	tw.tween_property(shop_bell, "rotation:x", 0.0, 0.08)
