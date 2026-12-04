extends Node3D
## Máquinas visibles: lo que compras en las ramas automáticas aparece en el cobertizo.
##
## - Instalaciones fijas en cada zona abierta: tubos de vidrio, cinta transportadora,
##   clasificadora, imanes de pared/techo y la grúa con electroimán.
## - "Agentes" que caminan solo en la zona donde estás: llaves con patitas (y gorrito
##   si compraste el desfile), ratones que cargan llaves y carritos / montacargas.
##
## Todo es decoración: el conteo real lo hace main.gd (_tick_auto). Para ser honestos,
## las máquinas solo se mueven en la zona en la que las máquinas están trabajando de verdad
## (las zonas viejas primero); en las demás se quedan quietas esperando.

const KF = preload("res://scripts/key_factory.gd")
const World = preload("res://scripts/world.gd")
const Zones = preload("res://scripts/zones.gd")

## Familias de mejoras → nombre de la máquina. Se cuentan por el comienzo del nombre.
const FAMILIES = {
	"patitas": ["Llaves inquietas", "Llaves despiertas", "Llaves andantes"],
	"desfile": ["Banda del desfile", "El desfile"],
	"ratones": ["Ratones aprendices", "Ratón capataz"],
	"tubos": ["Tubo extra", "Tubos clasificadores"],
	"cinta": ["Cinta rápida", "Cinta transportadora"],
	"clasificadora": ["Engranaje de la clasificadora", "Clasificadora de Mateo"],
	"imanes": ["Imán de pared", "Imán de techo", "Imán maestro"],
	"grua": ["Electroimán de grúa"],
	"carrito": ["Rutas del carrito"],
	"montacargas": ["Montacargas"],
}

const MAX_AGENTS := 34

var piles: Array = []
var boards: Array = []
var world: World
var levels: Dictionary = {}
var unlocked := 1
## Zona donde las máquinas trabajan ahora (-1 = no hay máquinas o no queda nada).
var working_zone := -1
var focus_zone := -1

var _statics: Array[Node3D] = []      # una raíz por zona
var _agents_root: Node3D
var _agents: Array = []               # diccionarios, ver _new_agent
var _streams: Array = []              # llaves que viajan por tubos / cinta
var _belts: Array = []                # {mat, zone}
var _gears: Array = []                # {node, speed, zone}
var _cranes: Array = []               # {zone, bridge, trolley, cable, magnet, load, ...}
var _magnets: Dictionary = {}         # zona -> Array[Vector3] (puntos de atracción)
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _mats: Dictionary = {}


var stage := 0


## Se puede volver a llamar cuando el cuarto se rearma (nueva entrega).
func setup(p_piles: Array, p_boards: Array, p_world: World, p_stage := 0) -> void:
	piles = p_piles
	boards = p_boards
	world = p_world
	stage = p_stage
	focus_zone = -1
	if _agents_root == null:
		_agents_root = Node3D.new()
		add_child(_agents_root)
		_rng.seed = 1961


static func count_levels(up) -> Dictionary:
	var out := {}
	for fam in FAMILIES:
		out[fam] = 0
	for id in up.owned:
		var name: String = up.get_node_data(id)["nombre"]
		for fam in FAMILIES:
			for prefix in FAMILIES[fam]:
				if name.begins_with(prefix):
					out[fam] += 1
	return out


func total_level() -> int:
	var s := 0
	for k in levels:
		s += int(levels[k])
	return s


## Familias que se dibujan como instalaciones fijas y familias que son "agentes" que caminan.
const STATIC_FAMS := ["tubos", "cinta", "clasificadora", "imanes", "grua"]
const AGENT_FAMS := ["patitas", "desfile", "ratones", "carrito", "montacargas"]


## Se llama en cada compra. Solo rearma lo que cambió:
## - si subió una familia de instalaciones (tubos, cinta…), se rehacen las instalaciones;
## - si subió una familia de agentes, se agregan o quitan los que faltan o sobran,
##   sin mover a los que ya estaban trabajando;
## - cualquier otra mejora (guantes, tarifas…) no toca nada.
func refresh(p_levels: Dictionary, p_unlocked: int) -> void:
	var old := levels
	levels = p_levels
	var first := _statics.is_empty() or p_unlocked != unlocked
	unlocked = p_unlocked
	if first or _fams_changed(old, STATIC_FAMS):
		_rebuild_statics()
	if first or _fams_changed(old, AGENT_FAMS):
		_sync_agents()


func _fams_changed(old: Dictionary, fams: Array) -> bool:
	for f in fams:
		if int(old.get(f, 0)) != int(levels.get(f, 0)):
			return true
	return false


func _rebuild_statics() -> void:
	for s in _statics:
		s.queue_free()
	_statics.clear()
	_streams.clear()
	_belts.clear()
	_gears.clear()
	_cranes.clear()
	_magnets.clear()
	for z in unlocked:
		var root := Node3D.new()
		root.name = "Maquinas%d" % z
		add_child(root)
		_statics.append(root)
		_build_statics(z, root)
	_cull_statics()


## Cuál montaña tiene más cerca el jugador.
func set_focus(player_pos: Vector3) -> void:
	var best := -1
	var bd := INF
	for z in unlocked:
		var d := absf(player_pos.z - (piles[z] as Node3D).global_position.z)
		if d < bd:
			bd = d
			best = z
	if best != focus_zone:
		focus_zone = best
		_rebuild_agents()
		_cull_statics()


## Solo se dibujan las instalaciones de tu zona y las de al lado.
func _cull_statics() -> void:
	for z in _statics.size():
		_statics[z].visible = absi(z - focus_zone) <= 1


func _working(z: int) -> bool:
	return z == working_zone


# ================================================================ mallas

func _mat(key: String, c: Color, rough := 0.7, metal := 0.0, extra := {}) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic = metal
		for k in extra:
			m.set(k, extra[k])
		_mats[key] = m
	return _mats[key]


