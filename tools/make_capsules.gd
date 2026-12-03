extends SceneTree
## Herramienta: arma las cápsulas de la tienda de Steam con la captura de la montaña y el logo.
## Godot --headless --path . --script res://tools/make_capsules.gd
## Lee docs/steam/01_montana.png y assets/logo.png; escribe docs/steam/capsula_*.png

const SIZES := {
	"capsula_principal": Vector2i(1232, 706),
	"capsula_cabecera": Vector2i(920, 430),
	"capsula_pequena": Vector2i(462, 174),
	"capsula_vertical": Vector2i(748, 896),
	"fondo_biblioteca": Vector2i(3840, 1240),
}


func _init() -> void:
	var bg := Image.load_from_file(ProjectSettings.globalize_path("res://docs/steam/01_montana.png"))
	var logo := Image.load_from_file(ProjectSettings.globalize_path("res://assets/logo.png"))
	if bg == null or logo == null:
		print("faltan imágenes")
		quit()
		return
	bg.convert(Image.FORMAT_RGBA8)
	logo.convert(Image.FORMAT_RGBA8)
	for name in SIZES:
		var sz: Vector2i = SIZES[name]
		var img := _cover(bg, sz)
		_darken_bottom(img)
		if name != "fondo_biblioteca":  # el fondo de biblioteca va sin logo (Steam lo pone aparte)
			var lw := int(sz.x * (0.86 if sz.x < sz.y * 1.5 else 0.62))
			if name == "capsula_pequena":
				lw = int(sz.x * 0.78)
			var lh := int(float(logo.get_height()) * lw / logo.get_width())
			if lh > sz.y * 0.8:
				lh = int(sz.y * 0.8)
				lw = int(float(logo.get_width()) * lh / logo.get_height())
			var l := logo.duplicate() as Image
			l.resize(lw, lh, Image.INTERPOLATE_LANCZOS)
			var pos := Vector2i((sz.x - lw) / 2, int(sz.y * 0.06))
			if sz.y > sz.x:
				pos.y = int(sz.y * 0.08)
			elif name == "capsula_pequena":
				pos.y = (sz.y - lh) / 2
			img.blend_rect(l, Rect2i(Vector2i.ZERO, l.get_size()), pos)
		var out := ProjectSettings.globalize_path("res://docs/steam/%s.png" % name)
		img.save_png(out)
		print("ok ", name, " ", sz)
	quit()


## Recorta y escala para cubrir el tamaño pedido (como "cover" en CSS).
func _cover(src: Image, sz: Vector2i) -> Image:
	var s := maxf(float(sz.x) / src.get_width(), float(sz.y) / src.get_height())
	var w := int(ceil(src.get_width() * s))
	var h := int(ceil(src.get_height() * s))
	var big := src.duplicate() as Image
	big.resize(w, h, Image.INTERPOLATE_LANCZOS)
	# un poco más arriba del centro: la cima de la montaña
	var ox := (w - sz.x) / 2
	var oy := int((h - sz.y) * 0.45)
	return big.get_region(Rect2i(ox, oy, sz.x, sz.y))


## Oscurece un poco arriba (para que el logo se lea) y abajo (viñeta).
func _darken_bottom(img: Image) -> void:
	var h := img.get_height()
	for y in h:
		var t := float(y) / h
		var k := 1.0 - 0.35 * maxf(0.0, 0.35 - t) / 0.35 - 0.3 * maxf(0.0, t - 0.75) / 0.25
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(c.r * k, c.g * k, c.b * k, 1.0))
