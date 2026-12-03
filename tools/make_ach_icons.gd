extends SceneTree
## Herramienta: dibuja los íconos de logros para Steam (256×256, a color y en gris).
## Necesita ventana (no headless):  Godot --path . --script res://tools/make_ach_icons.gd
## Escribe docs/steam/logros/<id>.png y <id>_gris.png

const UI = preload("res://scripts/ui.gd")
const Ach = preload("res://scripts/achievements.gd")


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := ProjectSettings.globalize_path("res://docs/steam/logros")
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = Vector2i(256, 256)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var bg := Panel.new()
	bg.size = Vector2(256, 256)
	var sb := UI.box(Color(0.24, 0.14, 0.3), UI.GOLD, 10, 36, Vector2.ZERO)
	bg.add_theme_stylebox_override("panel", sb)
	vp.add_child(bg)
	var inner := Panel.new()
	inner.position = Vector2(22, 22)
	inner.size = Vector2(212, 212)
	inner.add_theme_stylebox_override("panel", UI.box(Color(0.32, 0.19, 0.38), Color(0, 0, 0, 0), 0, 106, Vector2.ZERO))
	vp.add_child(inner)
	var l := Label.new()
	l.size = Vector2(256, 256)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", UI.display())
	l.add_theme_font_size_override("font_size", 130)
	l.add_theme_color_override("font_color", UI.GOLD)
	l.add_theme_color_override("font_outline_color", Color(0.14, 0.08, 0.12))
	l.add_theme_constant_override("outline_size", 14)
	vp.add_child(l)
	for a in Ach.LIST:
		l.text = str(a["icon"])
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.save_png(out + "/%s.png" % a["id"])
		# versión bloqueada: gris y más oscura
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				var g := (c.r * 0.3 + c.g * 0.59 + c.b * 0.11) * 0.7
				img.set_pixel(x, y, Color(g, g, g, c.a))
		img.save_png(out + "/%s_gris.png" % a["id"])
	print("íconos: ", Ach.LIST.size())
	quit()
