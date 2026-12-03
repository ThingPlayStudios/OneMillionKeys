extends SceneTree
## Herramienta: muestra todos los modelos en una grilla y guarda una captura + medidas.
## Godot --path . --script res://tools/gallery.gd -- --dir=kaykit --out=archivo.png

func _init() -> void:
	var dir := "kaykit"
	var out := "user://gallery.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dir="):
			dir = a.substr(6)
		elif a.begins_with("--out="):
			out = a.substr(6)
	var root := Node3D.new()
	get_root().add_child(root)
	var files: Array[String] = []
	for f in DirAccess.get_files_at("res://assets/models/" + dir):
		if f.ends_with(".gltf") or f.ends_with(".glb") or f.ends_with(".obj"):
			files.append(f)
	files.sort()
	var cols := 9
	var cell := 3.0
	var i := 0
	for f in files:
		var res = load("res://assets/models/%s/%s" % [dir, f])
		var node: Node3D
		if res is PackedScene:
			node = (res as PackedScene).instantiate()
		elif res is Mesh:
			var mi := MeshInstance3D.new()
			mi.mesh = res
			node = mi
		else:
			continue
		var x := (i % cols) * cell
		var z := (i / cols) * cell
		node.position = Vector3(x, 0, z)
		root.add_child(node)
		var aabb := _aabb(node)
		print("%s  size=%s  min=%s" % [f, aabb.size.snapped(Vector3.ONE * 0.01), aabb.position.snapped(Vector3.ONE * 0.01)])
		var l := Label3D.new()
		l.text = f.get_basename()
		l.font_size = 48
		l.pixel_size = 0.006
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.position = Vector3(x, -0.3, z + 1.0)
		l.outline_size = 8
		root.add_child(l)
		i += 1
	var rows := ceili(i / float(cols))
	var cam := Camera3D.new()
	root.add_child(cam)
	var center := Vector3((cols - 1) * cell / 2.0, 0, (rows - 1) * cell / 2.0)
	var cpos := center + Vector3(0, rows * cell * 0.9 + 4.0, rows * cell * 0.6 + 5.0)
	cam.transform = Transform3D(Basis.looking_at(center - cpos, Vector3.UP), cpos)
	cam.fov = 60.0
	cam.current = true
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.5, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.25, 0.27, 0.3)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.8)
	root.add_child(env)
	for k in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out)
	quit()


func _aabb(n: Node) -> AABB:
	var out := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false) + ([n] if n is MeshInstance3D else []):
		var mi := c as MeshInstance3D
		var a := mi.get_aabb()
		var xf := (n as Node3D).global_transform.affine_inverse() * mi.global_transform if mi != n else Transform3D.IDENTITY
		a = xf * a
		if first:
			out = a
			first = false
		else:
			out = out.merge(a)
	return out