func _vc_mat() -> StandardMaterial3D:
	return _mat("vc", Color.WHITE, 0.6, 0.1, {"vertex_color_use_as_albedo": true})


## Junta varias piezas (malla, transformación, color) en una sola malla con color por vértice:
## un personaje entero se dibuja en una sola llamada.
static func merge(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in parts:
		var m: Mesh = p[0]
		var xf: Transform3D = p[1]
		var c: Color = p[2]
		var a := m.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var idx = a[Mesh.ARRAY_INDEX]
		var nb := xf.basis.inverse().transposed()
		if idx != null and (idx as PackedInt32Array).size() > 0:
			for i in (idx as PackedInt32Array):
				st.set_color(c)
				st.set_normal((nb * nrm[i]).normalized())
				st.add_vertex(xf * v[i])
		else:
			for i in v.size():
				st.set_color(c)
				st.set_normal((nb * nrm[i]).normalized())
				st.add_vertex(xf * v[i])
	return st.commit()


static func _sphere(r: float, seg := 10) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = maxi(4, seg / 2)
	return s


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func _cyl(r_top: float, r_bot: float, h: float, seg := 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


static func _xf(pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> Transform3D:
	return Transform3D(Basis.from_euler(rot).scaled(scl), pos)


static var _walker_mesh := {}
static var _leg_mesh: ArrayMesh
static var _mouse_mesh: ArrayMesh
static var _cart_mesh: ArrayMesh
static var _cart_load: ArrayMesh
static var _fork_mesh: ArrayMesh
static var _magnet_mesh := {}


## Llave parada con ojitos: el ojo de la llave es la cabeza, la caña el cuerpo.
static func walker_mesh(type_idx: int, hat: bool) -> ArrayMesh:
	var key := "%d_%s" % [type_idx, hat]
	if _walker_mesh.has(key):
		return _walker_mesh[key]
	var c := KF.type_color(type_idx)
	var stand := Basis(Vector3.UP, PI / 2.0) * Basis(Vector3.BACK, -PI / 2.0)
	var s := 2.4
	var parts := [[KF.key_mesh(), Transform3D(stand.scaled(Vector3(s, s, s)), Vector3(0, 0.98, 0)), c]]
	# ojos (miran hacia -Z, que es "adelante")
	for sx: float in [-1.0, 1.0]:
		parts.append([_sphere(0.055, 8), _xf(Vector3(0.07 * sx, 1.0, -0.07)), Color(0.98, 0.97, 0.94)])
		parts.append([_sphere(0.027, 6), _xf(Vector3(0.075 * sx, 1.0, -0.115)), Color(0.05, 0.04, 0.05)])
	# zapatos
	for sx: float in [-1.0, 1.0]:
		parts.append([_box(Vector3(0.09, 0.05, 0.14)), _xf(Vector3(0.06 * sx, 0.025, -0.03)), Color(0.15, 0.09, 0.07)])
	if hat:
		parts.append([_cyl(0.11, 0.12, 0.16, 10), _xf(Vector3(0, 1.28, 0)), Color(0.8, 0.12, 0.12)])
		parts.append([_cyl(0.17, 0.17, 0.02, 12), _xf(Vector3(0, 1.2, 0)), Color(0.15, 0.1, 0.1)])
		parts.append([_sphere(0.035, 6), _xf(Vector3(0, 1.39, 0)), Color(1.0, 0.85, 0.3)])
	_walker_mesh[key] = merge(parts)
	return _walker_mesh[key]


static func leg_mesh() -> ArrayMesh:
	if _leg_mesh == null:
		_leg_mesh = merge([[_box(Vector3(0.028, 0.2, 0.028)), _xf(Vector3(0, -0.1, 0)), Color(0.12, 0.08, 0.07)]])
	return _leg_mesh


## Ratón gris de cerrajería.
static func mouse_mesh() -> ArrayMesh:
	if _mouse_mesh == null:
		var g := Color(0.55, 0.53, 0.55)
		var pink := Color(0.95, 0.62, 0.66)
		var parts := [
			[_sphere(0.16, 12), _xf(Vector3(0, 0.15, 0.02), Vector3.ZERO, Vector3(1.0, 0.85, 1.45)), g],
			[_sphere(0.1, 10), _xf(Vector3(0, 0.2, -0.24), Vector3.ZERO, Vector3(1.0, 0.9, 1.2)), g],
			[_sphere(0.022, 6), _xf(Vector3(0, 0.19, -0.36)), pink],
			[_cyl(0.012, 0.022, 0.5, 6), _xf(Vector3(0, 0.12, 0.42), Vector3(-1.2, 0, 0)), pink],
		]
		for sx: float in [-1.0, 1.0]:
			parts.append([_sphere(0.065, 8), _xf(Vector3(0.08 * sx, 0.31, -0.2), Vector3.ZERO, Vector3(1.0, 1.0, 0.35)), g])
			parts.append([_sphere(0.045, 8), _xf(Vector3(0.08 * sx, 0.31, -0.215), Vector3.ZERO, Vector3(1.0, 1.0, 0.3)), pink])
			parts.append([_sphere(0.02, 6), _xf(Vector3(0.045 * sx, 0.24, -0.31)), Color(0.03, 0.03, 0.04)])
			for fz in [-0.12, 0.14]:
				parts.append([_sphere(0.035, 6), _xf(Vector3(0.1 * sx, 0.03, fz), Vector3.ZERO, Vector3(1, 0.6, 1.4)), pink])
		_mouse_mesh = merge(parts)
	return _mouse_mesh


## Carretilla de madera con dos ruedas.
static func cart_mesh() -> ArrayMesh:
	if _cart_mesh == null:
		var wood := Color(0.55, 0.33, 0.17)
		var dark := Color(0.18, 0.12, 0.1)
		var metal := Color(0.45, 0.47, 0.5)
		var parts := [
			[_box(Vector3(0.9, 0.06, 1.2)), _xf(Vector3(0, 0.42, 0)), wood],
			[_box(Vector3(0.9, 0.36, 0.06)), _xf(Vector3(0, 0.6, -0.6)), wood],
			[_box(Vector3(0.9, 0.36, 0.06)), _xf(Vector3(0, 0.6, 0.6)), wood],
			[_box(Vector3(0.06, 0.36, 1.2)), _xf(Vector3(-0.45, 0.6, 0)), wood],
			[_box(Vector3(0.06, 0.36, 1.2)), _xf(Vector3(0.45, 0.6, 0)), wood],
			[_box(Vector3(0.05, 0.05, 0.9)), _xf(Vector3(-0.32, 0.75, 0.95)), metal],
			[_box(Vector3(0.05, 0.05, 0.9)), _xf(Vector3(0.32, 0.75, 0.95)), metal],
			[_box(Vector3(0.7, 0.05, 0.05)), _xf(Vector3(0, 0.75, 1.4)), dark],
		]
		for sx: float in [-1.0, 1.0]:
			parts.append([_cyl(0.22, 0.22, 0.08, 14), _xf(Vector3(0.52 * sx, 0.22, -0.25), Vector3(0, 0, PI / 2.0)), dark])
			parts.append([_cyl(0.07, 0.07, 0.1, 8), _xf(Vector3(0.52 * sx, 0.22, -0.25), Vector3(0, 0, PI / 2.0)), metal])
			parts.append([_box(Vector3(0.05, 0.4, 0.05)), _xf(Vector3(0.38 * sx, 0.2, 0.45)), dark])
		_cart_mesh = merge(parts)
	return _cart_mesh


## Montoncito de llaves dentro de la carretilla.
static func cart_load() -> ArrayMesh:
	if _cart_load == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var parts := [[_box(Vector3(0.82, 0.3, 1.12)), _xf(Vector3(0, 0.6, 0)), Color(0.3, 0.22, 0.12)],
			[_sphere(0.5, 10), _xf(Vector3(0, 0.74, 0), Vector3.ZERO, Vector3(0.8, 0.3, 1.08)), Color(0.55, 0.42, 0.2)]]
		for i in 40:
			var u := rng.randf_range(-1.0, 1.0)
			var v := rng.randf_range(-1.0, 1.0)
			var h := maxf(0.0, 1.0 - (u * u + v * v)) * 0.15
			var t := rng.randi() % KF.TYPES.size()
			parts.append([KF.key_mesh(), _xf(Vector3(u * 0.3, 0.78 + h, v * 0.45),
				Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))),
				KF.type_color(t)])
		_cart_load = merge(parts)
	return _cart_load


## Montacargas amarillo con una caja de llaves en las horquillas.
static func forklift_mesh() -> ArrayMesh:
	if _fork_mesh == null:
		var yel := Color(0.98, 0.72, 0.1)
		var dark := Color(0.13, 0.11, 0.1)
		var metal := Color(0.5, 0.52, 0.55)
		var parts := [
			[_box(Vector3(1.2, 0.7, 1.7)), _xf(Vector3(0, 0.65, 0.25)), yel],
			[_box(Vector3(1.1, 0.5, 0.5)), _xf(Vector3(0, 0.55, 1.0)), Color(0.3, 0.3, 0.32)],
			[_box(Vector3(0.9, 0.08, 0.9)), _xf(Vector3(0, 2.0, 0.35)), yel],
			[_box(Vector3(0.6, 0.5, 0.1)), _xf(Vector3(0, 1.25, 0.55)), Color(0.2, 0.15, 0.12)],
		]
		for sx: float in [-1.0, 1.0]:
			parts.append([_box(Vector3(0.07, 1.0, 0.07)), _xf(Vector3(0.42 * sx, 1.5, -0.05)), dark])
			parts.append([_box(Vector3(0.07, 1.0, 0.07)), _xf(Vector3(0.42 * sx, 1.5, 0.75)), dark])
			parts.append([_box(Vector3(0.1, 2.3, 0.1)), _xf(Vector3(0.35 * sx, 1.15, -0.62)), dark])
			parts.append([_box(Vector3(0.12, 0.05, 0.9)), _xf(Vector3(0.25 * sx, 0.12, -1.1)), metal])
			for wz in [-0.25, 0.75]:
				parts.append([_cyl(0.28, 0.28, 0.22, 14), _xf(Vector3(0.62 * sx, 0.28, wz), Vector3(0, 0, PI / 2.0)), dark])
		# caja de llaves sobre las horquillas
		parts.append([_box(Vector3(0.95, 0.55, 0.85)), _xf(Vector3(0, 0.45, -1.15)), Color(0.62, 0.42, 0.22)])
		parts.append([_box(Vector3(0.85, 0.08, 0.75)), _xf(Vector3(0, 0.74, -1.15)), Color(0.85, 0.68, 0.3)])
		_fork_mesh = merge(parts)
	return _fork_mesh


## Imán de herradura rojo con puntas plateadas. Las puntas miran hacia -Y.
static func magnet_mesh(big: bool) -> ArrayMesh:
	if _magnet_mesh.has(big):
		return _magnet_mesh[big]
	var red := Color(0.86, 0.12, 0.12) if not big else Color(0.98, 0.74, 0.18)
	var silver := Color(0.85, 0.87, 0.9)
	var r := 0.55
	var th := 0.26
	var parts := []
	# arco de arriba (medio círculo hecho de cajitas)
	var n := 9
	for i in n + 1:
		var a := PI * i / n
		var p := Vector3(cos(a) * r, sin(a) * r, 0)
		parts.append([_box(Vector3(th, 0.22, th)), Transform3D(Basis(Vector3.BACK, a), p), red])
	for sx: float in [-1.0, 1.0]:
		parts.append([_box(Vector3(th, 0.55, th)), _xf(Vector3(r * sx, -0.27, 0)), red])
		parts.append([_box(Vector3(th + 0.02, 0.24, th + 0.02)), _xf(Vector3(r * sx, -0.66, 0)), silver])
	var m := merge(parts)
	_magnet_mesh[big] = m
	return m


# ================================================================ instalaciones fijas

func _add(parent: Node3D, mesh: Mesh, xf: Transform3D, m: Material = null, shadow := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m if m != null else _vc_mat()
	mi.transform = xf
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Cilindro de a hasta b.
func _rod(parent: Node3D, a: Vector3, b: Vector3, r: float, m: Material, seg := 10) -> MeshInstance3D:
	var d := b - a
	var len := d.length()
	if len < 0.001:
		return null
	var up := d / len
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var fwd := side.cross(up)
	var basis := Basis(side, up, fwd)
	return _add(parent, _cyl(r, r, len, seg), Transform3D(basis, (a + b) / 2.0), m)


func _board_hook(b: Node3D, x: float, y: float) -> Vector3:
	return b.global_transform * Vector3(x, y, 0.15)


func _board_front(b: Node3D, x := 0.0, dist := 1.1) -> Vector3:
	var p: Vector3 = b.global_transform * Vector3(x, 0, dist)
	p.y = 0.0
	return p


func _side_boards(z: int, side: float) -> Array:
	var out := []
	for b in boards[z]:
		if signf((b as Node3D).global_position.x) == side:
			out.append(b)
	return out


func _build_statics(z: int, root: Node3D) -> void:
	var p: Node3D = piles[z]
	var R: float = p.radius
	var pz := p.global_position.z
	var w := Zones.width(stage)
	var wall_h := World.wall_h(w)
	var glass := _mat("glass", Color(0.65, 0.88, 1.0, 0.22), 0.05, 0.0,
		{"transparency": BaseMaterial3D.TRANSPARENCY_ALPHA, "cull_mode": BaseMaterial3D.CULL_DISABLED})
	var brass := _mat("brass", Color(0.85, 0.62, 0.25), 0.35, 0.7)
	var steel := _mat("steel", Color(0.42, 0.44, 0.48), 0.45, 0.6)
	var dark := _mat("darkmetal", Color(0.16, 0.15, 0.16), 0.6, 0.3)
	var yel := _mat("yellow", Color(0.98, 0.72, 0.1), 0.55, 0.1)

	# ---------------------------------------------------- tubos neumáticos de vidrio
	if int(levels.get("tubos", 0)) > 0:
		for side: float in [-1.0, 1.0]:
			var sb := _side_boards(z, side)
			if sb.is_empty():
				continue
			var hop := Vector3(side * (R * 0.55 + 1.2), 0, pz + R * 0.78)
			# tolva al pie de la montaña (modelo de Kenney Factory Kit)
			world.model("factory/hopper-high-round.glb", hop, 0.0, 1.0, true, root)
			var hop_h := world.model_size("factory/hopper-high-round.glb").y
			var top := wall_h - 1.0
			var x_line := side * (R + 4.5)
			var zs: Array[float] = []
			for b in sb:
				zs.append((b as Node3D).global_position.z)
			var z_far: float = zs.min()

			var pts: Array[Vector3] = [
				hop + Vector3(0, hop_h, 0),
				Vector3(hop.x, top, hop.z),
				Vector3(x_line, top, hop.z),
				Vector3(x_line, top, z_far),
			]
			for i in pts.size() - 1:
				_rod(root, pts[i], pts[i + 1], 0.22, glass, 12)
			for q in pts.slice(1):
				_add(root, _sphere(0.27, 10), Transform3D(Basis.IDENTITY, q), brass)
			# bajadas a cada tablero
			var drops: Array = []
			for b in sb:
				var bz: float = (b as Node3D).global_position.z
				var a := Vector3(x_line, top, bz)
				var d := Vector3(x_line, 3.55, bz)
				_rod(root, a, d, 0.15, glass, 10)
				_add(root, _cyl(0.24, 0.24, 0.12, 10), Transform3D(Basis.IDENTITY, d), brass)
				drops.append([a, d])
			# soportes al techo
			for q in [Vector3(x_line, top, hop.z), Vector3(x_line, top, z_far)]:
				_rod(root, q, q + Vector3(0, wall_h + 3.0 - top, 0), 0.03, dark, 6)
			var lvl := int(levels["tubos"])
			for b_i in drops.size():
				var path: Array[Vector3] = [pts[0], pts[1], pts[2]]
				var a: Vector3 = drops[b_i][0]
				path.append(a)
				path.append(drops[b_i][1])
				var n := mini(3 + lvl, 9)
				for k in n:
					_stream(root, z, path, 5.5, float(k) / n, 1.2)

	# ---------------------------------------------------- cinta transportadora + clasificadora
	var cint := int(levels.get("cinta", 0))
	var clas := int(levels.get("clasificadora", 0))
	if cint > 0 or clas > 0:
		for side: float in [-1.0, 1.0]:
			var x0 := side * (R * 0.5)
			var x1 := side * (R + 2.2)
			var cz := pz + R * 0.95
			var len := absf(x1 - x0)
			var cx := (x0 + x1) / 2.0
			var belt := StandardMaterial3D.new()
			belt.albedo_texture = _belt_texture()
			belt.uv1_scale = Vector3(len / 0.5, 1, 1)
			belt.roughness = 0.9
			var top_y := 0.75
			_add(root, _box(Vector3(len, 0.06, 0.8)), Transform3D(Basis.IDENTITY, Vector3(cx, top_y, cz)), belt)
			_belts.append({"mat": belt, "zone": z, "dir": side})
			for rz in [-0.45, 0.45]:
				_add(root, _box(Vector3(len, 0.16, 0.06)), Transform3D(Basis.IDENTITY, Vector3(cx, top_y + 0.06, cz + rz)), yel)
			var legs := int(len / 1.6) + 1
			for i in legs + 1:
				var lx := lerpf(x0, x1, float(i) / legs)
				for rz in [-0.38, 0.38]:
					_add(root, _box(Vector3(0.07, top_y, 0.07)), Transform3D(Basis.IDENTITY, Vector3(lx, top_y / 2.0, cz + rz)), dark)
			for i in int(len / 0.9) + 1:
				var lx := lerpf(x0, x1, float(i) / int(len / 0.9))
				_add(root, _cyl(0.09, 0.09, 0.82, 8), Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(lx, top_y - 0.08, cz)), steel)
			var path: Array[Vector3] = [Vector3(x0, top_y + 0.05, cz), Vector3(x1, top_y + 0.05, cz)]
			var n := mini(6 + cint * 2, 18)
			for k in n:
				_stream(root, z, path, 1.4 + 0.12 * cint, float(k) / n, 1.6, true)
			# clasificadora al final de la cinta
			if clas > 0:
				var mp := Vector3(x1 + side * 0.9, 0, cz)
				var mpath := "factory/machine-window.glb"
				world.model(mpath, mp, -side * PI / 2.0, 1.35, true, root)
				var mh := world.model_size(mpath, 1.35).y
				world.model("factory/hopper-round.glb", mp + Vector3(0, mh, 0), 0.0, 0.8, false, root)
				var bulb := _mat("bulb", Color(1.0, 0.3, 0.2), 0.3, 0.0,
					{"emission_enabled": true, "emission": Color(1.0, 0.25, 0.15), "emission_energy_multiplier": 2.5})
				var lamp := _add(root, _sphere(0.11, 8), Transform3D(Basis.IDENTITY, mp + Vector3(0.55, mh + 0.1, 0.55)), bulb)
				_gears.append({"node": lamp, "speed": 0.0, "zone": z, "blink": true})
				for gz in [-0.45, 0.4]:
					var g := _gear(root, mp + Vector3(0, 1.25 + gz * 0.6, 0.83 * signf(gz)), 0.42 if gz < 0 else 0.32, brass)
					_gears.append({"node": g, "speed": (1.2 + 0.25 * clas) * (1 if gz > 0 else -1.3), "zone": z})

	# ---------------------------------------------------- imanes de pared / techo
	var imn := int(levels.get("imanes", 0))
	if imn > 0:
		var pts: Array[Vector3] = []
		var half := w / 2.0
		var per_side := mini((imn + 1) / 2, 3)
		for side: float in [-1.0, 1.0]:
			for i in per_side:
				var mz := pz + (i - (per_side - 1) / 2.0) * 5.0 - 2.0
				var mp := Vector3(side * (half - 0.9), wall_h - 1.4, mz)
				# las puntas miran hacia la montaña
				var basis := Basis(Vector3.BACK, -side * PI / 2.0)
				_add(root, magnet_mesh(false), Transform3D(basis.scaled(Vector3(1.3, 1.3, 1.3)), mp), null, true)
				_add(root, _box(Vector3(0.12, 1.2, 1.2)), Transform3D(Basis.IDENTITY, Vector3(side * (half - 0.08), wall_h - 1.4, mz)), dark)
				_rod(root, mp + Vector3(side * 0.6, 0, 0), Vector3(side * (half - 0.1), wall_h - 1.4, mz), 0.06, steel, 6)
				pts.append(mp + Vector3(-side * 0.95, 0, 0))
		if _has_upgrade_named("Imán de techo") or _has_upgrade_named("Imán maestro"):
			var big := _has_upgrade_named("Imán maestro")
			var hp := Vector3(R * 0.45, World.wall_h(w) + 1.2, pz - R * 0.3)
			_add(root, magnet_mesh(big), Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (2.2 if big else 1.6)), hp), null, true)
			_rod(root, hp + Vector3(0, 1.0, 0), hp + Vector3(0, 6.0, 0), 0.05, dark, 6)
			pts.append(hp + Vector3(0, -1.6, 0))
		_magnets[z] = pts

	# ---------------------------------------------------- grúa con electroimán
	if int(levels.get("grua", 0)) > 0:
		_build_crane(z, root, R, pz, wall_h, steel, dark, yel)


