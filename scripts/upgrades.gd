extends RefCounted
## Las 300 mejoras (data/mejoras.json) y sus efectos.
## Fórmulas iguales a las de la simulación de balance:
##   manual ∝ agarre · (1 + vel + viaje + imán)
##   automático = auto · (1 + autop)   [llaves/min]
##   pago = (1 + pago) · racha · rareza

const BRANCHES = ["Fundamentos", "Manos", "Carga", "Imanes", "Tableros", "Llaves vivas", "Oficio"]

var nodes: Array = []
var by_id: Dictionary = {}
var by_name: Dictionary = {}
var owned: Dictionary = {}


func load_data() -> void:
	var f := FileAccess.open("res://data/mejoras.json", FileAccess.READ)
	var data: Array = JSON.parse_string(f.get_as_text())
	nodes = data
	for n in nodes:
		n["id"] = int(n["id"])
		n["zona"] = int(n["zona"])
		n["valor"] = float(n["valor"])
		n["costo"] = float(n["costo"])
		by_id[n["id"]] = n
		by_name[n["nombre"]] = n
	_branch_out()


## Convierte las 7 cadenas del JSON en un árbol que se ramifica (lo que pinta la libreta en
## hexágonos):
## - Raíz: «Primer día». De ella sale UNA sola mejora; las ramas brotan de los Fundamentos.
## - Cada familia sigue en orden (Imán de latón I → II → III…).
## - La cabeza de cada familia nueva sale del 2º escalón de la familia anterior: así hay
##   bifurcaciones en vez de una fila larga.
const BRANCH_ANCHOR := {"Manos": 0, "Carga": 1, "Imanes": 2, "Tableros": 3, "Llaves vivas": 5, "Oficio": 7}


func _branch_out() -> void:
	var root: Dictionary = by_id[0]
	var re := RegEx.create_from_string("^(.*) ([IVX]+)$")
	var fund_sorted: Array = []
	for b in BRANCHES:
		var list: Array = in_branch(b).filter(func(n): return n["id"] != 0)
		list.sort_custom(func(a, c): return a["costo"] < c["costo"] if a["costo"] != c["costo"] else a["id"] < c["id"])
		if b == "Fundamentos":
			fund_sorted = list
		var anchor: Dictionary = root
		if BRANCH_ANCHOR.has(b) and not fund_sorted.is_empty():
			anchor = fund_sorted[mini(int(BRANCH_ANCHOR[b]), fund_sorted.size() - 1)]
		var fam_members := {}    # familia -> [nodos en orden]
		var prev_head_fam := ""
		for n in list:
			var nm: String = n["nombre"]
			var m := re.search(nm)
			var fam := m.get_string(1) if m != null else nm
			var members: Array = fam_members.get(fam, [])
			if not members.is_empty():
				n["requiere"] = members[-1]["nombre"]   # sigue su familia
			elif prev_head_fam == "":
				n["requiere"] = anchor["nombre"]        # primera de la rama
			else:
				var pf: Array = fam_members[prev_head_fam]
				n["requiere"] = (pf[1] if pf.size() > 1 else pf[0])["nombre"]   # bifurcación
			if members.is_empty():
				prev_head_fam = fam
			members.append(n)
			fam_members[fam] = members


## Mejoras que salen directo de esta (sus hijas en el árbol).
func children_of(id: int) -> Array:
	var nm: String = by_id[id]["nombre"]
	return nodes.filter(func(n): return n["requiere"] == nm)


func get_node_data(id: int) -> Dictionary:
	return by_id[id]


func is_owned(id: int) -> bool:
	return owned.has(id)


func prereq_ok(n: Dictionary) -> bool:
	var r: String = n["requiere"]
	return r == "" or owned.has(int(by_name[r]["id"]))


func prereq_name(n: Dictionary) -> String:
	return n["requiere"]


func in_branch(b: String) -> Array:
	return nodes.filter(func(n): return n["rama"] == b)


func owned_in_branch(b: String) -> int:
	var c := 0
	for n in in_branch(b):
		if owned.has(n["id"]):
			c += 1
	return c


func stats() -> Dictionary:
	var s := {"grab": 1.0, "vel": 0.0, "trip": 0.0, "mag": 0.0, "auto": 0.0, "autop": 0.0,
		"pay": 0.0, "rare": 0.0, "cmax": 1.0}
	var combo_on := false
	for id in owned:
		var n: Dictionary = by_id[id]
		var t: String = n["tipo"]
		var v: float = n["valor"]
		if t == "combo":
			if not combo_on:
				combo_on = true
				s["cmax"] = 1.5
			s["cmax"] += v
		elif s.has(t):
			s[t] += v
	return s
