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
