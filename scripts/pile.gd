extends Node3D
## La montaña: UN MILLÓN de llaves reales.
##
## - Cada llave existe en datos con su índice lógico (0..999,999), su metal y su columna:
##   333,334 doradas, 333,333 de cobre y 333,333 de acero.
## - Están apiladas en columnas sobre una cuadrícula (un "heightmap"): cada columna es una
##   pila de índices de abajo hacia arriba.
## - Se dibujan con exactamente 3 MultiMeshInstance3D (acero, cobre, oro), sin sombras.
## - Corteza (shell culling): solo se dibujan las SHELL capas de arriba de cada columna y las
##   que asoman por los costados donde la columna vecina es más baja. El interior, tapado,
##   no se manda a la GPU. Al despejar la superficie se van "destapando" las de abajo.
## - Al sacar una llave, su lugar en el MultiMesh lo ocupa la última activa (swap) y se baja
##   visible_instance_count: la GPU nunca procesa llaves muertas.
## - Las de encima bajan suavemente a ocupar el hueco (sin físicas) y sale volando una llave
##   del pool en arco (Bézier) hacia la mano, el gato o un tablero.
## - Sincronía con el juego: la montaña tiene siempre 1,000,000 − ordenadas − en la mano.
##   Lo pregunta a `source` (lo pone main.gd) y quita las que hagan falta. Así siguen
##   intactas todas las mecánicas (mano, máquinas, ratones, gato, pedidos).

const KF = preload("res://scripts/key_factory.gd")
const TOTAL := 1000000
const CELL := 0.24              # lado de cada columna (m)
const DY := 0.032               # altura de cada capa de llaves (m)
const RADIUS := 11.0            # radio de la montaña llena (m)
const SHELL := 3                # capas que se dibujan bajo la cima de cada columna
const STRIDE := 3               # en las laderas se dibuja 1 de cada STRIDE capas (cada llave tapa ~4)
const KEY_SCALE := 0.95
const SETTLE_TIME := 0.22       # lo que tarda una llave en bajar un hueco
const MAX_REMOVE_FRAME := 6000  # tope de llaves que se quitan por cuadro (cargas grandes)
const POOL_SIZE := 48           # llaves voladoras reutilizables
const METAL_COLORS := [Color(0.70, 0.76, 0.86), Color(0.78, 0.36, 0.20), Color(1.0, 0.76, 0.28)]
const STEEL := 0
const COPPER := 1
const GOLD := 2
const METAL_COUNT := [333333, 333333, 333334]   # acero, cobre, oro = 1,000,000

# --- datos del millón (compartidos: se construyen una vez y sobreviven a los cambios de entrega)
static var _mms: Array[MultiMesh] = []           # uno por metal
static var _cols: Array[PackedInt32Array] = []   # columna -> índices de abajo hacia arriba
static var _col_xz := PackedVector2Array()
static var _col_nb := PackedInt32Array()         # 4 vecinas por columna (-1 = fuera)
static var _from := PackedInt32Array()           # por columna: desde qué capa se dibuja
static var _col_of := PackedInt32Array()         # llave -> columna
static var _grid := PackedInt32Array()           # celda de la cuadrícula -> columna (-1 = fuera)
static var _side := 0                            # celdas por lado de la cuadrícula
static var _slot_of := PackedInt32Array()        # llave -> lugar en el MultiMesh de su metal (-1 = no se dibuja)
static var _key_in_slot: Array[PackedInt32Array] = []   # por metal: lugar -> llave
static var _active := PackedInt32Array([0, 0, 0])       # por metal: lugares en uso (= visible_instance_count)
static var _cap := PackedInt32Array([0, 0, 0])          # por metal: lugares reservados
static var _present := 0          # llaves que quedan en la montaña
static var _built_for := -1
static var _peak_levels := 1      # capas de la columna central con la montaña llena
static var _build_task := -1
static var _build_result: Dictionary = {}
static var _build_mutex := Mutex.new()