var _upgrade_names: Dictionary = {}


func set_owned_names(names: Dictionary) -> void:
	_upgrade_names = names


func _has_upgrade_named(n: String) -> bool:
	return _upgrade_names.has(n)


func _gear(root: Node3D, pos: Vector3, r: float, m: Material) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	root.add_child(g)
	var parts := [[_cyl(r, r, 0.08, 16), Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO), Color(0.85, 0.62, 0.25)]]
	var teeth := 10
	for i in teeth:
		var a := TAU * i / teeth
		parts.append([_box(Vector3(0.1, 0.12, 0.08)), Transform3D(Basis(Vector3.BACK, a), Vector3(cos(a + PI / 2.0), sin(a + PI / 2.0), 0) * (r + 0.04)), Color(0.75, 0.55, 0.22)])
	parts.append([_cyl(0.06, 0.06, 0.14, 8), Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO), Color(0.2, 0.2, 0.2)])
	_add(g, merge(parts), Transform3D.IDENTITY)
	return g


static var _belt_tex: ImageTexture


static func _belt_texture() -> ImageTexture:
	if _belt_tex == null:
		var img := Image.create(32, 16, false, Image.FORMAT_RGB8)
		for y in 16:
			for x in 32:
				var v := 0.13 if x < 26 else 0.07
				img.set_pixel(x, y, Color(v, v, v * 1.05))
		img.generate_mipmaps()
		_belt_tex = ImageTexture.create_from_image(img)
	return _belt_tex


