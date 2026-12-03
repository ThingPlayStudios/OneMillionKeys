extends SceneTree
## Herramienta: dibuja los íconos de logros para Steam (256×256, a color y en gris).
## Necesita ventana (no headless):  Godot --path . --script res://tools/make_ach_icons.gd
## Escribe docs/steam/logros/<id>.png y <id>_gris.png
## Los dibujos salen de scripts/ach_icon.gd (los mismos que se ven dentro del juego).
## Con  -- --sheet=RUTA.png  hace en cambio una hoja con todos (para revisarlos de un vistazo).

const Ach = preload("res://scripts/achievements.gd")
const AchIcon = preload("res://scripts/ach_icon.gd")


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var sheet := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sheet="):
			sheet = a.substr(8)
	if sheet != "":
		await _sheet(sheet)
		quit()
		return
	var out := ProjectSettings.globalize_path("res://docs/steam/logros")
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = Vector2i(256, 256)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var icon: Control = AchIcon.make("primera", 256, false, "square")
	vp.add_child(icon)
	for a in Ach.LIST:
		for gray in [false, true]:
			icon.locked = gray
			icon.id = str(a["id"])
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.save_png(out + ("/%s_gris.png" if gray else "/%s.png") % a["id"])
	print("íconos: ", Ach.LIST.size())
	quit()


func _sheet(path: String) -> void:
	var cols := 8
	var px := 120
	var n: int = Ach.LIST.size()
	var rows := int(ceil(n / float(cols)))
	var vp := SubViewport.new()
	vp.size = Vector2i(cols * (px + 10) + 10, (rows * 2) * (px + 10) + 10)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var bg := ColorRect.new()
	bg.color = Color(0.16, 0.1, 0.12)
	bg.size = vp.size
	vp.add_child(bg)
	if OS.get_cmdline_user_args().has("--ramas"):
		# los dibujitos de las ramas de la libreta, en grande y en chico
		var bs := ["Fundamentos", "Manos", "Carga", "Imanes", "Tableros", "Llaves vivas", "Oficio", "Logros", "Recuerdos", "Números"]
		for i in bs.size():
			for big in [true, false]:
				var sz := px if big else 24
				var ic: Control = AchIcon.branch(bs[i], sz, Color(1.0, 0.95, 0.84))
				ic.position = Vector2(10 + (i % cols) * (px + 10), 10 + (i / cols) * (px + 10) + (0 if big else px - 24))
				if not big:
					ic.position.x += px - 24
				vp.add_child(ic)
	else:
		for i in n:
			for gray in [false, true]:
				var ic: Control = AchIcon.make(str(Ach.LIST[i]["id"]), px, gray)
				var r := i / cols + (rows if gray else 0)
				ic.position = Vector2(10 + (i % cols) * (px + 10), 10 + r * (px + 10))
				vp.add_child(ic)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(path)