# --- interfaz que usa el resto del juego (igual que antes)
var zone := 0
var radius := RADIUS
var height := 9.0
var key_scale := 1.0
var count := TOTAL
var types: Array = [0, 1]
## Devuelve cuántas llaves deben quedar en la montaña (lo pone main.gd).
var source: Callable
## Devuelve a dónde vuela una llave que sale de la montaña (lo pone main.gd).
var fly_to: Callable

var _mmis: Array[MultiMeshInstance3D] = []
var _glow: OmniLight3D
var _shape: ConvexPolygonShape3D
var _shape_f := -1.0
var _col: CollisionShape3D
var _active_node := true
var _rng := RandomNumberGenerator.new()
var _settling: Array[Dictionary] = []    # {i, col, from, t}
var _pool: Array[MeshInstance3D] = []
var _flying: Array[Dictionary] = []     # {node, p0, p1, p2, t, dur, spin}
var _fly_budget := 0.0
# núcleo: superficie opaca justo bajo las llaves (que no se vea el hueco entre ellas)
var _core: MeshInstance3D
var _core_mesh := ArrayMesh.new()
var _core_idx := PackedInt32Array()
var _core_dirty := true
var _core_t := 0.0


## Radio y alto "de diseño" según el tamaño de la zona (lo usa el plano del cuarto).
static func dims(size: int) -> Vector2:
	var k := pow(size / 2000.0, 0.13)
	return Vector2(10.5 * k, 8.5 * k)


func setup(z: int, _size: int, key_types: Array) -> void:
	zone = z
	types = key_types
	radius = RADIUS


# ------------------------------------------------------------------ forma
## Radio y alto cuando queda la fracción f (1 = llena). Al vaciarse se aplana desde arriba.
func shape_at(f: float) -> Vector2:
	f = clampf(f, 0.0, 1.0)
	var top := float(_peak_levels) * DY
	return Vector2(RADIUS * lerpf(0.3, 1.0, pow(f, 0.22)), maxf(0.05, top * pow(f, 0.62)))


func current_shape() -> Vector2:
	return shape_at(float(_present) / TOTAL)


## Punto al azar sobre la superficie actual (para las llaves que salen volando).
func surface_point(rng: RandomNumberGenerator) -> Vector3:
	if _cols.is_empty():
		return global_position + Vector3(0, height * 0.5, 0)
	for _try in 8:
		var c := rng.randi() % _cols.size()
		var n := _cols[c].size()
		if n > 0:
			var xz := _col_xz[c]
			return to_global(Vector3(xz.x, n * DY, xz.y))
	return global_position + Vector3(0, current_shape().y * 0.5, 0)


# ------------------------------------------------------------------ ciclo de vida
func _ready() -> void:
	_rng.seed = 1961
	# exactamente 3 MultiMeshInstance3D: acero, cobre y oro (sin sombras: el SSAO oscurece)
	for m in 3:
		var mmi := MultiMeshInstance3D.new()
		mmi.material_override = _key_material(m)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mmi.visible = not OS.get_cmdline_user_args().has("--nopile")  # pruebas de rendimiento
		add_child(mmi)
		_mmis.append(mmi)

	_core = MeshInstance3D.new()
	_core.mesh = _core_mesh
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_core.visible = not OS.get_cmdline_user_args().has("--nopile")
	add_child(_core)

	_glow = OmniLight3D.new()
	_glow.light_color = Color(0.35, 1.0, 0.6)
	_glow.light_energy = 4.0
	_glow.omni_range = RADIUS * 0.9
	_glow.visible = false
	add_child(_glow)

	var body := StaticBody3D.new()
	body.set_meta("kind", "pile")
	body.set_meta("pile", self)
	_shape = ConvexPolygonShape3D.new()
	_col = CollisionShape3D.new()
	_update_shape(1.0)   # puntos antes de asignar la forma (un casco vacío da error)
	_col.shape = _shape
	body.add_child(_col)
	add_child(body)

	for k in POOL_SIZE:
		var mi := MeshInstance3D.new()
		mi.mesh = KF.key_mesh_lo()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		mi.top_level = true
		add_child(mi)
		_pool.append(mi)

	var want := _wanted()
	if not _mms.is_empty() and _built_for >= 0 and want <= _present:
		_attach()
	else:
		_start_build(want)
	_update_shape(float(_present) / TOTAL)