## Llaves que recorren un camino una y otra vez (tubos, cinta).
func _stream(root: Node3D, z: int, path: Array[Vector3], speed: float, phase: float, scl: float, flat := false) -> void:
	var lengths: Array[float] = [0.0]
	for i in path.size() - 1:
		lengths.append(lengths[-1] + path[i].distance_to(path[i + 1]))
	var t := _rng.randi() % KF.TYPES.size()
	var mi := _add(root, KF.key_mesh(), Transform3D.IDENTITY, KF.solid_material(t))
	mi.scale = Vector3.ONE * scl
	mi.visible = false
	_streams.append({"node": mi, "zone": z, "path": path, "len": lengths, "total": lengths[-1],
		"speed": speed, "phase": phase, "flat": flat, "spin": _rng.randf_range(2.0, 6.0)})


func _build_crane(z: int, root: Node3D, R: float, pz: float, wall_h: float, steel: Material, dark: Material, yel: Material) -> void:
	var y := wall_h - 0.4
	var rx := R + 3.4
	var z0 := pz - R * 0.6
	var z1 := pz + R * 0.6
	for side: float in [-1.0, 1.0]:
		_add(root, _box(Vector3(0.3, 0.4, z1 - z0 + 2.0)), Transform3D(Basis.IDENTITY, Vector3(side * rx, y, (z0 + z1) / 2.0)), dark, true)
		for zz in [z0 - 1.0, z1 + 1.0]:
			_rod(root, Vector3(side * rx, y, zz), Vector3(side * rx, y + 4.0, zz), 0.05, dark, 6)
	var bridge := Node3D.new()
	bridge.position = Vector3(0, y - 0.35, pz)
	root.add_child(bridge)
	_add(bridge, _box(Vector3(rx * 2.0 + 0.4, 0.45, 0.5)), Transform3D.IDENTITY, yel, true)
	for sx: float in [-1.0, 1.0]:
		_add(bridge, _box(Vector3(0.5, 0.35, 0.8)), Transform3D(Basis.IDENTITY, Vector3(sx * rx, 0.3, 0)), dark)
	var trolley := Node3D.new()
	trolley.position = Vector3(0, -0.35, 0)
	bridge.add_child(trolley)
	_add(trolley, _box(Vector3(0.8, 0.35, 0.8)), Transform3D.IDENTITY, dark, true)
	var cable := _add(trolley, _cyl(0.025, 0.025, 1.0, 6), Transform3D.IDENTITY, steel)
	var magnet := Node3D.new()
	trolley.add_child(magnet)
	var mag_mat := _mat("crane_mag", Color(0.25, 0.25, 0.28), 0.4, 0.6)
	_add(magnet, _cyl(0.85, 0.85, 0.35, 18), Transform3D.IDENTITY, mag_mat, true)
	_add(magnet, _cyl(0.3, 0.45, 0.3, 10), Transform3D(Basis.IDENTITY, Vector3(0, 0.3, 0)), yel)
	var glow := _mat("crane_glow", Color(0.4, 0.8, 1.0), 0.3, 0.0,
		{"emission_enabled": true, "emission": Color(0.35, 0.75, 1.0), "emission_energy_multiplier": 1.5})
	var ring := _add(magnet, _cyl(0.87, 0.87, 0.06, 18), Transform3D(Basis.IDENTITY, Vector3(0, -0.2, 0)), glow)
	# racimo de llaves pegadas al imán
	var rng := RandomNumberGenerator.new()
	rng.seed = z * 31 + 5
	var parts := []
	for i in 26:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 0.75
		parts.append([KF.key_mesh(), _xf(Vector3(cos(a) * r, -0.24 - rng.randf() * 0.25, sin(a) * r),
			Vector3(rng.randf_range(-1.2, 1.2), rng.randf() * TAU, rng.randf_range(-1.2, 1.2)), Vector3.ONE * 1.6),
			KF.type_color(rng.randi() % KF.TYPES.size())])
	var load := _add(magnet, merge(parts), Transform3D.IDENTITY)
	_cranes.append({"zone": z, "bridge": bridge, "trolley": trolley, "cable": cable, "magnet": magnet,
		"load": load, "ring": ring, "y": y, "rx": rx, "z0": z0, "z1": z1, "pz": pz, "t": _rng.randf() * 10.0})


