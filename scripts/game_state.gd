extends RefCounted
## Todo lo que se guarda de una partida.

const SAVE_PATH := "user://partida.json"
## La prueba automática usa otro archivo para no tocar tu partida.
static var save_path := SAVE_PATH
const Zones = preload("res://scripts/zones.gd")

## El menú lo pone en true para empezar de cero.
static var start_new := false
## Sensibilidad del mouse (la pone el menú de opciones).
static var mouse_sens := 0.0025
## Campo de visión de la cámara (opciones).
static var fov := 75.0
## Calidad gráfica: 0 baja, 1 media, 2 alta.
static var quality := 2
## Balanceo al caminar y sacudidas de cámara (se pueden apagar por mareo).
static var motion := true
## Invertir el eje vertical al mirar.
static var invert_y := false
static var show_timer := false
static var show_fps := false

var money := 0.0
var recuerdos := 0
var owned: Array = []
var sorted_zone: Array = [0, 0, 0, 0, 0, 0]
var board_counts: Array = []      # [0][tipo] llaves colgadas en ese tablero (un tablero por tipo)
var unlocked := 6                 # ya no hay entregas: el cuarto está completo desde el inicio
var zones_done: Array = [false, false, false, false, false, false]
var chests_found: Array = [0, 0, 0, 0, 0, 0]
var pending_mystery: Array = []   # zonas con una llave misteriosa esperando en la montaña
## Llaves verdes que llevas en la mano (tramo de su baúl). La mano no se guarda: al guardar
## vuelven a la montaña junto con las pendientes, para que el baúl no se pierda.
var held_mystery: Array = []
var chest_note_idx := 0
var play_time := 0.0
var finished := false
var achievements: Array = []      # ids de logros desbloqueados
var stats: Dictionary = {}        # contadores para logros (caricias, tableros llenos...)
var saved_at := 0                 # hora (unix) del último guardado, para el progreso fuera de línea


func stat(k: String) -> int:
	return int(stats.get(k, 0))


func stat_add(k: String, n := 1) -> void:
	stats[k] = stat(k) + n


func _init() -> void:
	for z in 6:
		var row := []
		for t in 5:
			row.append(0)
		board_counts.append(row)


func total_sorted() -> int:
	var s := 0
	for v in sorted_zone:
		s += int(v)
	return s


func to_dict() -> Dictionary:
	return {
		"v": 1, "money": money, "recuerdos": recuerdos, "owned": owned,
		"sorted_zone": sorted_zone, "board_counts": board_counts, "unlocked": unlocked,
		"zones_done": zones_done, "chests_found": chests_found, "pending_mystery": held_mystery + pending_mystery,
		"chest_note_idx": chest_note_idx, "play_time": play_time, "finished": finished,
		"achievements": achievements, "stats": stats, "saved_at": saved_at,
	}


func from_dict(d: Dictionary) -> void:
	money = float(d.get("money", 0.0))
	recuerdos = int(d.get("recuerdos", 0))
	owned = (d.get("owned", []) as Array).map(func(x): return int(x))
	sorted_zone = (d.get("sorted_zone", sorted_zone) as Array).map(func(x): return int(x))
	var bc: Array = d.get("board_counts", board_counts)
	for z in mini(6, bc.size()):
		for t in mini(5, (bc[z] as Array).size()):
			# Antes había un tablero por zona: ahora se juntan en uno por tipo.
			board_counts[0][t] += int(bc[z][t])
	unlocked = 6   # partidas viejas (con entregas) se abren completas
	zones_done = d.get("zones_done", zones_done)
	chests_found = (d.get("chests_found", chests_found) as Array).map(func(x): return int(x))
	pending_mystery = (d.get("pending_mystery", []) as Array).map(func(x): return int(x))
	chest_note_idx = int(d.get("chest_note_idx", 0))
	play_time = float(d.get("play_time", 0.0))
	finished = bool(d.get("finished", false))
	achievements = (d.get("achievements", []) as Array).map(func(x): return str(x))
	var sd = d.get("stats", {})
	stats = sd if typeof(sd) == TYPE_DICTIONARY else {}
	saved_at = int(d.get("saved_at", 0))
	# una partida dañada o vieja con menos tramos no debe tronar el juego: se completa a 6
	sorted_zone = _six(sorted_zone, 0)
	zones_done = _six(zones_done, false)
	chests_found = _six(chests_found, 0)


static func _six(a: Array, fill) -> Array:
	var out := a.duplicate()
	if out.size() > 6:
		out.resize(6)
	while out.size() < 6:
		out.append(fill)
	return out


func save() -> void:
	saved_at = int(Time.get_unix_time_from_system())
	# Se escribe primero a un archivo temporal y luego se reemplaza: si el juego se cierra a
	# medio guardar, la partida anterior queda intacta (y una copia en .bak por si acaso).
	var tmp := save_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(to_dict()))
	f.close()
	var full := ProjectSettings.globalize_path(save_path)
	if FileAccess.file_exists(save_path):
		DirAccess.copy_absolute(full, full + ".bak")
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), full)


static func has_save() -> bool:
	return FileAccess.file_exists(save_path)


static func delete_save() -> void:
	for p in [save_path, save_path + ".bak"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


## Devuelve una partida cargada, o null si no hay.
static func load_saved():
	if not has_save():
		return null
	var d = _read(save_path)
	if typeof(d) != TYPE_DICTIONARY:
		d = _read(save_path + ".bak")  # la partida se dañó: usar la copia
	if typeof(d) != TYPE_DICTIONARY:
		return null
	var gs = (load("res://scripts/game_state.gd") as GDScript).new()
	gs.from_dict(d)
	return gs


static func _read(path: String):
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	return JSON.parse_string(f.get_as_text())


## Texto corto para el botón Continuar del menú.
static func summary() -> String:
	var gs = load_saved()
	if gs == null:
		return ""
	var n: int = gs.total_sorted()
	var m := int(gs.play_time / 60.0)
	var t := "%d h %02d min" % [m / 60, m % 60] if m >= 60 else "%d min" % m
	return load("res://scripts/i18n.gd").t("%s llaves ordenadas · %s") % [_fmt(n), t]


## Avance de la partida guardada (0 a 1), para la barrita del botón Continuar.
static func progress() -> float:
	var gs = load_saved()
	return 0.0 if gs == null else clampf(float(gs.total_sorted()) / 1000000.0, 0.0, 1.0)


static func _fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	return out