func _exit_tree() -> void:
	_wait_build()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_wait_build()


static func _wait_build() -> void:
	if _build_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_build_task)
		_build_task = -1


func _wanted() -> int:
	if source.is_valid():
		return clampi(int(source.call()), 0, TOTAL)
	return TOTAL


func _attach() -> void:
	for m in 3:
		_mmis[m].multimesh = _mms[m]
	height = shape_at(1.0).y
	_core_dirty = true
	_core_build()


# ------------------------------------------------------------------ construcción (en un hilo)
func _start_build(present: int) -> void:
	_wait_build()
	_build_mutex.lock()
	_build_result = {}
	_build_mutex.unlock()
	_build_task = WorkerThreadPool.add_task(_build_data.bind(present))


## Arma las columnas, reparte el millón, quita las que ya no están y escribe la corteza
## en los búferes de los 3 MultiMesh.
static func _build_data(present: int) -> void:
	var xz := PackedVector2Array()
	var weights := PackedFloat32Array()
	var steps := int(ceil(RADIUS / CELL))
	var side := steps * 2 + 1
	var grid := PackedInt32Array()   # celda de la cuadrícula -> columna (-1 = fuera)
	grid.resize(side * side)
	grid.fill(-1)
	var wsum := 0.0
	for gx in range(-steps, steps + 1):
		for gz in range(-steps, steps + 1):
			var p := Vector2(gx * CELL, gz * CELL)
			var r := p.length() / RADIUS
			if r >= 1.0:
				continue
			grid[(gx + steps) * side + (gz + steps)] = xz.size()
			var w := (1.0 - r * r) * minf(1.0, (1.0 - r) / 0.22)   # paraboloide con pie suave (sin acantilado en el borde)
			xz.append(p)
			weights.append(w)
			wsum += w
	var ncol := xz.size()
	# vecinas (para saber qué capas asoman por los costados)
	var nb := PackedInt32Array()
	nb.resize(ncol * 4)
	nb.fill(-1)
	for gx in range(-steps, steps + 1):
		for gz in range(-steps, steps + 1):
			var c := grid[(gx + steps) * side + (gz + steps)]
			if c < 0:
				continue
			var k := 0
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx := gx + d.x + steps
				var nz := gz + d.y + steps
				if nx >= 0 and nx < side and nz >= 0 and nz < side:
					nb[c * 4 + k] = grid[nx * side + nz]
				k += 1
	# cuántas llaves por columna (suman exactamente un millón)
	var counts := PackedInt32Array()
	counts.resize(ncol)
	var total := 0
	for c in ncol:
		counts[c] = int(TOTAL * weights[c] / wsum)
		total += counts[c]
	var c2 := 0
	while total < TOTAL:   # el resto, en las columnas del centro
		if weights[c2] > 0.6:
			counts[c2] += 1
			total += 1
		c2 = (c2 + 1) % ncol
	# índices: columna por columna, de abajo hacia arriba
	var cols: Array[PackedInt32Array] = []
	var col_of := PackedInt32Array()
	col_of.resize(TOTAL)
	var idx := 0
	var peak := 1
	for c in ncol:
		var stack := PackedInt32Array()
		stack.resize(counts[c])
		for k in counts[c]:
			stack[k] = idx
			col_of[idx] = c
			idx += 1
		cols.append(stack)
		peak = maxi(peak, counts[c])
	# lo ya ordenado se va de la cima: nivel tope común (la montaña se aplana desde arriba)
	if present < TOTAL:
		var lo := 0
		var hi := peak
		while lo < hi:
			var mid := (lo + hi) / 2
			var keep := 0
			for c in ncol:
				keep += mini(counts[c], mid)
			if keep >= present:
				hi = mid
			else:
				lo = mid + 1
		var cap_lv := lo
		var kept := 0
		for c in ncol:
			var n := mini(counts[c], cap_lv)
			cols[c].resize(n)
			kept += n
		var c3 := 0
		while kept > present:   # ajuste fino: unas pocas de más en la meseta
			if cols[c3].size() == cap_lv and cap_lv > 0:
				cols[c3].resize(cap_lv - 1)
				kept -= 1
			c3 = (c3 + 1) % ncol
	# corteza: desde qué capa se dibuja cada columna
	var from := PackedInt32Array()
	from.resize(ncol)
	var drawn := PackedInt32Array([0, 0, 0])
	for c in ncol:
		from[c] = _shell_from(cols, nb, c)
		var hc := cols[c].size()
		for lv in range(from[c], hc):
			if _drawn_at(lv, hc, from[c]):
				drawn[metal_of(cols[c][lv])] += 1
	# lugares: lo dibujado ahora + margen para lo que se va destapando
	var cap := PackedInt32Array([0, 0, 0])
	var bufs: Array[PackedFloat32Array] = []
	var kis: Array[PackedInt32Array] = []
	for m in 3:
		cap[m] = mini(METAL_COUNT[m], int(drawn[m] * 1.4) + 6000)
		var b := PackedFloat32Array()
		b.resize(cap[m] * 16)
		bufs.append(b)
		var ks := PackedInt32Array()
		ks.resize(cap[m])
		ks.fill(-1)
		kis.append(ks)
	var slot_of := PackedInt32Array()
	slot_of.resize(TOTAL)
	slot_of.fill(-1)
	var active := PackedInt32Array([0, 0, 0])
	for c in ncol:
		var stack: PackedInt32Array = cols[c]
		for lv in range(from[c], stack.size()):
			if not _drawn_at(lv, stack.size(), from[c]):
				continue
			var i := stack[lv]
			var m := metal_of(i)
			var s := active[m]
			active[m] = s + 1
			slot_of[i] = s
			kis[m][s] = i
			_write(bufs[m], s, i, xz[c], lv)
	_build_mutex.lock()
	_build_result = {"cols": cols, "xz": xz, "nb": nb, "from": from, "col_of": col_of,
		"slot_of": slot_of, "kis": kis, "active": active, "cap": cap, "bufs": bufs,
		"present": present, "peak": peak, "grid": grid, "side": side}
	_build_mutex.unlock()