# ================================================================ agentes (solo en la zona donde estás)

## Cuántos agentes de cada tipo tocan con las mejoras de ahora.
func _agent_plan() -> Dictionary:
	var walkers := int(levels.get("patitas", 0)) * 2 + int(levels.get("desfile", 0))
	if int(levels.get("patitas", 0)) > 0:
		walkers += 2
	var mice := int(levels.get("ratones", 0)) * 2
	var carts := 0
	if int(levels.get("carrito", 0)) > 0:
		carts = 1 + int(levels["carrito"]) / 3
	var forks := 1 if int(levels.get("montacargas", 0)) > 0 else 0
	var budget := MAX_AGENTS - carts - forks
	mice = mini(mice, budget / 2)
	walkers = mini(walkers, budget - mice)
	return {"walker": walkers, "mouse": mice, "cart": carts, "fork": forks,
		"hats": int(levels.get("desfile", 0)) > 0}


var _hats := false


## Deja la cantidad justa de agentes sin reiniciar a los que ya andan.
## Solo si cambia el sombrero del desfile se rehacen las llaves con patitas.
func _sync_agents() -> void:
	var z := focus_zone
	if z < 0 or z >= unlocked or boards.size() <= z:
		return
	var plan := _agent_plan()
	if bool(plan["hats"]) != _hats:
		_hats = plan["hats"]
		_remove_agents("walker", 0)
	for kind in ["walker", "mouse", "cart", "fork"]:
		var have := 0
		for a in _agents:
			if a["kind"] == kind:
				have += 1
		var want: int = plan[kind]
		if have > want:
			_remove_agents(kind, want)
		for i in range(have, want):
			_new_agent(z, kind, kind == "walker" and _hats and i % 2 == 0)


