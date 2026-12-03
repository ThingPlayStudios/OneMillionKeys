extends RefCounted
## Idiomas. El juego está escrito en español; para inglés se busca cada texto en
## res://data/en.json (clave = el texto en español tal cual, con sus %s y saltos de línea).
## Si falta una traducción se muestra el español (nunca un texto vacío).
## Los nombres con número romano ("Dedos ágiles IV") se traducen por su base.

const LANGS := ["es", "en"]
const LANG_NAMES := {"es": "Español", "en": "English"}

static var lang := "es"
static var _en: Dictionary = {}


static func t(s: String) -> String:
	if lang == "es" or s == "":
		return s
	if _en.is_empty():
		_load()
	if _en.has(s):
		return _en[s]
	var sp := s.rfind(" ")
	if sp > 0:
		var tail := s.substr(sp + 1)
		var base := s.substr(0, sp)
		if _is_roman(tail) and _en.has(base):
			return String(_en[base]) + " " + tail
	return s


## Entre comillas según el idioma: «así» en español, “like this” en inglés.
static func quote(s: String) -> String:
	return ("“" + s + "”") if lang == "en" else ("«" + s + "»")


## Porcentaje: «80 %» en español, «80%» en inglés.
static func pct(n: String) -> String:
	return n + ("%" if lang == "en" else " %")


static func _is_roman(w: String) -> bool:
	if w.is_empty():
		return false
	for ch in w:
		if not "IVXLC".contains(ch):
			return false
	return true


static func _load() -> void:
	var f := FileAccess.open("res://data/en.json", FileAccess.READ)
	if f == null:
		_en = {"": ""}
		return
	var d = JSON.parse_string(f.get_as_text())
	_en = d if typeof(d) == TYPE_DICTIONARY else {"": ""}


## Para pruebas y capturas: --lang=en en la línea de comandos.
static func from_cmdline() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			lang = a.substr(7)