## Primera capa visible de la columna c: las SHELL de arriba y las que asoman por los
## costados (todo lo que está por encima de la vecina más baja).
static func _shell_from(cols: Array[PackedInt32Array], nb: PackedInt32Array, c: int) -> int:
	var h := cols[c].size()
	var low := h
	for k in 4:
		var n := nb[c * 4 + k]
		low = mini(low, 0 if n < 0 else cols[n].size())
	return maxi(0, mini(h - SHELL, low - 1))


## ¿Se dibuja la capa lv de una columna de alto h cuya ladera empieza en from?
## Arriba, las SHELL capas enteras; en la ladera, 1 de cada STRIDE (cada llave, inclinada,
## tapa unas 4 capas). Las de la ladera no cambian de capa al sacar llaves de arriba.
static func _drawn_at(lv: int, h: int, from: int) -> bool:
	return lv >= h - SHELL or (lv >= from and lv % STRIDE == 0)


static func _h(i: int, salt: int) -> float:
	var v := sin(float(i) * 12.9898 + float(salt) * 78.233) * 43758.5453
	return v - floorf(v)


static func metal_of(i: int) -> int:
	# permutación del millón: exactamente 333,334 doradas, 333,333 de cobre y 333,333 de acero
	var v := (i * 389) % TOTAL
	match v % 3:
		0: return GOLD
		1: return COPPER
	return STEEL


static func _xf(i: int, cxz: Vector2, level: float) -> Transform3D:
	var b := Basis.from_euler(Vector3((_h(i, 2) - 0.5) * 0.8, _h(i, 1) * TAU, (_h(i, 3) - 0.5) * 0.8))
	b = b.scaled(Vector3.ONE * KEY_SCALE * lerpf(0.85, 1.15, _h(i, 4)))
	var p := Vector3(cxz.x + (_h(i, 5) - 0.5) * CELL, level * DY + 0.012, cxz.y + (_h(i, 6) - 0.5) * CELL)
	p -= b * Vector3(0.17, 0.0, 0.0)   # el centro de la llave (no el ojo) cae en su lugar
	return Transform3D(b, p)