func _remove_agents(kind: String, keep: int) -> void:
	var n := 0
	for a in _agents.duplicate():
		if a["kind"] != kind:
			continue
		n += 1
		if n > keep:
			(a["node"] as Node).queue_free()
			_agents.erase(a)


func _rebuild_agents() -> void:
	for c in _agents_root.get_children():
		c.queue_free()
	_agents.clear()
	_hats = int(levels.get("desfile", 0)) > 0
	_sync_agents()


func _new_agent(z: int, kind: String, hat: bool) -> void:
	var node := Node3D.new()
	_agents_root.add_child(node)
	var ts: Array = piles[z].types
	var t: int = ts[_rng.randi() % ts.size()]
	var a := {"node": node, "kind": kind, "zone": z, "type": t, "state": 0, "t": 0.0,
		"from": Vector3.ZERO, "to": Vector3.ZERO, "board": null, "legs": [], "carry": null}
	match kind:
		"walker":
			_add(node, walker_mesh(t, hat), Transform3D.IDENTITY)
			for sx: float in [-1.0, 1.0]:
				var leg := _add(node, leg_mesh(), Transform3D(Basis.IDENTITY, Vector3(0.06 * sx, 0.22, 0)))
				a["legs"].append(leg)
			a["speed"] = _rng.randf_range(1.2, 1.7)
		"mouse":
			_add(node, mouse_mesh(), Transform3D.IDENTITY)
			var carry := _add(node, KF.key_mesh(), Transform3D(Basis(Vector3.UP, PI / 2.0).scaled(Vector3.ONE * 1.6), Vector3(0, 0.3, 0.1)), KF.solid_material(t))
			a["carry"] = carry
			a["speed"] = _rng.randf_range(2.6, 3.4)
		"cart":
			_add(node, cart_mesh(), Transform3D.IDENTITY, null, true)
			a["carry"] = _add(node, cart_load(), Transform3D.IDENTITY)
			a["speed"] = 1.6
		"fork":
			_add(node, forklift_mesh(), Transform3D.IDENTITY, null, true)
			a["speed"] = 1.9
	_agents.append(a)
	_pick_trip(a, true)


