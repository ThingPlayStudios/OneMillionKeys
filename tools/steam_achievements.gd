extends SceneTree
## Herramienta: escribe docs/steam/LOGROS.md con los logros para cargarlos en Steamworks.
## Godot --headless --path . --script res://tools/steam_achievements.gd

const T = preload("res://scripts/i18n.gd")
const Ach = preload("res://scripts/achievements.gd")


func _init() -> void:
	var lines := PackedStringArray()
	lines.append("# Logros para Steamworks")
	lines.append("")
	lines.append("Generado con `tools/steam_achievements.gd` desde `scripts/achievements.gd`. El **API name** de Steam es el id.")
	lines.append("Steam pide un ícono de 256×256 por logro (a color y en gris). Hay íconos PROVISIONALES en `logros/` (`tools/make_ach_icons.gd`):")
	lines.append("usan los emojis de la fuente del sistema (en Windows, Segoe UI Emoji de Microsoft), así que **hay que reemplazarlos por dibujos propios antes de publicar**.")
	lines.append("")
	lines.append("| # | API name | Nombre (ES) | Descripción (ES) | Name (EN) | Description (EN) |")
	lines.append("|---|---|---|---|---|---|")
	var i := 1
	for a in Ach.LIST:
		T.lang = "en"
		var en_n := T.t(str(a["name"]))
		var en_d := T.t(str(a["desc"]))
		T.lang = "es"
		lines.append("| %d | `%s` | %s | %s | %s | %s |" % [i, a["id"], a["name"], a["desc"], en_n, en_d])
		i += 1
	var f := FileAccess.open(ProjectSettings.globalize_path("res://docs/steam/LOGROS.md"), FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	print("logros: ", Ach.LIST.size())
	quit()