static func _color(i: int) -> Color:
	var c: Color = METAL_COLORS[metal_of(i)]
	var v := _h(i, 7)
	return c.lightened(v * 0.18) if v > 0.5 else c.darkened((0.5 - v) * 0.3)


static func _write(buf: PackedFloat32Array, slot: int, i: int, cxz: Vector2, level: float) -> void:
	var t := _xf(i, cxz, level)
	var col := _color(i)
	var o := slot * 16
	buf[o] = t.basis.x.x
	buf[o + 1] = t.basis.y.x
	buf[o + 2] = t.basis.z.x
	buf[o + 3] = t.origin.x
	buf[o + 4] = t.basis.x.y
	buf[o + 5] = t.basis.y.y
	buf[o + 6] = t.basis.z.y
	buf[o + 7] = t.origin.y
	buf[o + 8] = t.basis.x.z
	buf[o + 9] = t.basis.y.z
	buf[o + 10] = t.basis.z.z
	buf[o + 11] = t.origin.z
	buf[o + 12] = col.r
	buf[o + 13] = col.g
	buf[o + 14] = col.b
	buf[o + 15] = 1.0


func _finish_build() -> bool:
	_build_mutex.lock()
	var res := _build_result
	_build_mutex.unlock()
	if res.is_empty():
		return false
	_wait_build()
	_cols = res["cols"]
	_col_xz = res["xz"]
	_col_nb = res["nb"]
	_from = res["from"]
	_col_of = res["col_of"]
	_grid = res["grid"]
	_side = int(res["side"])
	_slot_of = res["slot_of"]
	_key_in_slot = res["kis"]
	_active = res["active"]
	_cap = res["cap"]
	_present = int(res["present"])
	_built_for = _present
	_peak_levels = int(res["peak"])
	var bufs: Array[PackedFloat32Array] = res["bufs"]
	for m in 3:
		if _mms.size() <= m:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = KF.key_mesh_lo()
			# sin esto Godot recalcula la caja de todas las instancias en cada cambio
			mm.custom_aabb = AABB(Vector3(-RADIUS - 1.0, -0.5, -RADIUS - 1.0), Vector3(RADIUS * 2.0 + 2.0, 14.0, RADIUS * 2.0 + 2.0))
			_mms.append(mm)
		var mmm: MultiMesh = _mms[m]
		mmm.instance_count = _cap[m]
		RenderingServer.multimesh_set_buffer(mmm.get_rid(), bufs[m])
		mmm.visible_instance_count = _active[m]
	_build_mutex.lock()
	_build_result = {}
	_build_mutex.unlock()
	if OS.get_cmdline_user_args().has("--fpslog"):
		print("PILA dibujadas=%d de %d (lugares %d)" % [_active[0] + _active[1] + _active[2], _present, _cap[0] + _cap[1] + _cap[2]])
	_settling.clear()
	_attach()
	_update_shape(float(_present) / TOTAL)
	return true


# ------------------------------------------------------------------ dibujo: lugares del MultiMesh
## Pone la llave i (de la capa `level` de su columna) en el primer lugar libre de su metal.
func _draw_add(i: int, level: int) -> void:
	if _slot_of[i] >= 0:
		return
	var m := metal_of(i)
	var s := _active[m]
	if s >= _cap[m]:
		return   # sin lugar (muy raro): esa llave tapada no se dibuja
	var ks: PackedInt32Array = _key_in_slot[m]
	ks[s] = i
	_slot_of[i] = s
	_active[m] = s + 1
	var mm: MultiMesh = _mms[m]
	mm.set_instance_transform(s, _xf(i, _col_xz[_col_of[i]], level))
	mm.set_instance_color(s, _color(i))
	mm.visible_instance_count = s + 1