## Elige un tablero y un punto de salida al pie de la montaña.
func _pick_trip(a: Dictionary, first := false) -> void:
	var z: int = a["zone"]
	var p: Node3D = piles[z]
	var s: Vector2 = p.current_shape()
	var bl: Array = boards[z]
	var b: Node3D = bl[_rng.randi() % bl.size()]
	if a["kind"] == "walker" or a["kind"] == "mouse":
		# el tablero de su tipo
		for bb in bl:
			if int(bb.type_idx) == int(a["type"]):
				b = bb
	a["board"] = b
	var toward := (b.global_position - p.global_position)
	toward.y = 0
	var ang := atan2(toward.z, toward.x) + _rng.randf_range(-0.7, 0.7)
	var r := s.x * 0.92 + 0.4
	a["from"] = p.global_position + Vector3(cos(ang) * r, 0, sin(ang) * r)
	a["from"].y = 0.0
	var dist := 1.0 if a["kind"] in ["walker", "mouse"] else 2.4
	a["to"] = _board_front(b, _rng.randf_range(-0.9, 0.9), dist)
	a["state"] = 0
	a["t"] = _rng.randf() * 3.0 if first else 0.0
	if first:
		# empiezan desparramados por el camino
		a["state"] = 1 if _rng.randf() < 0.5 else 2
		a["t"] = _rng.randf()


func _process(delta: float) -> void:
	_t += delta
	var focus := focus_zone
	# ---- tubos y cinta
	for s in _streams:
		var mi: MeshInstance3D = s["node"]
		var z: int = s["zone"]
		var on := _working(z) and (z == focus or absf(z - focus) <= 1)
		mi.visible = on
		if not on:
			continue
		var total: float = s["total"]
		var d: float = fposmod(_t * float(s["speed"]) + float(s["phase"]) * total, total)
		var path: Array[Vector3] = s["path"]
		var len: Array[float] = s["len"]
		var i := 0
		while i < len.size() - 2 and d > len[i + 1]:
			i += 1
		var seg := maxf(0.0001, len[i + 1] - len[i])
		mi.position = path[i].lerp(path[i + 1], (d - len[i]) / seg)
		if s["flat"]:
			mi.rotation = Vector3(0, float(s["spin"]), 0)
		else:
			mi.rotation = Vector3(_t * float(s["spin"]), _t * 2.0, 0)
	for b in _belts:
		if _working(b["zone"]):
			(b["mat"] as StandardMaterial3D).uv1_offset.x = -fposmod(_t * 0.9, 1.0) * float(b["dir"])
	for g in _gears:
		if not _working(g["zone"]):
			continue
		if g.get("blink", false):
			(g["node"] as Node3D).visible = fmod(_t, 0.8) < 0.45
		else:
			(g["node"] as Node3D).rotation.z += delta * float(g["speed"])
	for c in _cranes:
		_tick_crane(c, delta)
	# ---- agentes
	var working := _working(focus)
	for a in _agents:
		_tick_agent(a, delta, working)


