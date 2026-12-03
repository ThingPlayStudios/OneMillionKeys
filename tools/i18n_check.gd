extends SceneTree
## Herramienta: revisa que todos los textos de datos tengan traducción al inglés.
## Godot --headless --path . --script res://tools/i18n_check.gd

const T = preload("res://scripts/i18n.gd")
const Zones = preload("res://scripts/zones.gd")
const Ach = preload("res://scripts/achievements.gd")
const KF = preload("res://scripts/key_factory.gd")
const Amb = preload("res://scripts/ambience.gd")


func _init() -> void:
	T.lang = "en"
	var missing := []
	var check := func(s: String):
		if s != "" and T.t(s) == s:
			missing.append(s)
	var f := FileAccess.open("res://data/mejoras.json", FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text())
	for n in data:
		check.call(str(n["nombre"]))
		check.call(str(n["efecto"]))
		check.call(str(n["requiere"]))
		check.call(str(n["rama"]))
	for z in Zones.ZONES:
		check.call(str(z["name"]))
	for s in Zones.ZONE_NOTES + Zones.CHEST_NOTES + [Zones.ENDING]:
		check.call(str(s))
	for a in Ach.LIST:
		check.call(str(a["name"]))
		check.call(str(a["desc"]))
	for i in 5:
		check.call(KF.type_name(i))
	for s in Amb.STATIONS:
		check.call(str(s))
	# textos escritos directo en el código: T.t("...")
	var n_code := 0
	var re := RegEx.new()
	re.compile('T\\.t\\("((?:[^"\\\\]|\\\\.)*)"')
	for fn in DirAccess.get_files_at("res://scripts"):
		if not fn.ends_with(".gd"):
			continue
		var src := FileAccess.get_file_as_string("res://scripts/" + fn)
		for m in re.search_all(src):
			var lit := m.get_string(1).c_unescape()
			if "%s" in lit and lit.length() < 4:
				continue
			check.call(lit)
			n_code += 1
	var uniq := {}
	for m in missing:
		uniq[m] = true
	print("textos del código revisados: %d" % n_code)
	print("FALTAN %d traducciones" % uniq.size())
	for m in uniq:
		print("  ", m)
	quit()