## Quita la llave i del dibujo: la última activa de su metal pasa a su lugar (swap).
func _draw_remove(i: int) -> void:
	var s := _slot_of[i]
	if s < 0:
		return
	var m := metal_of(i)
	var last := _active[m] - 1
	var ks: PackedInt32Array = _key_in_slot[m]
	var mm: MultiMesh = _mms[m]
	if s != last:
		var j := ks[last]
		ks[s] = j
		_slot_of[j] = s
		var cj := _col_of[j]
		mm.set_instance_transform(s, _xf(j, _col_xz[cj], _cols[cj].find(j)))
		mm.set_instance_color(s, _color(j))
	ks[last] = -1
	_slot_of[i] = -1
	_active[m] = last
	mm.visible_instance_count = last


## Mueve la instancia de la llave i (si se está dibujando).
func _set_xf(i: int, t: Transform3D) -> void:
	var s := _slot_of[i]
	if s >= 0:
		_mms[metal_of(i)].set_instance_transform(s, t)


## Destapa lo que quedó a la vista en la columna c (al bajar ella o una vecina).
func _refresh_col(c: int) -> void:
	if c < 0:
		return
	var stack: PackedInt32Array = _cols[c]
	var h := stack.size()
	var nf := _shell_from(_cols, _col_nb, c)   # solo baja: las alturas nunca crecen
	for lv in range(mini(nf, _from[c]), h):
		var i := stack[lv]
		var want := _drawn_at(lv, h, nf)
		if want and _slot_of[i] < 0:
			_draw_add(i, lv)
		elif not want and _slot_of[i] >= 0:
			_draw_remove(i)
	_from[c] = nf