func _tick_agent(a: Dictionary, delta: float, working: bool) -> void:
	var node: Node3D = a["node"]
	var from: Vector3 = a["from"]
	var to: Vector3 = a["to"]
	var dist := maxf(0.5, from.distance_to(to))
	var speed: float = a["speed"]
	var kind: String = a["kind"]
	if not working:
		# quietos: esperan al pie de la montaña mirando hacia afuera
		if a["state"] != 9:
			a["state"] = 9
			node.position = from
			node.look_at(from + (from - (piles[a["zone"]] as Node3D).global_position) * Vector3(1, 0, 1), Vector3.UP)
			node.scale = Vector3.ONE
			for leg in a["legs"]:
				(leg as Node3D).rotation.x = 0.0
			if a["carry"] != null:
				(a["carry"] as Node3D).visible = false
		return
	if a["state"] == 9:
		_pick_trip(a, true)
	a["t"] += delta
	var t: float = a["t"]
	match int(a["state"]):
		0:  # sale de la montaña
			var k := minf(1.0, t / 0.4)
			node.position = from + Vector3(0, (1.0 - k) * -0.6, 0)
			node.scale = Vector3.ONE * maxf(0.05, k)
			_face(node, to)
			if a["carry"] != null:
				(a["carry"] as Node3D).visible = true
			if k >= 1.0:
				a["state"] = 1
				a["t"] = 0.0
		1:  # va al tablero
			var k := t * speed / dist
			node.position = from.lerp(to, minf(k, 1.0))
			_face(node, to)
			_animate_walk(a, t, speed)
			if k >= 1.0:
				a["state"] = 2 if kind != "walker" else 3
				a["t"] = 0.0
		2:  # vuelve a la montaña (ratones y carritos, vacíos)
			if a["carry"] != null:
				(a["carry"] as Node3D).visible = false
			var k := t * speed / dist
			node.position = to.lerp(from, minf(k, 1.0))
			_face(node, from)
			_animate_walk(a, t, speed)
			if k >= 1.0:
				_pick_trip(a)
		3:  # la llave salta al tablero y desaparece
			var k := minf(1.0, t / 0.45)
			var b: Node3D = a["board"]
			var hook := _board_hook(b, clampf((to - b.global_position).dot(b.global_transform.basis.x), -1.0, 1.0), 1.6)
			node.position = to.lerp(hook, k) + Vector3(0, sin(k * PI) * 0.8, 0)
			node.scale = Vector3.ONE * (1.0 - k * 0.9)
			if k >= 1.0:
				_pick_trip(a)


func _face(node: Node3D, target: Vector3) -> void:
	var d := target - node.position
	d.y = 0
	if d.length() > 0.05:
		node.rotation.y = atan2(-d.x, -d.z)


func _animate_walk(a: Dictionary, t: float, speed: float) -> void:
	var node: Node3D = a["node"]
	match a["kind"]:
		"walker":
			var ph := t * speed * 7.0
			node.position.y = absf(sin(ph)) * 0.07
			node.rotation.z = sin(ph) * 0.12
			var legs: Array = a["legs"]
			(legs[0] as Node3D).rotation.x = sin(ph) * 0.7
			(legs[1] as Node3D).rotation.x = -sin(ph) * 0.7
		"mouse":
			node.position.y = absf(sin(t * 22.0)) * 0.03
		"cart", "fork":
			node.position.y = absf(sin(t * 9.0)) * 0.012


func _tick_crane(c: Dictionary, delta: float) -> void:
	var z: int = c["zone"]
	var bridge: Node3D = c["bridge"]
	var trolley: Node3D = c["trolley"]
	var magnet: Node3D = c["magnet"]
	var cable: MeshInstance3D = c["cable"]
	var p: Node3D = piles[z]
	var s: Vector2 = p.current_shape()
	var working := _working(z)
	if working:
		c["t"] = float(c["t"]) + delta
	# ciclo de 14 s: bajar a la montaña, subir, ir al costado, soltar, volver
	var cyc := fposmod(float(c["t"]), 14.0)
	var side := -1.0 if int(float(c["t"]) / 14.0) % 2 == 0 else 1.0
	var rx: float = c["rx"]
	var y: float = c["y"]
	var top_drop := 1.2                                   # cable recogido
	var pile_drop := maxf(top_drop, y - 0.7 - (s.y + 0.5))  # justo encima de la montaña
	var board_drop := maxf(top_drop, y - 0.7 - 4.6)
	var x := 0.0
	var drop := top_drop
	var loaded := false
	if cyc < 2.0:
		drop = lerpf(top_drop, pile_drop, _ease(cyc / 2.0))
	elif cyc < 3.0:
		drop = pile_drop
		loaded = cyc > 2.4
	elif cyc < 5.0:
		drop = lerpf(pile_drop, top_drop, _ease((cyc - 3.0) / 2.0))
		loaded = true
	elif cyc < 8.0:
		x = lerpf(0.0, side * (rx - 0.9), _ease((cyc - 5.0) / 3.0))
		loaded = true
	elif cyc < 9.5:
		x = side * (rx - 0.9)
		drop = lerpf(top_drop, board_drop, _ease((cyc - 8.0) / 1.5))
		loaded = cyc < 9.3
	elif cyc < 11.0:
		x = side * (rx - 0.9)
		drop = lerpf(board_drop, top_drop, _ease((cyc - 9.5) / 1.5))
	else:
		x = lerpf(side * (rx - 0.9), 0.0, _ease((cyc - 11.0) / 3.0))
	if not working:
		x = 0.0
		drop = top_drop
		loaded = false
	trolley.position.x = x
	bridge.position.z = float(c["pz"]) + sin(float(c["t"]) * 0.21) * (float(c["z1"]) - float(c["pz"])) * 0.5
	magnet.position.y = -drop
	cable.scale.y = drop
	cable.position.y = -drop / 2.0
	(c["load"] as Node3D).visible = loaded
	(c["ring"] as Node3D).visible = loaded


static func _ease(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)


## Punto de un imán de la zona (para que las llaves que vuelan pasen por ahí).
func magnet_point(z: int, rng: RandomNumberGenerator) -> Variant:
	if not _magnets.has(z) or (_magnets[z] as Array).is_empty():
		return null
	var pts: Array = _magnets[z]
	return pts[rng.randi() % pts.size()]
