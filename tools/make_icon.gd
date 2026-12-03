extends SceneTree
## Herramienta: arma el ícono del juego (una llave dorada sobre un cuadro morado).
## Godot --path . --resolution 512x512 --script res://tools/make_icon.gd -- --out=res://icon.png

const KF = preload("res://scripts/key_factory.gd")


func _init() -> void:
	var out := "res://icon.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	get_root().transparent_bg = true
	var root := Node3D.new()
	get_root().add_child(root)
	var key := MeshInstance3D.new()
	key.mesh = KF.key_mesh()
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.76, 0.26)
	gold.metallic = 0.55
	gold.roughness = 0.3
	gold.rim_enabled = true
	gold.rim = 0.5
	gold.emission_enabled = true
	gold.emission = Color(0.5, 0.32, 0.05)
	gold.emission_energy_multiplier = 0.35
	key.material_override = gold
	root.add_child(key)
	var ab := key.get_aabb()
	key.rotation.y = deg_to_rad(40.0)
	key.position = -(key.basis * ab.get_center())
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(ab.size.x, ab.size.z) * 1.3
	cam.transform = Transform3D(Basis.looking_at(Vector3(0, -1, -0.35), Vector3.FORWARD), Vector3(0, 5, 1.75))
	cam.current = true
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.75, 0.9, 0)
	sun.light_energy = 1.4
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.9, 0.82, 0.7)
	env.environment.ambient_light_energy = 0.6
	root.add_child(env)
	for k in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	var shot := get_root().get_texture().get_image()
	shot.convert(Image.FORMAT_RGBA8)
	var n := 512
	shot.resize(n, n, Image.INTERPOLATE_LANCZOS)
	# Fondo: cuadro redondeado morado oscuro con borde dorado
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rad := 96.0
	var border := 22.0
	for y in n:
		for x in n:
			var dx := maxf(0.0, maxf(rad - x, x - (n - 1 - rad)))
			var dy := maxf(0.0, maxf(rad - y, y - (n - 1 - rad)))
			var d := sqrt(dx * dx + dy * dy) - rad  # <0 adentro
			var edge := -d
			if edge < 0.0:
				continue
			var a := clampf(edge, 0.0, 1.0)
			var c: Color
			if edge < border:
				c = Color(0.98, 0.72, 0.25)
			else:
				var g := float(y) / n
				c = Color(0.22, 0.12, 0.26).lerp(Color(0.1, 0.05, 0.12), g)
			c.a = a
			img.set_pixel(x, y, c)
	img.blend_rect(shot, Rect2i(0, 0, n, n), Vector2i.ZERO)
	img.save_png(out)
	var small := img.duplicate()
	small.resize(256, 256, Image.INTERPOLATE_LANCZOS)
	small.save_png(out.get_basename() + "_256.png")
	quit()