# ------------------------------------------------------------------ núcleo opaco
## Una superficie de metal oscuro que sigue la altura de cada columna, un poco por debajo
## de las llaves de arriba. Por los huecos entre llaves se ve "más llaves al fondo", no vacío.
func _core_build() -> void:
	_core_dirty = false
	_core_t = 0.25   # como mucho 4 veces por segundo
	var n := _side
	if n <= 0 or _grid.size() != n * n:
		return
	var steps := (n - 1) / 2
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	for k in n * n:
		var c := _grid[k]
		var h := _cols[c].size() if c >= 0 else 0
		hs[k] = maxf(-0.03, h * DY - 0.07) if h > 0 else -0.03
	var verts := PackedVector3Array()
	verts.resize(n * n)
	var norms := PackedVector3Array()
	norms.resize(n * n)
	for gx in n:
		for gz in n:
			var k := gx * n + gz
			verts[k] = Vector3((gx - steps) * CELL, hs[k], (gz - steps) * CELL)
			var hl := hs[maxi(gx - 1, 0) * n + gz]
			var hr := hs[mini(gx + 1, n - 1) * n + gz]
			var hd := hs[gx * n + maxi(gz - 1, 0)]
			var hu := hs[gx * n + mini(gz + 1, n - 1)]
			norms[k] = Vector3(hl - hr, 2.0 * CELL, hd - hu).normalized()
	if _core_idx.is_empty():
		for gx in n - 1:
			for gz in n - 1:
				var a := gx * n + gz
				if _grid[a] < 0 and _grid[a + 1] < 0 and _grid[a + n] < 0 and _grid[a + n + 1] < 0:
					continue
				_core_idx.append_array(PackedInt32Array([a, a + n, a + 1, a + 1, a + n, a + n + 1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = _core_idx
	_core_mesh.clear_surfaces()
	_core_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_core_mesh.surface_set_material(0, _core_material())


static var _core_mat: ShaderMaterial = null


## Metal en manchitas de acero, cobre y oro (más oscuras que las llaves: "las del fondo").
static func _core_material() -> ShaderMaterial:
	if _core_mat == null:
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 c0;
uniform vec3 c1;
uniform vec3 c2;
varying vec3 wp;
float hh(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 q = wp.xz / 0.07 + vec2(wp.y * 6.0, -wp.y * 5.0);
	vec2 i = floor(q);
	vec2 f = smoothstep(0.0, 1.0, fract(q));
	float r = mix(mix(hh(i), hh(i + vec2(1, 0)), f.x), mix(hh(i + vec2(0, 1)), hh(i + vec2(1, 1)), f.x), f.y);
	vec3 col = r < 0.4 ? mix(c0, c1, r / 0.4) : mix(c1, c2, (r - 0.4) / 0.6);
	float v = fract(r * 7.13);
	ALBEDO = col * (0.10 + 0.14 * v);
	METALLIC = 0.7;
	ROUGHNESS = 0.45 + 0.2 * v;
}
"""
		_core_mat = ShaderMaterial.new()
		_core_mat.shader = sh
		var mc: Array = METAL_COLORS
		_core_mat.set_shader_parameter("c0", Vector3(mc[0].r, mc[0].g, mc[0].b))
		_core_mat.set_shader_parameter("c1", Vector3(mc[1].r, mc[1].g, mc[1].b))
		_core_mat.set_shader_parameter("c2", Vector3(mc[2].r, mc[2].g, mc[2].b))
	return _core_mat


# ------------------------------------------------------------------ cada cuadro
func _process(delta: float) -> void:
	if _build_task >= 0 or not _build_result.is_empty():
		_finish_build()
		return
	if _mms.is_empty():
		return
	var want := _wanted()
	if want > _present:
		# partida nueva (o se devolvieron llaves): se rearma el millón en un hilo
		_start_build(want)
		return
	var diff := _present - want
	if diff > 0:
		var quiet := diff > 2000   # carga grande: sin animación ni llaves voladoras
		for k in mini(diff, MAX_REMOVE_FRAME):
			_remove_one(quiet)
		_update_shape(float(_present) / TOTAL)
	_tick_settle(delta)
	_tick_flying(delta)
	_core_t -= delta
	if _core_dirty and _core_t <= 0.0:
		_core_build()


## Saca una llave de cerca de la cima de una columna alta (la montaña se gasta desde arriba).
func _remove_one(quiet: bool) -> void:
	var ncol := _cols.size()
	var best := -1
	var best_n := 0
	for _try in 10:
		var c := _rng.randi() % ncol
		var n := _cols[c].size()
		if n > best_n:
			best = c
			best_n = n
	if best < 0:
		for c in ncol:   # quedan poquitas: búsqueda completa
			if _cols[c].size() > 0:
				best = c
				best_n = _cols[c].size()
				break
	if best < 0:
		_present = 0
		return
	var stack: PackedInt32Array = _cols[best]
	var depth := 0 if quiet else mini(_rng.randi() % 3, best_n - 1)
	var at := best_n - 1 - depth
	var i := stack[at]
	var xz := _col_xz[best]
	var from_t := _xf(i, xz, at)
	_draw_remove(i)
	stack.remove_at(at)
	_cols[best] = stack
	_present -= 1
	_core_dirty = true

	# las de encima bajan un hueco
	for lv in range(at, stack.size()):
		var j := stack[lv]
		if quiet:
			_set_xf(j, _xf(j, xz, lv))
		else:
			_settling.append({"i": j, "col": best, "from": float(lv + 1), "t": 0.0})
	# lo que quedó a la vista: en esta columna y en sus vecinas
	_refresh_col(best)
	for k in 4:
		_refresh_col(_col_nb[best * 4 + k])
	if not quiet:
		_launch(to_global(from_t.origin), metal_of(i))


func _tick_settle(delta: float) -> void:
	var k := 0
	while k < _settling.size():
		var s := _settling[k]
		var t: float = minf(1.0, float(s["t"]) + delta / SETTLE_TIME)
		s["t"] = t
		var e := 1.0 - (1.0 - t) * (1.0 - t)   # cae rápido y se asienta
		var i: int = s["i"]
		var c: int = s["col"]
		var now := _cols[c].find(i)   # su lugar real (pudo moverse otra vez)
		if now < 0 or _slot_of[i] < 0:
			_settling.remove_at(k)
			continue
		_set_xf(i, _xf(i, _col_xz[c], lerpf(float(s["from"]), float(now), e)))
		if t >= 1.0:
			_settling.remove_at(k)
		else:
			k += 1


# ------------------------------------------------------------------ llaves voladoras (pool)
func _launch(from: Vector3, metal: int) -> void:
	_fly_budget = minf(_fly_budget + 1.0, 6.0)
	if _fly_budget < 1.0 or not fly_to.is_valid():
		return
	var node: MeshInstance3D = null
	for mi in _pool:
		if not mi.visible:
			node = mi
			break
	if node == null:
		return
	_fly_budget -= 1.0
	var to: Vector3 = fly_to.call(from)
	var mid := (from + to) * 0.5 + Vector3(0, 1.2 + from.distance_to(to) * 0.35, 0)
	node.material_override = _fly_material(metal)
	node.global_position = from
	node.scale = Vector3.ONE * KEY_SCALE
	node.visible = true
	_flying.append({"node": node, "p0": from, "p1": mid, "p2": to, "t": 0.0,
		"dur": _rng.randf_range(0.45, 0.75), "spin": _rng.randf_range(6.0, 12.0)})


func _tick_flying(delta: float) -> void:
	_fly_budget = minf(_fly_budget + delta * 30.0, 6.0)
	var k := 0
	while k < _flying.size():
		var f := _flying[k]
		var node: MeshInstance3D = f["node"]
		if not is_instance_valid(node):
			_flying.remove_at(k)
			continue
		var t: float = minf(1.0, float(f["t"]) + delta / float(f["dur"]))
		f["t"] = t
		var a: Vector3 = f["p0"]
		var b: Vector3 = f["p1"]
		var c: Vector3 = f["p2"]
		var u := 1.0 - t
		node.global_position = a * u * u + b * 2.0 * u * t + c * t * t   # Bézier cuadrática
		node.rotate_y(delta * float(f["spin"]))
		node.rotate_z(delta * float(f["spin"]) * 0.6)
		if t >= 1.0:
			node.visible = false
			_flying.remove_at(k)
		else:
			k += 1


static var _fly_mats: Array[StandardMaterial3D] = []


static func _fly_material(metal: int) -> StandardMaterial3D:
	if _fly_mats.is_empty():
		for m in 3:
			var sm := StandardMaterial3D.new()
			sm.albedo_color = METAL_COLORS[m]
			sm.metallic = 0.85
			sm.roughness = 0.25
			if m == GOLD:
				sm.emission_enabled = true
				sm.emission = Color(1.0, 0.7, 0.25)
				sm.emission_energy_multiplier = 0.6
			_fly_mats.append(sm)
	return _fly_mats[metal]


# ------------------------------------------------------------------ material (PBR + destello en las doradas)
static var _mats: Array[ShaderMaterial] = []


static func _key_material(metal: int) -> ShaderMaterial:
	if _mats.size() == 3:
		return _mats[metal]
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform float gold = 0.0;   // 1 en el MultiMesh de las doradas
varying float sparkle;
void vertex() {
	float h = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	float wave = sin(TIME * (0.6 + h * 0.8) + h * 80.0);
	sparkle = gold * pow(max(wave, 0.0), 60.0);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	METALLIC = 0.85;
	ROUGHNESS = 0.25;
	SPECULAR = 0.6;
	EMISSION = COLOR.rgb * sparkle * 4.0;
}
"""
	for m in 3:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("gold", 1.0 if m == GOLD else 0.0)
		_mats.append(sm)
	return _mats[metal]


# ------------------------------------------------------------------ lo que llama main.gd
func set_active(on: bool) -> void:
	_active_node = on
	visible = on


func set_mystery(on: bool) -> void:
	_glow.visible = on


## main.gd la sigue llamando; la cantidad real la saca de `source` cada cuadro.
func set_fraction(_f: float) -> void:
	var s := current_shape()
	_glow.position = Vector3(s.x * 0.25, s.y * 0.85, s.x * 0.25)
	_glow.omni_range = maxf(4.0, s.x * 0.9)


func _update_shape(f: float) -> void:
	if absf(f - _shape_f) < 0.002 and f > 0.0:
		return
	var s := shape_at(f)
	_shape_f = f
	height = s.y
	var pts := PackedVector3Array()
	for ring in 5:
		var y := ring / 4.0
		var rr := sqrt(maxf(0.0, 1.0 - y * y))
		var segs := 1 if ring == 4 else 14
		for k in segs:
			var a := TAU * k / segs
			pts.append(Vector3(cos(a) * rr * s.x, y * maxf(0.4, s.y), sin(a) * rr * s.x))
	_shape.points = pts
	_col.disabled = f <= 0.0
