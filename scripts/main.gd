extends Node3D
## El juego: la trastienda de la cerrajería de Don Mateo, 6 naves que por dentro son
## muchísimo más grandes que por fuera.
## Agarras llaves de la montaña, las cuelgas en el tablero de su tipo, compras mejoras
## y las máquinas terminan ordenando el millón.

const KF = preload("res://scripts/key_factory.gd")
const Pile = preload("res://scripts/pile.gd")
const Board = preload("res://scripts/board.gd")
const Player = preload("res://scripts/player.gd")
const Zones = preload("res://scripts/zones.gd")
const Upgrades = preload("res://scripts/upgrades.gd")
const GameState = preload("res://scripts/game_state.gd")
const Sfx = preload("res://scripts/sfx.gd")
const UpgradePanel = preload("res://scripts/upgrade_panel.gd")
const World = preload("res://scripts/world.gd")
const UI = preload("res://scripts/ui.gd")
const Machines = preload("res://scripts/machines.gd")
const Ambience = preload("res://scripts/ambience.gd")
const MenuScript = preload("res://scripts/menu.gd")
const T = preload("res://scripts/i18n.gd")
const OptionsPanel = preload("res://scripts/options_panel.gd")
const Achievements = preload("res://scripts/achievements.gd")
const AchIcon = preload("res://scripts/ach_icon.gd")
const DevMenu = preload("res://scripts/dev_menu.gd")

const COMBO_TIMEOUT := 6.0
const COMBO_FULL := 25.0
## Consejos que aparecen en la pausa (uno al azar).
const TIPS := [
	"Cuelga llaves seguido, sin parar más de 6 segundos, y la racha sube lo que te pagan.",
	"Las llaves verdes son misteriosas: van en cualquier tablero y abren un baúl con un recuerdo.",
	"Cuando suena la campanita, mira el cartel ¡PEDIDO! sobre el tablero: solo cuentan las llaves que cuelgas tú.",
	"Si Candado viene con algo en la boca, haz clic en él: las llaves que trae valen buen dinero.",
	"Haz clic en la radio de Mateo para cambiar de estación. La lluvia y la radio tienen su propio volumen en Opciones.",
	"Las máquinas siguen trabajando mientras no juegas (a media velocidad, hasta 8 horas).",
	"Los Recuerdos se gastan en la rama Oficio de la libreta: son las mejoras más fuertes.",
	"En la libreta, la pestaña Recuerdos guarda todas las notas de Mateo para releerlas.",
	"Mantén presionado el clic sobre la montaña para seguir agarrando sin martillar el mouse.",
	"Con la tecla P sacas una foto de la trastienda sin interfaz.",
	"Mantén Shift para correr: con cada entrega la trastienda queda más grande.",
	"En la libreta, «Comprar lo que alcance» (tecla B) compra lo más barato de la rama de un jalón.",
	"Los pedidos urgentes dan solo un minuto, pero pagan casi el doble.",
	"¿Speedrun? En Opciones puedes prender un cronómetro en pantalla.",
	"En la libreta, Q y E (o LB y RB en el control) cambian de pestaña.",
	"Con el control, X en la libreta compra lo que alcance y la cruceta abajo saca una foto.",
]
const BASE_SPEED := 4.2
const MAX_COSMETIC := 40

var gs: GameState
var up: Upgrades
var st: Dictionary = {}
var pile: Pile                  # la montaña (una sola, crece con cada entrega)
var boards: Dictionary = {}     # tipo de llave -> Board
var world: World
var machines: Machines
var zone_front: Array[float] = []
var zone_back: Array[float] = []
var player: Player
var sfx: Sfx
var panel: UpgradePanel
var dev_menu: DevMenu   # F9: menú de pruebas (se quita al publicar)
var rng := RandomNumberGenerator.new()

var hand: Array[Vector2i] = []  # x = tipo (o MYSTERY), y = zona de origen
var taken: Array[int] = [0, 0, 0, 0, 0, 0]  # llaves fuera de la montaña (mano o en el aire)
var combo := 0
var last_hang := -99.0
var grab_cd := 0.0
var grab_frac := 0.0
var auto_frac := 0.0
var ganzua_t := 0.0  # Ganzúa: abre un baúl pendiente cada 5 minutos
var offline_info := {}
var _thunder: AudioStreamPlayer
var _storm_t := 50.0
var _station := 0
var _gift_t := 150.0
var _step_t := 0.0
var _end_hidden: Array = []
var _rt_down := false
var opts_panel: Control
var overlay_card: Control
var cosmetic := 0
var cosmetic_t := 0.0
var save_t := 0.0
var hud_t := 0.0
var started := false
var paused := false
var ending := false
var selftest := false
var no_save := false


func _ready() -> void:
	rng.randomize()
	UI.install_cursor()
	T.from_cmdline()
	selftest = OS.get_cmdline_user_args().has("--selftest")
	no_save = selftest or OS.get_cmdline_user_args().has("--sim")
	if no_save:
		GameState.save_path = "user://selftest.json"  # nunca toca tu partida
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--savefile=") and OS.is_debug_build():
			GameState.save_path = a.substr(11)  # partida de prueba para capturas
	up = Upgrades.new()
	up.load_data()
	var loaded = null
	if not GameState.start_new and not selftest:
		loaded = GameState.load_saved()
	GameState.start_new = false
	gs = loaded if loaded != null else GameState.new()
	if gs.owned.is_empty():
		gs.owned.append(0)  # "Primer día" es gratis
	for id in gs.owned:
		up.owned[int(id)] = true

	sfx = Sfx.new()
	add_child(sfx)
	_build_world()
	player = Player.new()
	add_child(player)
	_build_hud()
	panel = UpgradePanel.new()
	panel.build(self, up)
	panel.visible = false
	panel.buy_requested.connect(try_buy)
	$Hud.add_child(panel)
	if DevMenu.ENABLED:
		dev_menu = DevMenu.new()
		$Hud.add_child(dev_menu)
		dev_menu.build(self)

	_recalc()
	_sync_world()
	if loaded != null:
		_apply_offline()
	var z0 := gs.unlocked - 1
	player.teleport(_spawn_point(z0 if gs.total_sorted() > 0 else 0))
	var cmd_shot := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			cmd_shot = true
	if cmd_shot:
		no_save = true  # en modo captura no se guarda nada (no pisa tu partida)
	if gs.total_sorted() == 0 and gs.play_time < 1.0 and not selftest and not cmd_shot:
		_play_intro()
	else:
		world.entry_door.rotation.y = deg_to_rad(96.0)
		world.switch_lever.rotation.x = 0.45
		_show_intro()
	_update_hud()
	_handle_cmdline()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not no_save:
		gs.save()
	# Si cambias de ventana, el juego se pausa solo (y guarda)
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and started and not paused and not ending and not in_intro and not selftest and not no_save:
		if panel.visible:
			_toggle_panel()
		_show_pause()
		gs.save()


# ================================================================ reglas

func kpc() -> float:
	return float(st["grab"]) * (1.0 + float(st["mag"]))


func hand_cap() -> int:
	return int(ceil(kpc() * 6.0))


func grab_cooldown() -> float:
	return 0.45 / (1.0 + float(st["vel"]))


func auto_rate() -> float:  # llaves por minuto
	var music := 1.05 if up.is_owned(283) else 1.0  # Caja de música
	return float(st["auto"]) * (1.0 + float(st["autop"])) * music


func combo_mult() -> float:
	var cmax: float = st["cmax"]
	if cmax <= 1.0:
		return 1.0
	return 1.0 + (cmax - 1.0) * minf(1.0, combo / COMBO_FULL)


func pay_base() -> float:
	return (1.0 + float(st["pay"])) * combo_mult()


func rare_chance() -> float:
	return 0.005 * (1.0 + float(st["rare"]))


func rare_ev() -> float:
	return 1.0 + 0.045 * (1.0 + float(st["rare"]))


## Llaves que siguen en la montaña de un millón: todas menos las ordenadas y las que
## andan en la mano o en el aire.
func keys_in_mountain() -> int:
	var out := 0
	for t: int in taken:
		out += t
	return 1000000 - gs.total_sorted() - out


## A dónde vuela una llave que sale de la montaña: a tu mano si acabas de agarrar;
## si no, a las patas de Candado o a un tablero (lo que hacen las máquinas y los ratones).
func _pile_fly_target(from: Vector3) -> Vector3:
	if player != null and is_instance_valid(player) and grab_cd > 0.0:
		return player.global_position + Vector3(0, 1.1, 0) - player.global_transform.basis.z * 0.6
	var gato: Node3D = world.candado if world != null else null
	if gato != null and is_instance_valid(gato) and rng.randf() < 0.2:
		return gato.global_position + Vector3(0, 0.2, 0)
	var sb := stage_boards()
	if sb.is_empty():
		return from + Vector3(0, 2.0, 4.0)
	var b: Node3D = sb[rng.randi() % sb.size()]
	return b.global_position + Vector3(0, 1.3, 0)


func pile_remaining(z: int) -> int:
	return Zones.size(z) - int(gs.sorted_zone[z]) - taken[z]


func unlocked_zones() -> int:
	return gs.unlocked


func _recalc() -> void:
	st = up.stats()
	player.speed = BASE_SPEED * sqrt(1.0 + float(st["trip"]))
	player.set_reach(minf(12.0, 3.2 + 2.0 * float(st["trip"])))
	_refresh_machines()


# ================================================================ mejoras

func node_state(n: Dictionary) -> int:
	var id: int = n["id"]
	if up.is_owned(id):
		return UpgradePanel.OWNED

	if not up.prereq_ok(n):
		return UpgradePanel.REQ
	if n["tipo"] == "goal":
		for z in 5:
			if not gs.zones_done[z]:
				return UpgradePanel.GOAL
	return UpgradePanel.BUY if _can_afford(n) else UpgradePanel.POOR


func _can_afford(n: Dictionary) -> bool:
	if n["moneda"] == "Recuerdos":
		return gs.recuerdos >= int(n["costo"])
	return gs.money >= float(n["costo"])


func cost_text(n: Dictionary) -> String:
	if n["moneda"] == "Recuerdos":
		return "◆ %d " % int(n["costo"]) + T.t("Recuerdo" if int(n["costo"]) == 1 else "Recuerdos")
	return "$" + fmt(int(n["costo"]))


func stats_text() -> String:
	return T.t("A mano: %s llaves por clic · Capacidad %d · Máquinas: %s llaves/min · Pago: $%.2f por llave · Dinero: $%s · Recuerdos: %d") % [
		_fmt_f(kpc()), hand_cap(), fmt(int(auto_rate())), (1.0 + float(st["pay"])) * rare_ev(), fmt(int(gs.money)), gs.recuerdos]


func try_buy(id: int, quiet := false) -> void:
	var n := up.get_node_data(id)
	if node_state(n) != UpgradePanel.BUY:
		sfx.play("error")
		return
	gs.stat_add("buys")
	if n["moneda"] == "Recuerdos":
		gs.recuerdos -= int(n["costo"])
	else:
		gs.money -= float(n["costo"])
	up.owned[id] = true
	gs.owned.append(id)
	_recalc()
	if quiet:
		return
	sfx.play("buy", rng.randf_range(0.95, 1.08))
	_toast(T.t("Compraste: %s") % T.t(n["nombre"]))
	if n["tipo"] == "goal":
		_finish_game()
	if panel.visible:
		panel.refresh()
	_update_hud()


## Lo que se puede comprar ahora en una rama (sin la Puerta del Fondo, que se compra a mano).
func buyable_in(branch: String) -> Array:
	var out := []
	for n in (up.nodes if branch == "" else up.in_branch(branch)):
		if n["tipo"] != "goal" and node_state(n) == UpgradePanel.BUY:
			out.append(n)
	return out


## "Comprar lo que alcance": compra en la rama lo más barato primero hasta que no alcance.
## Comprar una mejora puede abrir la siguiente, así que se vuelve a mirar cada vez.
func buy_all_in(branch: String) -> int:
	var bought := 0
	for i in 300:
		var opts := buyable_in(branch)
		if opts.is_empty():
			break
		opts.sort_custom(func(a, b): return float(a["costo"]) < float(b["costo"]))
		try_buy(int(opts[0]["id"]), true)
		bought += 1
	if bought > 0:
		sfx.play("buy", 0.9)
		sfx.play("chest", 1.2, -8.0)
		_toast(T.t("Compraste %d mejoras") % bought if bought > 1 else T.t("Compraste 1 mejora"))
		if panel.visible:
			panel.refresh()
		_update_hud()
	return bought


# ================================================================ mundo

## Etapa actual (0-5): cada "entrega" de Mateo agranda el cuarto y la montaña.
func stage() -> int:
	return gs.unlocked - 1


func stage_types() -> Array:
	return Zones.types(stage())


## Un solo cuarto. Se arma (o se vuelve a armar) del tamaño de la etapa actual.
func _build_world() -> void:
	if world != null:
		remove_child(world)
		world.queue_free()
	world = World.new()
	add_child(world)
	world.build(stage())
	zone_front = world.zone_front
	zone_back = world.zone_back
	if pile != null:
		remove_child(pile)
		pile.queue_free()
	pile = Pile.new()
	pile.setup(stage(), Zones.size(stage()), stage_types())
	pile.source = keys_in_mountain
	pile.fly_to = _pile_fly_target
	pile.position = Vector3(0, 0, world.pile_z())
	add_child(pile)
	pile.set_active(true)
	if boards.is_empty():
		for t in KF.TYPES.size():
			var b := Board.new()
			b.setup(0, t)
			add_child(b)
			b.filled.connect(_on_board_filled)
			boards[t] = b
	_place_boards()
	_setup_ambience()
	# La lámpara de cada tablero se prende con las demás en la intro
	for b in stage_boards():
		var bl: Dictionary = (b as Board).lamp_info()
		if not bl.is_empty():
			world.lamps.append(bl)
	if machines == null:
		machines = Machines.new()
		add_child(machines)
	machines.setup([pile], [stage_boards()], world, stage())


var _rain: AudioStreamPlayer
var _radio: AudioStreamPlayer3D


## Lluvia sobre el techo (en todo el cuarto) y la radio de Mateo (suena desde su rincón).
func _setup_ambience() -> void:
	if selftest or DisplayServer.get_name() == "headless":
		return
	if _rain == null:
		_rain = AudioStreamPlayer.new()
		_rain.stream = Ambience.rain()
		_rain.volume_db = -17.0
		_rain.bus = AudioServer.get_bus_name(MenuScript.ambience_bus())
		add_child(_rain)
		_rain.play()
		_radio = AudioStreamPlayer3D.new()
		_radio.stream = Ambience.radio()
		_radio.volume_db = -4.0
		_radio.bus = _rain.bus
		_radio.unit_size = 4.0
		_radio.max_distance = 45.0
		_radio.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(_radio)
		_radio.play()
		_thunder = AudioStreamPlayer.new()
		_thunder.stream = Ambience.thunder()
		_thunder.volume_db = -8.0
		_thunder.bus = _rain.bus
		add_child(_thunder)
	_radio.global_position = world.radio_pos


## Tableros a los costados de la montaña, mirando hacia ella. Los tipos que todavía
## no llegaron se guardan lejos (sin colisión en el camino).
func _place_boards() -> void:
	var ts := stage_types()
	var bx := pile.radius + 4.5
	var n_left := int(ceil(ts.size() / 2.0))
	for t in boards:
		var b: Board = boards[t]
		var j := ts.find(t)
		b.visible = j >= 0
		if j < 0:
			b.position = Vector3(0, -200, 0)
			continue
		var left := j < n_left
		var k := j if left else j - n_left
		var n_side := n_left if left else ts.size() - n_left
		var bz := pile.position.z + 2.0 + (k - (n_side - 1) / 2.0) * 4.4
		b.position = Vector3(-bx if left else bx, 0, bz)
		b.rotation.y = PI / 2.0 if left else -PI / 2.0


func stage_boards() -> Array:
	var out := []
	for t in stage_types():
		out.append(boards[t])
	return out


## Lo que compraste de las ramas automáticas aparece en el cobertizo.
func _refresh_machines() -> void:
	if machines == null or OS.get_cmdline_user_args().has("--nomachines"):
		return
	var names := {}
	for id in up.owned:
		names[up.get_node_data(id)["nombre"]] = true
	machines.set_owned_names(names)
	machines.refresh(Machines.count_levels(up), 1)


## Las máquinas trabajan si las tienes y queda algo en la montaña.
func _machines_zone() -> int:
	return 0 if auto_rate() > 0.0 and remaining_total() > 0 else -1


func _spawn_point(_z := 0) -> Vector3:
	return Vector3(0, 0.1, World.FRONT - 3.0)


## Pone el mundo igual que la partida guardada.
func _sync_world() -> void:
	for t in boards:
		(boards[t] as Board).set_count(int(gs.board_counts[0][t]))
	_update_pile()
	pile.set_mystery(not gs.pending_mystery.is_empty())
	if gs.finished and world.final_door != null:
		# la historia ya terminó: la Puerta del Fondo queda abierta y con la luz prendida
		world.final_door.rotation.y = 1.8
		world.final_light.visible = true


## Llaves que quedan en la montaña (de todas las entregas).
func remaining_total() -> int:
	var s := 0
	for z in gs.unlocked:
		s += pile_remaining(z)
	return s


## Entrega de la que se agarra: primero la más vieja.
func _grab_zone() -> int:
	for z in gs.unlocked:
		if pile_remaining(z) > 0:
			return z
	return -1


var growing := false


func _update_pile(_z := 0) -> void:
	if growing or pile == null:
		return
	pile.set_fraction(clampf(float(remaining_total()) / Zones.size(stage()), 0.0, 1.0))


## Llega otra entrega: el cuarto se agranda, la montaña crece con una lluvia de llaves
## y aparecen los tableros de los tipos nuevos.
func _new_delivery(animate: bool) -> void:
	var old_rem := remaining_total() - Zones.size(stage())
	if not animate:
		_rebuild_stage()
		return
	growing = true
	player.frozen = true
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var fade := ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.add_child(cc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	cc.add_child(v)
	# camioncito dibujado con el número de la entrega, que entra rodando
	var truck := AchIcon.make("camion", 150, false, "disc")
	truck.set("text", str(stage() + 1))
	truck.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(truck)
	var t0 := UI.label(T.t("ENTREGA %d DE 6") % (stage() + 1), 16, Color(1, 0.8, 0.4), UI.display(), 4)
	t0.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t0)
	var t1 := UI.label(T.t("LLEGÓ OTRA ENTREGA"), 26, UI.CREAM, UI.display(), 6)
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t1)
	var t2 := UI.label(T.t(Zones.zone_name(stage())).to_upper(), 54, UI.GOLD, UI.display(), 10)
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t2)
	var t3 := UI.label(T.t("+%s llaves") % fmt(Zones.size(stage())), 22, UI.CREAM, UI.numbers(), 6)
	t3.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t3)
	v.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.6)
	tw.tween_callback(func():
		truck.pivot_offset = truck.size * 0.5
		truck.rotation = deg_to_rad(-8.0)
		var tt := create_tween()
		tt.tween_property(truck, "rotation", deg_to_rad(3.0), 0.25).set_trans(Tween.TRANS_SINE)
		tt.tween_property(truck, "rotation", 0.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		sfx.play("door", 1.3, -6.0))
	tw.tween_property(v, "modulate:a", 1.0, 0.3)
	var target := clampf(float(remaining_total()) / Zones.size(stage()), 0.0, 1.0)
	tw.tween_callback(func():
		_rebuild_stage()
		# La montaña ya tiene todas sus llaves; empieza "chiquita" (escalada) y crece.
		var f0 := maxf(0.02, clampf(float(old_rem) / Zones.size(stage()), 0.0, 1.0))
		pile.set_fraction(target)
		var s0 := pile.shape_at(f0)
		var s1 := pile.shape_at(target)
		pile.scale = Vector3(s0.x / s1.x, maxf(0.05, s0.y / s1.y), s0.x / s1.x)
		player.teleport(_spawn_point())
		player.set_look(Vector2(0, 0.22)))
	tw.tween_interval(1.6)
	tw.tween_property(v, "modulate:a", 0.0, 0.3)
	tw.tween_property(fade, "color:a", 0.0, 0.7)
	tw.tween_callback(func():
		player.frozen = false
		sfx.play("chest", 0.8)
		_key_rain(3.6))
	tw.tween_method(func(k: float): pile.scale = pile.scale.lerp(Vector3.ONE, k), 0.0, 1.0, 3.6)
	tw.tween_callback(func():
		pile.scale = Vector3.ONE
		growing = false
		_update_pile()
		layer.queue_free())


func _rebuild_stage() -> void:
	_build_world()
	world.entry_door.rotation.y = deg_to_rad(96.0)
	world.switch_lever.rotation.x = 0.45
	_sync_world()
	_refresh_machines()
	_refresh_hand()


## Lluvia de llaves desde la escotilla del techo sobre la montaña.
func _key_rain(secs: float) -> void:
	var top := World.peak(Zones.width(stage())) - 0.5
	var n := 140
	for i in n:
		var mi := MeshInstance3D.new()
		mi.mesh = KF.key_mesh()
		mi.material_override = KF.solid_material(stage_types()[rng.randi() % stage_types().size()])
		mi.scale = Vector3.ONE * 2.2
		add_child(mi)
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * pile.radius * 0.35
		mi.global_position = pile.global_position + Vector3(cos(a) * r, top, sin(a) * r)
		mi.visible = false
		var land := pile.global_position + Vector3(cos(a) * r, pile.height * 0.75, sin(a) * r)
		var t := create_tween()
		t.tween_interval(secs * float(i) / n)
		t.tween_callback(mi.show)
		t.tween_property(mi, "global_position", land, rng.randf_range(0.6, 0.9)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(mi, "rotation", Vector3(rng.randf() * 9.0, rng.randf() * 9.0, rng.randf() * 9.0), 0.8)
		t.tween_callback(mi.queue_free)
		if i % 9 == 0:
			t.tween_callback(sfx.play.bind("clink", rng.randf_range(0.7, 1.3), -8.0, 0.05))


# ================================================================ HUD

var hud: CanvasLayer
var counter_label: Label
var zone_label: Label
var zone_bar: ProgressBar
var money_pill: PanelContainer
var rec_pill: PanelContainer
var combo_pill: PanelContainer
var goal_pill: PanelContainer
var timer_pill: PanelContainer  # cronómetro (Opciones)
var fps_pill: PanelContainer  # FPS (Opciones)
var _fps_log := OS.get_cmdline_user_args().has("--fpslog")  # mide rendimiento en pruebas
var _fps_t := 0.0
var auto_pill: PanelContainer
var hint_pill: PanelContainer
var saved_lbl: Label
var _saved_tw: Tween
var toast_pill: PanelContainer
var cap_pill: PanelContainer
var pick := -1                   # un solo color: tipo que se agarra (-1 = todos)
var pick_pills: Dictionary = {}  # tipo -> pill «SOLO …»
var chips: Dictionary = {}
var cross: Panel
var note_card: PanelContainer
var order_card: PanelContainer
var order_body: Label
var order_time: Label
var order_tag: Label
var order_prog: Label
var order_bar: ProgressBar
var note_title: Label
var note_label: Label
var overlay: ColorRect
var overlay_title: Label
var overlay_label: Label
var overlay_hint: Label
var pause_row: HBoxContainer
var end_row: HBoxContainer
var _toast_tween: Tween
var _note_tween: Tween

const PILL_BG := Color(0.11, 0.07, 0.10, 0.86)


func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.name = "Hud"
	add_child(hud)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UI.theme()
	hud.add_child(root)

	# --- Contador grande arriba al centro
	var top := CenterContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_top = 10
	top.offset_bottom = 150
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", UI.shadowed(UI.box(PILL_BG, Color(1, 0.8, 0.3, 0.7), 3, 18, Vector2(26, 6)), 8, Vector2(0, 5)))
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(plate)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(tv)
	counter_label = UI.label("1,000,000", 60, UI.GOLD, UI.numbers(), 10)
	counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(counter_label)
	var cap := UI.label(T.t("LLAVES POR ORDENAR"), 15, UI.CREAM, UI.display())
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(cap)
	zone_bar = ProgressBar.new()
	zone_bar.show_percentage = false
	zone_bar.custom_minimum_size = Vector2(440, 12)
	zone_bar.add_theme_stylebox_override("background", UI.box(Color(0, 0, 0, 0.55), Color(0, 0, 0, 0), 0, 6, Vector2.ZERO))
	zone_bar.add_theme_stylebox_override("fill", UI.box(UI.GOLD, Color(0, 0, 0, 0), 0, 6, Vector2.ZERO))
	zone_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar_wrap := MarginContainer.new()
	bar_wrap.add_theme_constant_override("margin_top", 6)
	bar_wrap.add_child(zone_bar)
	tv.add_child(bar_wrap)
	zone_label = UI.label("", 15, Color(1, 0.92, 0.78), UI.body())
	zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(zone_label)

	# --- Dinero, recuerdos, racha, máquinas (arriba a la izquierda)
	var left := VBoxContainer.new()
	left.position = Vector2(20, 18)
	left.add_theme_constant_override("separation", 8)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(left)
	money_pill = UI.pill("$ 0", 30, UI.MONEY, PILL_BG, UI.numbers())
	rec_pill = UI.pill("◆ 0", 19, UI.TEAL, PILL_BG)
	combo_pill = UI.pill("", 18, Color(1.0, 0.72, 0.3), PILL_BG)
	auto_pill = UI.pill("", 16, Color(0.75, 0.85, 1.0), PILL_BG)
	goal_pill = UI.pill("", 16, UI.CREAM, Color(0.2, 0.13, 0.1, 0.9))
	timer_pill = UI.pill("", 16, UI.CREAM, PILL_BG)
	timer_pill.visible = false
	fps_pill = UI.pill("", 14, UI.CREAM, PILL_BG)
	fps_pill.visible = false
	for p in [money_pill, rec_pill, combo_pill, auto_pill, goal_pill, timer_pill, fps_pill]:
		p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		left.add_child(p)

	# --- Mira
	cross = Panel.new()
	var cs := UI.box(Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.9), 2, 8, Vector2.ZERO)
	cross.add_theme_stylebox_override("panel", cs)
	cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cross.offset_left = -7
	cross.offset_top = -7
	cross.offset_right = 7
	cross.offset_bottom = 7
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cross)

	# --- Abajo: indicación + llaves en la mano
	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -132
	bottom.offset_bottom = -22
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 10)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)
	hint_pill = UI.pill("", 20, UI.CREAM, PILL_BG)
	hint_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bottom.add_child(hint_pill)
	var hand_row := HBoxContainer.new()
	hand_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hand_row.add_theme_constant_override("separation", 8)
	hand_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(hand_row)
	for t in [0, 1, 2, 3, 4, KF.MYSTERY]:
		var c := UI.pill("", 18, UI.INK, KF.type_color(t))
		c.visible = false
		hand_row.add_child(c)
		chips[t] = c
	cap_pill = UI.pill("", 18, UI.CREAM, PILL_BG)
	hand_row.add_child(cap_pill)
	for t in KF.TYPES.size():
		var pp := UI.pill("", 18, UI.INK, KF.type_color(t).lightened(0.15))
		pp.visible = false
		hand_row.add_child(pp)
		pick_pills[t] = pp

	var help := UI.label(T.t("TAB libreta   ·   ESC pausa"), 14, Color(1, 1, 1, 0.7), UI.display(), 4)
	_help_lbl = help
	_refresh_help()
	Input.joy_connection_changed.connect(func(_d, _c): _refresh_help())
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	help.offset_left = -440
	help.offset_top = -34
	help.offset_right = -20
	help.offset_bottom = -12
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(help)
	# aviso discreto de autoguardado, encima de la ayuda
	saved_lbl = UI.label(T.t("Partida guardada"), 13, Color(1, 0.93, 0.75), UI.display(), 4)
	saved_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	saved_lbl.offset_left = -440
	saved_lbl.offset_top = -58
	saved_lbl.offset_right = -20
	saved_lbl.offset_bottom = -36
	saved_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	saved_lbl.modulate.a = 0.0
	root.add_child(saved_lbl)

	# --- Avisos
	var tc := CenterContainer.new()
	tc.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	tc.offset_top = 168
	tc.offset_bottom = 220
	tc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tc)
	toast_pill = UI.pill("", 22, UI.INK, UI.GOLD)
	toast_pill.modulate.a = 0.0
	tc.add_child(toast_pill)

	# --- Pedido de un vecino: papelito arriba a la derecha
	order_card = PanelContainer.new()
	order_card.add_theme_stylebox_override("panel", UI.shadowed(UI.box(UI.PAPER, UI.INK, 3, 6, Vector2(16, 10)), 8, Vector2(2, 5)))
	order_card.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	order_card.offset_left = -300
	order_card.offset_right = -22
	order_card.offset_top = 20
	order_card.rotation = deg_to_rad(-1.2)
	order_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	order_card.visible = false
	root.add_child(order_card)
	var obox := VBoxContainer.new()
	obox.add_theme_constant_override("separation", 2)
	order_card.add_child(obox)
	var oh := HBoxContainer.new()
	obox.add_child(oh)
	order_tag = UI.label(T.t("PEDIDO"), 15, Color(0.62, 0.16, 0.12), UI.display())
	order_tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	oh.add_child(order_tag)
	order_time = UI.label("", 15, Color(0.62, 0.16, 0.12), UI.display())
	oh.add_child(order_time)
	order_body = UI.label("", 17, Color(0.2, 0.15, 0.08), UI.body())
	order_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	order_body.custom_minimum_size.x = 246
	obox.add_child(order_body)
	order_bar = ProgressBar.new()
	order_bar.show_percentage = false
	order_bar.custom_minimum_size = Vector2(246, 12)
	order_bar.add_theme_stylebox_override("background", UI.box(Color(0.85, 0.78, 0.62), UI.INK, 2, 6, Vector2.ZERO))
	order_bar.add_theme_stylebox_override("fill", UI.box(UI.GOLD, UI.INK, 2, 6, Vector2.ZERO))
	obox.add_child(order_bar)
	order_prog = UI.label("", 15, Color(0.2, 0.15, 0.08), UI.display())
	obox.add_child(order_prog)

	# --- Nota de Mateo / baúl: papel arriba a la derecha (no bloquea)
	note_card = PanelContainer.new()
	note_card.add_theme_stylebox_override("panel", UI.shadowed(UI.box(UI.PAPER, UI.INK, 3, 6, Vector2(20, 14)), 10, Vector2(3, 6)))
	note_card.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	note_card.offset_left = -470
	note_card.offset_right = -22
	note_card.offset_top = 160  # debajo del contador grande
	note_card.rotation = deg_to_rad(1.5)
	note_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_card.modulate.a = 0.0
	root.add_child(note_card)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 8)
	note_card.add_child(nv)
	note_title = UI.label("", 16, Color(0.62, 0.16, 0.12), UI.display())
	nv.add_child(note_title)
	note_label = UI.label("", 18, Color(0.2, 0.15, 0.08), UI.body())
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_label.custom_minimum_size.x = 405
	nv.add_child(note_label)

	# --- Pantalla de inicio / pausa / final
	overlay = ColorRect.new()
	overlay.color = Color(0.04, 0.03, 0.05, 0.78)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(overlay)
	var oc := CenterContainer.new()
	oc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	oc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(oc)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.shadowed(UI.box(UI.PAPER, UI.INK, 4, 14, Vector2(40, 28)), 14, Vector2(0, 8)))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.rotation = deg_to_rad(-0.6)
	oc.add_child(card)
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 14)
	card.add_child(ov)
	overlay_title = UI.label("", 34, UI.INK, UI.display())
	overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ov.add_child(overlay_title)
	overlay_label = UI.label("", 19, Color(0.22, 0.16, 0.1), UI.body())
	overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	overlay_label.custom_minimum_size.x = 700
	ov.add_child(overlay_label)
	_build_pause_box(ov)
	overlay_hint = UI.label("", 20, Color(0.75, 0.38, 0.12), UI.display())
	overlay_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ov.add_child(overlay_hint)
	# Botones de la pausa (también se puede usar el teclado o el control)
	pause_row = HBoxContainer.new()
	pause_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pause_row.add_theme_constant_override("separation", 10)
	pause_row.visible = false
	ov.add_child(pause_row)
	_pause_btn(T.t("SEGUIR"), _primary)
	_pause_btn(T.t("OPCIONES"), _toggle_options)
	_photos_btn = _pause_btn(T.t("FOTOS"), _open_photos)
	_photos_btn.tooltip_text = T.t("Abre la carpeta donde se guardan tus fotos (tecla P)")
	_pause_btn(T.t("MENÚ PRINCIPAL"), _back_to_menu)
	_pause_btn(T.t("SALIR DEL JUEGO"), _quit_game)
	end_row = HBoxContainer.new()
	end_row.alignment = BoxContainer.ALIGNMENT_CENTER
	end_row.add_theme_constant_override("separation", 10)
	end_row.visible = false
	ov.add_child(end_row)
	_pause_btn(T.t("SEGUIR EN LA TRASTIENDA"), _keep_playing, end_row)
	_pause_btn(T.t("MENÚ PRINCIPAL"), _back_to_menu, end_row)
	overlay_card = card
	opts_panel = OptionsPanel.new()
	opts_panel.allow_lang = false
	opts_panel.footer = T.t("O o ESC: VOLVER A LA PAUSA")
	opts_panel.visible = false
	root.add_child(opts_panel)


var pause_box: VBoxContainer
var _photos_btn: Button
var _pause_bar: ProgressBar
var _pause_prog: Label
var _pause_chips: Array = []
var _pause_tip: Label
var _pause_keys: Label


## Contenido de la pausa: avance hacia el millón, fichas con los datos, un consejo y los controles.
func _build_pause_box(parent: Control) -> void:
	pause_box = VBoxContainer.new()
	pause_box.add_theme_constant_override("separation", 12)
	pause_box.visible = false
	parent.add_child(pause_box)
	var prow := VBoxContainer.new()
	prow.add_theme_constant_override("separation", 4)
	pause_box.add_child(prow)
	_pause_prog = UI.label("", 17, Color(0.3, 0.2, 0.12), UI.display())
	_pause_prog.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prow.add_child(_pause_prog)
	_pause_bar = ProgressBar.new()
	_pause_bar.show_percentage = false
	_pause_bar.custom_minimum_size = Vector2(640, 16)
	_pause_bar.max_value = 1.0
	_pause_bar.step = 0.0
	_pause_bar.add_theme_stylebox_override("background", UI.box(Color(0.85, 0.78, 0.62), UI.INK, 2, 8, Vector2.ZERO))
	_pause_bar.add_theme_stylebox_override("fill", UI.box(UI.GOLD, UI.INK, 2, 8, Vector2.ZERO))
	_pause_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	prow.add_child(_pause_bar)
	var chips_row := HBoxContainer.new()
	chips_row.alignment = BoxContainer.ALIGNMENT_CENTER
	chips_row.add_theme_constant_override("separation", 10)
	pause_box.add_child(chips_row)
	for col in [UI.GOLD, UI.TEAL, Color(0.75, 0.85, 1.0), UI.MONEY]:
		var p := UI.pill("", 17, col, Color(0.2, 0.13, 0.12))
		chips_row.add_child(p)
		_pause_chips.append(p)
	var tip := PanelContainer.new()
	tip.add_theme_stylebox_override("panel", UI.box(Color(1.0, 0.9, 0.62), Color(0.75, 0.55, 0.25), 2, 10, Vector2(18, 10)))
	tip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pause_box.add_child(tip)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 2)
	tip.add_child(tv)
	tv.add_child(UI.label(T.t("CONSEJO"), 14, Color(0.62, 0.16, 0.12), UI.display()))
	_pause_tip = UI.label("", 17, Color(0.22, 0.16, 0.1), UI.body())
	_pause_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pause_tip.custom_minimum_size.x = 600
	tv.add_child(_pause_tip)
	# Fila de teclas dibujadas (bienvenida y pausa)
	keys_row = HFlowContainer.new()
	keys_row.alignment = FlowContainer.ALIGNMENT_CENTER
	keys_row.add_theme_constant_override("h_separation", 14)
	keys_row.add_theme_constant_override("v_separation", 8)
	keys_row.custom_minimum_size.x = 780
	keys_row.visible = false
	parent.add_child(keys_row)
	_pause_keys = UI.label("", 14, Color(0.5, 0.38, 0.26), UI.body())
	_pause_keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_keys.visible = false
	parent.add_child(_pause_keys)


var keys_row: HFlowContainer


## Llena la fila de teclas: [WASD] moverse  [Click] agarrar...  (o los botones del control).
func _fill_keys_row() -> void:
	for c in keys_row.get_children():
		c.queue_free()
	var rows := [["L", "moverse"], ["L3", "correr"], ["A", "agarrar / colgar"], ["Y", "libreta"], ["Start", "pausa"], ["Cruceta abajo", "foto"]] if _pad() else \
		[["WASD", "moverse"], ["Shift", "correr"], ["Click", "agarrar / colgar"], ["Tab", "libreta"], ["Esc", "pausa"], ["P", "foto"]]
	for r in rows:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		var cap := PanelContainer.new()
		var sb := UI.box(Color(1.0, 0.99, 0.94), UI.INK, 2, 6, Vector2(8, 1))
		sb.border_width_bottom = 5
		sb.content_margin_bottom = 5
		cap.add_theme_stylebox_override("panel", sb)
		cap.add_child(UI.label(T.t(str(r[0])), 15, UI.INK, UI.display()))
		h.add_child(cap)
		var l := UI.label(T.t(str(r[1])), 16, Color(0.3, 0.22, 0.14), UI.body())
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(l)
		keys_row.add_child(h)


func _pause_btn(text: String, cb: Callable, row: HBoxContainer = null) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UI.display())
	b.add_theme_font_size_override("font_size", 18)
	var sb := UI.box(Color(0.62, 0.38, 0.2), UI.INK, 3, 10, Vector2(16, 8))
	var hv := UI.box(UI.GOLD, UI.INK, 3, 10, Vector2(16, 8))
	b.add_theme_stylebox_override("normal", sb)
	for st in ["hover", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(st, hv)
	b.add_theme_color_override("font_color", Color(1, 0.95, 0.82))
	for k in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, UI.INK)
	b.mouse_entered.connect(func(): sfx.play("clink", randf_range(0.95, 1.1), -12.0))
	b.pressed.connect(cb)
	(row if row else pause_row).add_child(b)
	return b


func _quit_game() -> void:
	if not no_save:
		gs.save()
	get_tree().quit()


func _overlay(title: String, body: String, hint: String) -> void:
	overlay.visible = true
	pause_row.visible = false
	end_row.visible = false
	pause_box.visible = false
	keys_row.visible = false
	_pause_keys.visible = false
	overlay_title.text = title
	overlay_label.text = body
	overlay_label.visible = body != ""
	overlay_hint.text = hint
	overlay_hint.visible = hint != ""


func _show_intro() -> void:
	var body := ""
	if gs.total_sorted() == 0:
		body = T.quote(T.t(Zones.ZONE_NOTES[0])) + "\n—M.\n\n"
	else:
		body = T.t("Bienvenido de vuelta. Quedan %s llaves.\n\n") % fmt(Zones.TOTAL - gs.total_sorted())
		if not offline_info.is_empty():
			body = T.t("Mientras no estabas (%s), las máquinas de Mateo\nordenaron %s llaves y te dejaron $%s en la caja.\n\n") % [
				_fmt_time(offline_info["away"]), fmt(offline_info["keys"]), fmt(int(offline_info["money"]))] + body
	_overlay(T.t("LA TRASTIENDA"), body.strip_edges(), T.t("PRESIONA A PARA EMPEZAR" if _pad() else "HAZ CLICK PARA EMPEZAR"))
	_fill_keys_row()
	keys_row.visible = true


func _show_pause() -> void:
	paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var done := gs.total_sorted()
	_overlay(T.t("PAUSA"), "", T.t("A: SEGUIR  ·  X: OPCIONES  ·  SELECT: MENÚ") if _pad() else "")
	pause_box.visible = true
	var pct := done / 10000.0
	_pause_prog.text = T.t("%s de 1,000,000 llaves ordenadas") % fmt(done) + "  ·  " + T.pct("%.1f" % pct if pct >= 1.0 else "%.2f" % pct)
	_pause_bar.value = maxf(done / 1000000.0, 0.008)
	_set_pill(_pause_chips[0], T.t("%d DE 5 TABLEROS") % stage_boards().size())
	_set_pill(_pause_chips[1], "◆ " + T.t("%d RECUERDOS") % gs.recuerdos)
	_set_pill(_pause_chips[2], _fmt_time(gs.play_time).to_upper())
	_set_pill(_pause_chips[3], "$ " + fmt(int(gs.money)))
	# con control, sin los consejos que hablan de teclas o del mouse
	var tips: Array = TIPS.filter(func(s: String): return not (s.contains("clic") or s.contains("Shift") or s.contains("tecla") or s.contains("mouse"))) if _pad() else TIPS.filter(func(s: String): return not s.begins_with("Con el control"))
	_pause_tip.text = T.t(tips[rng.randi() % tips.size()])
	_pause_keys.text = T.t("Tu partida se guarda sola cada 10 segundos.")
	_pause_keys.visible = true
	_photos_btn.visible = gs.stat("photos") > 0
	_fill_keys_row()
	keys_row.visible = true
	pause_row.visible = true


func _finish_game() -> void:
	ending = true
	gs.finished = true
	for id in Achievements.check(self):
		_ach_queue.append(id)
	if not _ach_queue.is_empty() and not _ach_showing:
		_show_achievement(_ach_queue.pop_front())
	if not no_save:
		gs.save()
	if panel.visible:
		_toggle_panel()
	await _ending_walk()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	sfx.play("chest")
	_overlay(T.t("LA PUERTA DEL FONDO"), T.t(Zones.ENDING) + T.t("\n\nTiempo de juego: %s  ·  Logros: %d/%d") % [
		_clock(gs.play_time) if GameState.show_timer else _fmt_time(gs.play_time), gs.achievements.size(), Achievements.LIST.size()] + T.t("\nPedidos entregados: %d  ·  Regalos de Candado: %d  ·  Baúles abiertos: %d") % [
		gs.stat("orders"), gs.stat("gifts"), gs.chest_note_idx] + T.t("\nCaricias a Candado: %d") % gs.stat("pets"), T.t("A: SEGUIR EN LA TRASTIENDA  ·  SELECT: VOLVER AL MENÚ") if _pad() else "")
	end_row.visible = true


## Cinemática final: la puerta se abre sola, se prende la luz del cuartito y entras despacio.
func _ending_walk() -> void:
	if world.final_door == null or selftest:
		return
	var zb: float = world.zone_back[0]
	player.frozen = true
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	hud.visible = false
	player.teleport(Vector3(0, 0.1, zb + 5.5))
	player.set_look(Vector2(0, 0.08))
	await get_tree().create_timer(1.2).timeout
	sfx.play("creak", 0.8)
	world.final_light.visible = true
	var tw := create_tween()
	tw.tween_property(world.final_door, "rotation:y", 1.8, 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(player, "global_position", Vector3(0, 0.1, zb - 2.4), 4.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_method(player.set_look, Vector2(0, 0.08), Vector2(0, -0.32), 4.5).set_trans(Tween.TRANS_SINE)
	await tw.finished
	await get_tree().create_timer(2.5).timeout
	# al final solo queda la tarjeta: nada de contadores encima del cuartito
	_end_hidden.clear()
	for c in overlay.get_parent().get_children():
		if c is CanvasItem and c != overlay and c.visible:
			c.visible = false
			_end_hidden.append(c)
	hud.visible = true


## Después del final se puede seguir: terminar las llaves que faltan y los logros.
func _keep_playing() -> void:
	ending = false
	paused = false
	overlay.visible = false
	for c in _end_hidden:
		if is_instance_valid(c):
			c.visible = true
	_end_hidden.clear()
	player.frozen = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_toast(T.t("La trastienda sigue aquí. Quedan %s llaves.") % fmt(Zones.TOTAL - gs.total_sorted()))


func _note(text: String, sign_mateo := true, title := "NOTA DE MATEO", hold := 9.0) -> void:
	note_title.text = T.t(title)
	note_label.text = T.t(text) + ("\n—M." if sign_mateo else "")
	sfx.play("note")
	if _note_tween:
		_note_tween.kill()
	note_card.modulate.a = 0.0
	_note_tween = create_tween()
	_note_tween.tween_property(note_card, "modulate:a", 1.0, 0.3)
	_note_tween.tween_interval(hold)
	_note_tween.tween_property(note_card, "modulate:a", 0.0, 0.8)


func fmt(n: int) -> String:
	return GameState._fmt(n)


func _fmt_f(v: float) -> String:
	return str(int(v)) if absf(v - roundf(v)) < 0.05 else "%.1f" % v


func _fmt_time(t: float) -> String:
	var m := int(t / 60.0)
	return "%d h %02d min" % [int(m / 60), m % 60] if m >= 60 else "%d min" % m


## Tiempo jugado como cronómetro: 1:02:03.4
static func _clock(s: float) -> String:
	var h := int(s / 3600.0)
	var m := int(s / 60.0) % 60
	var sec := fmod(s, 60.0)
	return ("%d:%02d:%04.1f" % [h, m, sec]) if h > 0 else ("%d:%04.1f" % [m, sec])


func _set_pill(p: PanelContainer, text: String) -> void:
	UI.pill_label(p).text = text
	p.visible = text != ""


func _update_hud() -> void:
	var total := gs.total_sorted()
	counter_label.text = fmt(Zones.TOTAL - total)
	# ya no hay entregas: la barra va hacia la siguiente nota de Mateo (fin de cada tramo)
	var z := _tramo()
	var a := 0
	for i in z:
		a += Zones.size(i)
	var need := a + Zones.size(z) - total
	zone_bar.value = clampf(100.0 * float(total - a) / Zones.size(z), 0.0, 100.0)
	zone_label.text = T.t("La trastienda de Don Mateo") + ((T.t("   ·   siguiente nota en %s") % fmt(need)) if need > 0 and z < 5 else "")
	var mtxt := "$ " + fmt(int(gs.money))
	var ar := auto_rate()
	if ar > 0.0:
		mtxt += "   +$%s/min" % fmt(int(ar * (1.0 + float(st["pay"])) * rare_ev()))
	_set_pill(money_pill, mtxt)
	_set_pill(rec_pill, "◆ %d " % gs.recuerdos + T.t("RECUERDO" if gs.recuerdos == 1 else "RECUERDOS"))
	var cm := combo_mult()
	_set_pill(combo_pill, (T.t("RACHA x%d  +%d %%") % [combo, int((cm - 1.0) * 100.0)]) if combo > 1 and cm > 1.0 else "")
	_set_pill(auto_pill, (T.t("MÁQUINAS +%s/min") % fmt(int(auto_rate()))) if auto_rate() > 0 else "")
	_set_pill(goal_pill, _goal_text())
	var counts := {}
	for k in hand:
		counts[k.x] = int(counts.get(k.x, 0)) + 1
	for t in chips:
		var n := int(counts.get(t, 0))
		_set_pill(chips[t], ("%d %s" % [n, T.t(KF.type_name(t)).to_upper()]) if n > 0 else "")
	if hand.is_empty():
		_set_pill(cap_pill, T.t("MANOS VACÍAS · CABEN %d") % hand_cap())
	else:
		_set_pill(cap_pill, "%d / %d" % [hand.size(), hand_cap()])


## Tramo del millón en el que vas (el primero que no está terminado).
func _tramo() -> int:
	for z in 6:
		if not gs.zones_done[z]:
			return z
	return 5


## Objetivo guía: primero enseña lo básico, después muestra el siguiente logro.
func _goal_text() -> String:
	var total := gs.total_sorted()
	if total == 0 and hand.is_empty():
		return T.t("► Haz click en la montaña para agarrar llaves")
	if total == 0:
		return T.t("► Cuélgalas en el tablero de su color")
	if total < 30:
		return T.t("► Cuelga 30 llaves  (%d/30)") % total
	if gs.stat("buys") == 0 and up.owned.size() < 3:
		return T.t("► Abre la libreta (Tab) y compra una mejora")
	for a in Achievements.LIST:
		if not gs.achievements.has(a["id"]) and a["id"] not in ["error", "radio", "hora", "rico"]:
			return T.t("META · %s: %s") % [T.t(a["name"]), T.t(a["desc"])]
	return ""


func _set_hint(text: String, col := Color.WHITE) -> void:
	# con control conectado, «CLICK · …» se lee «A · …»
	if text.begins_with("CLICK") and _pad():
		text = "A" + text.substr(5)
	_set_pill(hint_pill, text)
	cross.modulate = col


## Parpadeo discreto de "Partida guardada" abajo a la derecha.
func _flash_saved() -> void:
	if saved_lbl == null:
		return
	if _saved_tw:
		_saved_tw.kill()
	_saved_tw = create_tween()
	_saved_tw.tween_property(saved_lbl, "modulate:a", 0.75, 0.3)
	_saved_tw.tween_interval(1.0)
	_saved_tw.tween_property(saved_lbl, "modulate:a", 0.0, 0.6)


func _toast(text: String, hold := 1.5) -> void:
	var l := UI.pill_label(toast_pill)
	l.text = text
	# Que nunca llegue a las esquinas (el papelito del pedido vive arriba a la derecha):
	# si no cabe en una línea, se parte en dos dentro del ancho libre del centro.
	var maxw := maxf(420.0, get_viewport().get_visible_rect().size.x - 2.0 * 340.0)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.custom_minimum_size.x = 0.0
	var w := l.get_minimum_size().x   # ancho real del texto en una línea
	if w > maxw:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size.x = maxw
	else:
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.custom_minimum_size.x = 0.0
	toast_pill.reset_size()
	if _toast_tween:
		_toast_tween.kill()
	toast_pill.modulate.a = 1.0
	toast_pill.scale = Vector2(1.08, 1.08)
	toast_pill.pivot_offset = toast_pill.size / 2.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(toast_pill, "scale", Vector2.ONE, 0.15)
	_toast_tween.tween_interval(hold)
	_toast_tween.tween_property(toast_pill, "modulate:a", 0.0, 0.5)


# ================================================================ logros

var _ach_t := 0.0
var _ach_queue: Array = []
var _ach_showing := false


## Tarjeta dorada que entra desde abajo a la izquierda: "¡LOGRO! nombre — descripción".
func _show_achievement(id: String) -> void:
	var a := Achievements.by_id(id)
	if a.is_empty():
		return
	_ach_showing = true
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.shadowed(UI.box(Color(0.16, 0.1, 0.12), UI.GOLD, 4, 14, Vector2(16, 10)), 10, Vector2(0, 5)))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	card.add_child(h)
	var ic := AchIcon.make(id, 58)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	v.add_child(UI.label(T.t("¡LOGRO!  ·  %d/%d") % [gs.achievements.size(), Achievements.LIST.size()], 13, Color(1.0, 0.8, 0.4), UI.display()))
	v.add_child(UI.label(T.t(str(a["name"])), 22, UI.CREAM, UI.display()))
	v.add_child(UI.label(T.t(str(a["desc"])), 15, Color(0.9, 0.85, 0.78)))
	$Hud.add_child(card)
	card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	await get_tree().process_frame
	var vp := get_viewport().get_visible_rect().size
	card.position = Vector2(24, vp.y + 10)
	sfx.play("chest", 1.25, -3.0)
	var tw := create_tween()
	tw.tween_property(card, "position:y", vp.y - card.size.y - 90.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(3.2)
	tw.tween_property(card, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func():
		card.queue_free()
		_ach_showing = false
		if not _ach_queue.is_empty():
			_show_achievement(_ach_queue.pop_front()))


# ================================================================ intro: la puerta y el interruptor

var in_intro := false
var _intro_tw: Tween
var _intro_layer: CanvasLayer
var _light_tweens: Array[Tween] = []


func _intro_spot() -> Vector3:
	return Vector3(0.3, 0.1, zone_front[0] - 1.3)


func _play_intro() -> void:
	in_intro = true
	hud.visible = false
	overlay.visible = false
	world.set_lights(0.0)
	player.frozen = true
	var zf: float = zone_front[0]
	player.teleport(Vector3(0, 0.1, zf + 3.4))
	player.set_look(Vector2(0, -0.04))

	_intro_layer = CanvasLayer.new()
	_intro_layer.layer = 5
	add_child(_intro_layer)
	var fade := ColorRect.new()
	fade.color = Color.BLACK
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro_layer.add_child(fade)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	logo.offset_left = -330
	logo.offset_right = 330
	logo.offset_top = 30
	logo.offset_bottom = 300
	logo.modulate.a = 0.0
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro_layer.add_child(logo)
	var skip := UI.label(T.t("A: SALTAR" if _pad() else "CLICK: SALTAR"), 14, Color(1, 1, 1, 0.5), UI.display(), 4)
	skip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	skip.offset_left = -200
	skip.offset_top = -36
	skip.offset_right = -20
	skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_intro_layer.add_child(skip)

	var spot := _intro_spot()
	var eye := spot + Vector3(0, 1.6, 0)
	var to_sw: Vector3 = world.switch_pos - eye
	var sw_look := Vector2(atan2(-to_sw.x, -to_sw.z), atan2(to_sw.y, Vector2(to_sw.x, to_sw.z).length()))
	# Luz del local que entra por la puerta abierta: deja adivinar la montaña en la oscuridad
	var spill := SpotLight3D.new()
	spill.light_color = Color(1.0, 0.62, 0.38)
	spill.light_energy = 0.0
	spill.spot_range = 16.0
	spill.spot_angle = 32.0
	spill.spot_attenuation = 1.4
	spill.position = Vector3(0, 2.3, zf + 0.9)
	spill.rotation = Vector3(deg_to_rad(-14.0), 0, 0)
	_intro_layer.set_meta("spill", spill)
	world.add_child(spill)
	var tw := create_tween()
	_intro_tw = tw
	tw.tween_property(fade, "color:a", 0.0, 1.4)
	tw.tween_interval(0.2)
	# Abrir la puerta "PRIVADO"
	tw.tween_callback(sfx.play.bind("creak", 1.0, -3.0))
	tw.tween_property(world.entry_door, "rotation:y", deg_to_rad(96.0), 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(spill, "light_energy", 3.2, 2.0).set_delay(0.4)
	# Entrar a la oscuridad
	tw.tween_property(player, "global_position", spot, 1.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# Mirar a los lados
	tw.tween_method(player.set_look, Vector2(0, -0.04), Vector2(0.95, 0.08), 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(0.35)
	tw.tween_method(player.set_look, Vector2(0.95, 0.08), Vector2(-0.95, 0.14), 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(0.3)
	# Buscar el interruptor y prenderlo
	tw.tween_method(player.set_look, Vector2(-0.95, 0.14), sw_look, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(0.25)
	tw.tween_callback(_flip_switch)
	tw.tween_interval(0.3)
	tw.tween_callback(_lights_sequence)
	tw.tween_callback(func(): create_tween().tween_property(spill, "light_energy", 0.0, 1.5))
	# Darse vuelta: la montaña
	tw.tween_method(player.set_look, sw_look, Vector2(0.0, 0.2), 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(player, "global_position", spot + Vector3(-0.3, 0, -2.2), 3.4).set_delay(0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(logo, "modulate:a", 1.0, 0.8)
	tw.tween_interval(2.2)
	tw.tween_property(logo, "modulate:a", 0.0, 0.7)
	tw.tween_callback(_end_intro)


func _flip_switch() -> void:
	sfx.play("switch", 1.0, 0.0)
	create_tween().tween_property(world.switch_lever, "rotation:x", 0.45, 0.07)


func _set_ambient(v: float) -> void:
	world.env.ambient_light_energy = lerpf(World.AMBIENT_OFF, World.AMBIENT_ON, v)


func _lights_sequence() -> void:
	var near: Array = []
	for lp in world.lamps:
		near.append(lp)
	var origin: Vector3 = world.switch_pos
	near.sort_custom(func(a, b): return (a["pos"] as Vector3).distance_to(origin) < (b["pos"] as Vector3).distance_to(origin))
	for k in near.size():
		var lp: Dictionary = near[k]
		var tw := create_tween()
		_light_tweens.append(tw)
		tw.tween_interval(0.15 + k * 0.22 + rng.randf_range(0.0, 0.08))
		tw.tween_callback(sfx.play.bind("lamp", rng.randf_range(0.85, 1.15), -4.0 - k * 0.8, 0.05))
		tw.tween_method(func(v): world.set_lamp(lp, v), 0.0, 0.7, 0.05)
		tw.tween_method(func(v): world.set_lamp(lp, v), 0.7, 0.1, 0.07)
		tw.tween_method(func(v): world.set_lamp(lp, v), 0.1, 1.0, 0.12)
	var at := create_tween()
	_light_tweens.append(at)
	at.tween_method(_set_ambient, 0.0, 1.0, 0.4 + near.size() * 0.22)


func _end_intro() -> void:
	if not in_intro:
		return
	in_intro = false
	if _intro_tw:
		_intro_tw.kill()
	for t in _light_tweens:
		t.kill()
	_light_tweens.clear()
	world.set_lights(1.0)
	world.entry_door.rotation.y = deg_to_rad(96.0)
	world.switch_lever.rotation.x = 0.45
	player.global_position = _intro_spot() + Vector3(-0.3, 0, -2.2)
	player.set_look(Vector2(0.0, 0.0))
	player.frozen = false
	if _intro_layer:
		if _intro_layer.has_meta("spill"):
			(_intro_layer.get_meta("spill") as Node).queue_free()
		_intro_layer.queue_free()
		_intro_layer = null
	hud.visible = true
	_show_intro()


# ================================================================ bucle

func _target() -> Dictionary:
	if player == null or not player.ray.is_colliding():
		return {}
	var c := player.ray.get_collider()
	if c == null or not c.has_meta("kind"):
		return {}
	return {"kind": c.get_meta("kind"), "node": c}


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if _fps_log:
		_fps_t += delta
		if _fps_t >= 2.0:
			_fps_t = 0.0
			print("FPS %d" % Engine.get_frames_per_second())
	if not paused and not ending:
		gs.play_time += delta
		if timer_pill:
			_set_pill(timer_pill, _clock(gs.play_time) if GameState.show_timer else "")
		if fps_pill:
			_set_pill(fps_pill, ("%d FPS" % Engine.get_frames_per_second()) if GameState.show_fps else "")
		grab_cd = maxf(0.0, grab_cd - delta)
		_tick_auto(delta)
		_tick_storm(delta)
		_tick_cat_gift(delta)
		_tick_order(delta)
		# pasos
		var hv := Vector2(player.velocity.x, player.velocity.z).length()
		if hv > 1.0 and player.is_on_floor():
			_step_t += delta * hv
			if _step_t > 2.1:
				_step_t = 0.0
				sfx.play("step", rng.randf_range(0.85, 1.15), -17.0)
		# mantener el clic sobre la montaña sigue agarrando (sin martillar el mouse)
		if grab_cd <= 0.0 and started and not panel.visible and not overlay.visible \
				and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_joy_button_pressed(0, JOY_BUTTON_A) or _rt_down) \
				and hand.size() < hand_cap():
			var ht := _target()
			if not ht.is_empty() and ht["kind"] == "pile":
				_grab(ht["node"].get_meta("pile"))
		if combo > 0 and now - last_hang > COMBO_TIMEOUT:
			combo = 0
		_ach_t += delta
		if _ach_t > 1.0:
			_ach_t = 0.0
			for id in Achievements.check(self):
				_ach_queue.append(id)
			if not _ach_queue.is_empty() and not _ach_showing:
				_show_achievement(_ach_queue.pop_front())
		save_t += delta
		if save_t > 10.0 and not no_save:
			save_t = 0.0
			gs.save()
			_flash_saved()
	hud_t += delta
	if hud_t > 0.1:
		hud_t = 0.0
		_update_hud()
		machines.working_zone = -1 if (paused or ending) else _machines_zone()
		machines.set_focus(player.global_position)
	if in_intro or overlay.visible or panel.visible:
		_set_hint("")
		return
	var t := _target()
	_aim_cross(delta, not t.is_empty())
	if t.is_empty():
		_set_hint("")
	elif t["kind"] == "pile":
		var p: Pile = t["node"].get_meta("pile")
		if pile_remaining(p.zone) <= 0:
			_set_hint(T.t("Montaña vacía"))
		elif hand.size() < hand_cap():
			_set_hint(T.t("CLICK · AGARRAR LLAVES"), UI.GOLD)
		else:
			_set_hint(T.t("MANOS LLENAS · VE A UN TABLERO"), Color(1, 0.5, 0.4))
	elif t["kind"] == "cat":
		var cat = t["node"].get_parent()
		if cat.has_gift:
			_set_hint(T.t("CLICK · RECIBIR LA LLAVE DE CANDADO"), UI.GOLD)
		else:
			_set_hint(T.t("Candado ronronea…") if cat.purring() else T.t("CLICK · ACARICIAR A CANDADO"), Color(1.0, 0.75, 0.45))
	elif t["kind"] == "radio":
		var nxt := T.t("PRENDER LA RADIO") if _radio == null or _radio.stream_paused else (T.t("APAGAR LA RADIO") if _station == Ambience.STATIONS.size() - 1 else T.t("CAMBIAR DE ESTACIÓN"))
		_set_hint("CLICK · " + nxt, UI.CREAM)
	elif t["kind"] == "final":
		_set_hint(T.t("La Puerta del Fondo · el banco de 1961") if gs.finished else T.t("La Puerta del Fondo · se abre con la última mejora de Oficio"), UI.GOLD)
	else:
		var b: Board = t["node"].get_meta("board")
		var n := _count_for(b.type_idx)
		var col := KF.type_color(b.type_idx)
		if hand.is_empty():
			_set_hint(T.t("Tablero %s") % T.t(KF.type_name(b.type_idx)), col)
		elif n > 0:
			_set_hint(T.t("CLICK · COLGAR %d EN %s") % [n, T.t(KF.type_name(b.type_idx)).to_upper()], col)
		else:
			_set_hint(T.t("No tienes llaves %s") % T.t(KF.type_name(b.type_idx)), Color(1, 0.5, 0.4))


## La mira crece un poco cuando apuntas a algo que se puede usar (el color lo pone _set_hint).
func _aim_cross(delta: float, on: bool) -> void:
	if cross == null:
		return
	cross.pivot_offset = cross.size * 0.5
	var want := 1.45 if on else 1.0
	cross.scale = cross.scale.lerp(Vector2(want, want), 1.0 - exp(-delta * 14.0))


func _count_for(t: int) -> int:
	var n := 0
	for k in hand:
		if k.x == t or k.x == KF.MYSTERY:
			n += 1
	return n


func _unhandled_input(event: InputEvent) -> void:
	if OptionsPanel.handle_fullscreen_key(event):
		if opts_panel:
			opts_panel.sync_from_disk()
		return
	if in_intro:
		if (event is InputEventMouseButton or event is InputEventKey or event is InputEventJoypadButton) and event.is_pressed():
			_end_intro()
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_primary()
		return
	# control (gamepad): A / gatillo derecho = clic · Y o Select = libreta · Start = pausa · B = atrás
	var jb := event as InputEventJoypadButton
	if jb != null and jb.pressed:
		match jb.button_index:
			JOY_BUTTON_A:
				if ending and overlay.visible:
					_keep_playing()
				else:
					_primary()
			JOY_BUTTON_BACK:
				if paused or ending:
					_back_to_menu()
				else:
					_on_tab()
			JOY_BUTTON_Y:
				_on_tab()
			JOY_BUTTON_START:
				_on_cancel()
			JOY_BUTTON_B:
				if opts_panel.visible or panel.visible:
					_on_cancel()
			JOY_BUTTON_X:
				if paused and not ending:
					_toggle_options()
			JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
				if started and not paused and not panel.visible:
					var step := 1 if jb.button_index == JOY_BUTTON_DPAD_RIGHT else -1
					var nxt := posmod(pick + 1 + step, KF.TYPES.size() + 1) - 1   # -1 (todos), 0..4
					_set_pick(pick if nxt < 0 else nxt)
			JOY_BUTTON_DPAD_DOWN:
				if started and not paused and not panel.visible:
					_photo()
		return
	var jm := event as InputEventJoypadMotion
	if jm != null and jm.axis == JOY_AXIS_TRIGGER_RIGHT:
		var down := jm.axis_value > 0.6
		if down and not _rt_down:
			_primary()
		_rt_down = down
		return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_ESCAPE:
			_on_cancel()
		KEY_TAB:
			_on_tab()
		KEY_O:
			if paused and not ending:
				_toggle_options()
		KEY_C:
			if ending and overlay.visible:
				_keep_playing()
		KEY_M:
			if paused or ending:
				_back_to_menu()
		KEY_P:
			if started and not paused and not panel.visible and not in_intro:
				_photo()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			if started and not paused and not panel.visible:
				_set_pick(k.physical_keycode - KEY_1)
		KEY_0:
			if pick >= 0:
				_set_pick(pick)
		KEY_F9:
			if dev_menu != null and started and not ending:
				dev_menu.toggle()


## Foto sin interfaz (tecla P): se guarda en la carpeta de datos del juego, en "fotos".
func _photo() -> void:
	var was := hud.visible
	hud.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	hud.visible = was
	DirAccess.make_dir_recursive_absolute("user://fotos")
	var name := "trastienda_%s.png" % Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	if img.save_png("user://fotos/" + name) == OK:
		sfx.play("switch", 0.8, -4.0)
		_toast(T.t("Foto guardada en la carpeta «fotos» del juego"), 2.5)
		gs.stat_add("photos")
		_photo_flash(img)


## Destello de cámara y una polaroid con la foto que se asoma abajo a la derecha.
func _photo_flash(img: Image) -> void:
	var root: Control = hud.get_child(0)
	var flash := ColorRect.new()
	flash.color = Color(1, 1, 1, 0.85)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flash)
	var ft := create_tween()
	ft.tween_property(flash, "color:a", 0.0, 0.45).set_ease(Tween.EASE_OUT)
	ft.tween_callback(flash.queue_free)
	var thumb := img.duplicate() as Image
	thumb.resize(240, int(240.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.shadowed(UI.box(Color(0.98, 0.97, 0.93), Color(0.8, 0.78, 0.72), 1, 3, Vector2(10, 10)), 10, Vector2(3, 6)))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	var tr := TextureRect.new()
	tr.texture = ImageTexture.create_from_image(thumb)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(tr)
	var cap := UI.label(T.t("La trastienda") + " · " + Time.get_date_string_from_system(), 13, Color(0.3, 0.25, 0.3), UI.body())
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(cap)
	root.add_child(card)
	await get_tree().process_frame
	var vp := get_viewport().get_visible_rect().size
	card.pivot_offset = card.size * 0.5
	card.rotation = deg_to_rad(4.0)
	card.position = Vector2(vp.x - card.size.x - 40, vp.y + 20)
	var tw := create_tween()
	tw.tween_property(card, "position:y", vp.y - card.size.y - 80, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(card, "rotation", deg_to_rad(-3.0), 0.4)
	tw.tween_interval(2.2)
	tw.tween_property(card, "position:y", vp.y + 20, 0.35).set_ease(Tween.EASE_IN)
	tw.tween_callback(card.queue_free)


func _open_photos() -> void:
	DirAccess.make_dir_recursive_absolute("user://fotos")
	OS.shell_open(ProjectSettings.globalize_path("user://fotos"))


## Clic principal (mouse, botón A o gatillo): empezar/seguir, o usar lo que miras.
func _primary() -> void:
	if panel.visible or (dev_menu != null and dev_menu.visible):
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if ending:
			return
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		overlay.visible = false
		opts_panel.visible = false
		overlay_card.visible = true
		paused = false
		started = true
		return
	_interact()


var _help_lbl: Label


## Ayuda de la esquina: teclas o botones según haya control conectado.
func _refresh_help() -> void:
	if _help_lbl:
		_help_lbl.text = T.t("◄ ► un color   ·   Y libreta   ·   START pausa") if _pad() else T.t("1–5 un color   ·   TAB libreta   ·   ESC pausa")


## Un solo color: la montaña solo te da llaves de ese tipo (como elegir qué ordenar).
## Otra vez el mismo número (o 0) vuelve a todos los colores.
func _set_pick(t: int) -> void:
	pick = -1 if t == pick else t
	for k in pick_pills:
		_set_pill(pick_pills[k], (T.t("SOLO %s") % T.t(KF.type_name(k)).to_upper()) if k == pick else "")
	sfx.play("page", 1.2, -8.0)
	if pick < 0:
		_toast(T.t("Agarras llaves de todos los colores"))
	else:
		_toast(T.t("Solo agarras llaves %s") % T.t(KF.type_name(pick)).to_upper())


func _pad() -> bool:  # --pad: simula un control conectado (capturas)
	return not Input.get_connected_joypads().is_empty() or OS.get_cmdline_user_args().has("--pad")


func _on_cancel() -> void:
	if dev_menu != null and dev_menu.visible:
		dev_menu.toggle()
	elif opts_panel.visible:
		_toggle_options()
	elif panel.visible:
		_toggle_panel()
	elif ending:
		return
	elif paused:
		_primary()  # Esc otra vez: seguir jugando
	else:
		_show_pause()


func _on_tab() -> void:
	if not ending and (started or panel.visible):
		_toggle_panel()


func _toggle_options() -> void:
	opts_panel.visible = not opts_panel.visible
	if opts_panel.visible:
		var vs := get_viewport().get_visible_rect().size
		opts_panel.reset_size()
		opts_panel.position = (vs - opts_panel.size) / 2.0
		overlay_card.visible = false
	else:
		overlay_card.visible = true


func _toggle_panel() -> void:
	panel.visible = not panel.visible
	sfx.play("page", rng.randf_range(0.9, 1.1), -4.0)
	if panel.visible:
		panel.refresh()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		# la libreta sube un poquito y aparece (no de golpe)
		panel.modulate.a = 0.0
		panel.position.y = 26.0
		var tw := create_tween().set_parallel()
		tw.tween_property(panel, "modulate:a", 1.0, 0.14)
		tw.tween_property(panel, "position:y", 0.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		overlay.visible = false
		paused = false


func _back_to_menu() -> void:
	if not no_save:
		gs.save()
	get_tree().change_scene_to_file("res://menu.tscn")


func _interact() -> void:
	if ending:
		return
	var t := _target()
	if t.is_empty():
		return
	match t["kind"]:
		"pile":
			_grab(t["node"].get_meta("pile"))
		"board":
			_hang(t["node"].get_meta("board"))
		"final":
			if not gs.finished:
				_toast(T.t("Está cerrada. La última mejora de Oficio la abre."))
		"cat":
			var cat = t["node"].get_parent()
			if cat.take_gift():
				var v := gift_value()
				gs.money += v
				gs.stat_add("gifts")
				sfx.play("chest")
				player.hand_punch()
				_burst(cat.global_position + Vector3(0, 0.5, 0), [UI.GOLD, Color(1.0, 0.9, 0.5)], 18, 2.0, 1.0)
				_float_text(cat.global_position + Vector3(0, 0.9, 0), "+$" + fmt(int(v)), UI.GOLD, 70)
				_toast(T.t("Candado te regaló una llave perdida: +$%s") % fmt(int(v)))
				cat.pet()
			elif not cat.purring():
				cat.pet()
				gs.stat_add("pets")
				sfx.play("purr")
				player.hand_punch()
				_burst(cat.global_position + Vector3(0, 0.6, 0), [Color(1.0, 0.45, 0.55), Color(1.0, 0.75, 0.8)], 10, 1.6, 0.9)
				_float_text(cat.global_position + Vector3(0, 0.9, 0), "♥", Color(1.0, 0.5, 0.6), 90)
				var said: String = {1: "Candado ronronea. Parece que ya te conocía.", 10: "Candado se te sube a los pies cuando cuelgas llaves.", 50: "Candado ya no se aparta cuando pasas corriendo.", 100: "Candado duerme en tu chamarra. Mateo diría que ya eres de la casa."}.get(gs.stat("pets"), "")
				if said != "":
					_toast(T.t(said))
		"radio":
			if _radio != null:
				# prendida → siguiente estación → ... → apagada → primera estación
				sfx.play("switch")
				if _radio.stream_paused:
					_station = 0
					_radio.stream = Ambience.station(0)
					_radio.stream_paused = false
					_radio.play()
				elif _station < Ambience.STATIONS.size() - 1:
					_station += 1
					_radio.stream = Ambience.station(_station)
					_radio.play()
				else:
					_radio.stream_paused = true
					gs.stat_add("radio_off")
				gs.stat_add("radio_dial")
				_toast(T.t("La radio de Mateo: %s") % (T.t("apagada") if _radio.stream_paused else T.quote(T.t(Ambience.STATIONS[_station]))))


func _grab(p: Pile) -> void:
	if grab_cd > 0.0 or growing:
		return
	var z := _grab_zone()
	if z < 0:
		return
	var space := hand_cap() - hand.size()
	if space <= 0:
		_toast(T.t("Tienes las manos llenas"))
		sfx.play("error", 1.3, -8.0)
		return
	grab_frac += kpc()
	var n := int(grab_frac)
	grab_frac -= n
	n = clampi(n, 1, mini(space, pile_remaining(z)))
	if not gs.pending_mystery.is_empty():
		var mz: int = gs.pending_mystery[0]
		gs.pending_mystery.remove_at(0)
		p.set_mystery(not gs.pending_mystery.is_empty())
		hand.append(Vector2i(KF.MYSTERY, mz))
		taken[mz] += 1
		n -= 1
		_toast(T.t("¡Una llave misteriosa! Cuélgala en cualquier tablero"))
	var ts := Zones.types(z)
	for i in n:
		hand.append(Vector2i(pick if pick >= 0 else ts[rng.randi() % ts.size()], z))
		taken[z] += 1
	grab_cd = grab_cooldown()
	if hand.size() >= hand_cap():
		gs.stat_add("full_hand")
	sfx.play("grab", rng.randf_range(0.9, 1.1), -4.0)
	# sensación: llaves que saltan de la montaña, la mano golpea, cámara se sacude un poco
	var hit := player.ray.get_collision_point() if player.ray.is_colliding() else p.global_position
	var cols := []
	for t2 in ([pick] if pick >= 0 else Zones.types(z)):
		cols.append(KF.type_color(t2))
	_burst(hit, cols, mini(6 + n * 2, 30), 3.2)
	_float_text(hit + Vector3(0, 0.4, 0), "+%d" % (hand.size() - (hand_cap() - space)), UI.CREAM, 56)
	player.hand_punch()
	player.shake(0.12)
	player.fov_kick(1.5)
	_refresh_hand()
	_update_pile(z)
	_update_hud()


func _hang(b: Board) -> void:
	if hand.is_empty():
		_toast(T.t("Primero agarra llaves de la montaña"))
		return
	var keep: Array[Vector2i] = []
	var go: Array[Vector2i] = []
	for k in hand:
		if k.x == b.type_idx or k.x == KF.MYSTERY:
			go.append(k)
		else:
			keep.append(k)
	if go.is_empty():
		combo = 0
		gs.stat_add("wrong")
		sfx.play("error")
		player.shake(0.18)
		_toast(T.t("Esa no va ahí: fíjate en el color"))
		_update_hud()
		return
	hand = keep
	_refresh_hand()
	for i in go.size():
		if i < 14:
			_fly_key(b, go[i], i * 0.05)
		else:
			_landed(null, b, go[i])
	_update_hud()


func _fly_key(b: Board, key: Vector2i, delay: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = KF.key_mesh()
	mi.material_override = KF.solid_material(key.x if key.x == KF.MYSTERY else b.type_idx)
	add_child(mi)
	mi.global_transform = player.hand.global_transform
	var target := b.reserve_slot()
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(mi, "global_transform", target, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_landed.bind(mi, b, key))


func _landed(mi: MeshInstance3D, b: Board, key: Vector2i) -> void:
	if mi != null:
		mi.queue_free()
	var z := key.y
	taken[z] -= 1
	gs.sorted_zone[z] = int(gs.sorted_zone[z]) + 1
	b.add_key()
	gs.board_counts[b.zone][b.type_idx] = b.count
	if not order.is_empty() and int(order["type"]) == b.type_idx:
		_order_progress()
	if key.x == KF.MYSTERY:
		_open_chest(z, false)
	combo += 1
	if combo > gs.stat("best_combo"):
		gs.stats["best_combo"] = combo
	last_hang = Time.get_ticks_msec() / 1000.0
	var p := pay_base()
	if rng.randf() < rare_chance():
		p *= 10.0
		_toast(T.t("¡Llave rara! x10"))
		sfx.play("buy", 1.5, -4.0)
	gs.money += p
	sfx.play("clink", rng.randf_range(0.92, 1.08) + minf(combo, 30) * 0.008, -2.0, 0.03)
	# sensación: el tablero rebota y sale el dinero
	if mi != null:
		_bounce(b, 0.03)
		var now := Time.get_ticks_msec() / 1000.0
		if now - _last_float > 0.07:
			_last_float = now
			var col := UI.MONEY if p < 10.0 else UI.GOLD
			_float_text(mi.global_position + b.global_transform.basis.z * 0.3, "+$%s" % _fmt_f(p), col, 48 + mini(combo, 30))
		if rng.randf() < 0.5:
			_burst(mi.global_position, [KF.type_color(b.type_idx)], 3, 1.5, 0.6)
	counter_label.modulate = Color(1.7, 1.7, 1.7)
	create_tween().tween_property(counter_label, "modulate", Color.WHITE, 0.25)
	_after_sorted(z)


# ================================================================ sensación (game feel)

## Estallido de llavecitas que saltan (agarrar, colgar, tablero lleno, baúl).
func _burst(pos: Vector3, colors: Array, n := 14, up := 3.0, size := 1.0) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = n
	p.lifetime = 0.9
	p.explosiveness = 0.95
	p.mesh = KF.key_mesh()
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = up * 0.6
	p.initial_velocity_max = up
	p.gravity = Vector3(0, -9.8, 0)
	p.angular_velocity_min = -720.0
	p.angular_velocity_max = 720.0
	p.scale_amount_min = 0.8 * size
	p.scale_amount_max = 1.3 * size
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(0.75, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	if colors.size() == 1:
		grad.set_color(0, colors[0])
		grad.set_color(1, colors[0])
	else:
		grad.set_color(0, colors[0])
		grad.set_color(1, colors[colors.size() - 1])
		for k in range(1, colors.size() - 1):
			grad.add_point(float(k) / (colors.size() - 1), colors[k])
	p.color_initial_ramp = grad
	p.material_override = KF.multimesh_material()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)


var _last_float := 0.0


## Texto que sube y se desvanece ("+$3", "+6").
func _float_text(pos: Vector3, text: String, col: Color, size := 64) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = UI.numbers()
	l.font_size = size
	l.pixel_size = 0.005
	l.outline_size = 14
	l.modulate = col
	l.outline_modulate = UI.INK
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	add_child(l)
	l.global_position = pos
	l.scale = Vector3.ONE * 0.3
	var tw := create_tween()
	tw.tween_property(l, "scale", Vector3.ONE * 1.15, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "scale", Vector3.ONE, 0.08)
	tw.parallel().tween_property(l, "global_position", pos + Vector3(0, 0.9, 0), 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.45).set_delay(0.5)
	tw.tween_callback(l.queue_free)


func _bounce(n: Node3D, amount := 0.05) -> void:
	if n.has_meta("bouncing"):
		return
	n.set_meta("bouncing", true)
	var tw := create_tween()
	tw.tween_property(n, "scale", Vector3.ONE * (1.0 + amount), 0.06)
	tw.tween_property(n, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): n.remove_meta("bouncing"))


func _on_board_filled(b: Board) -> void:
	gs.stat_add("boards")
	sfx.play("bell", 1.0, -3.0, 1.0)
	_burst(b.global_position + Vector3(0, 3.2, 0) + b.global_transform.basis.z * 0.5,
		[KF.type_color(b.type_idx), UI.GOLD, Color.WHITE], 40, 6.0, 1.4)
	_float_text(b.global_position + Vector3(0, 3.8, 0) + b.global_transform.basis.z * 0.6, T.t("¡TABLERO LLENO!"), UI.GOLD, 90)
	player.shake(0.35)
	_toast(T.t("¡Tablero %s completo! Se archiva solo") % T.t(KF.type_name(b.type_idx)))


## Las máquinas ordenan solas: primero las zonas viejas.
func _tick_auto(dt: float) -> void:
	if up.is_owned(271) and not gs.pending_mystery.is_empty():
		ganzua_t += dt
		if ganzua_t >= 300.0:
			ganzua_t = 0.0
			_open_chest(gs.pending_mystery.pop_front(), true, true)
			pile.set_mystery(not gs.pending_mystery.is_empty())
	var rate := auto_rate() / 60.0
	if rate <= 0.0:
		return
	auto_frac += rate * dt
	var n := int(auto_frac)
	if n <= 0:
		return
	auto_frac -= n
	_auto_sort(n, dt)


## Reparte n llaves ordenadas por las máquinas. keep deja esa cantidad en cada montaña
## (lo usa el progreso fuera de línea para que la entrega la termines tú).
func _auto_sort(n: int, dt: float, keep := 0) -> int:
	var left := n
	for z in gs.unlocked:
		var rem := pile_remaining(z) - keep
		if rem <= 0:
			continue
		var k := mini(left, rem)
		left -= k
		gs.sorted_zone[z] = int(gs.sorted_zone[z]) + k
		var ts := Zones.types(z)
		var per := int(k / ts.size())
		var extra := k % ts.size()
		for j in ts.size():
			var b: Board = boards[ts[j]]
			if b.add_bulk(per + (1 if j < extra else 0)) > 0:
				sfx.play("bell", 1.0, -8.0, 2.5)
			gs.board_counts[0][ts[j]] = b.count
		gs.money += k * (1.0 + float(st["pay"])) * combo_mult() * rare_ev()
		_after_sorted(z)
		_spawn_cosmetic(z, dt)
		if left <= 0:
			break
	return n - left


## Mientras no estabas, las máquinas siguen (a media velocidad, hasta 8 horas).
func _apply_offline() -> void:
	if gs.saved_at <= 0 or auto_rate() <= 0.0 or gs.finished:
		return
	var away := clampf(Time.get_unix_time_from_system() - float(gs.saved_at), 0.0, 8.0 * 3600.0)
	if away < 60.0:
		return
	var want := int(auto_rate() / 60.0 * away * 0.5)

	if want <= 0:
		return
	var money0 := gs.money
	var done := _auto_sort(want, 0.0, 1)
	if done > 0:
		offline_info = {"away": away, "keys": done, "money": gs.money - money0}
		gs.stat_add("offline", done)


## Cada tanto Candado encuentra una llave perdida y te la trae en la boca.
func _tick_cat_gift(dt: float) -> void:
	var cat = world.candado
	if cat == null or not is_instance_valid(cat) or in_intro or not started or growing:
		return
	_gift_t -= dt
	if _gift_t > 0.0 or cat.has_gift:
		return
	_gift_t = rng.randf_range(160.0, 300.0)
	# a un metro y medio delante de ti, en el piso
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	var dest := player.global_position + fwd.normalized() * 1.6
	dest.y = 0.0
	cat.bring_gift(dest, player.global_position)
	sfx.play("purr", 1.3, -6.0)
	_toast(T.t("Candado viene corriendo con algo en la boca…"))


func gift_value() -> float:
	# más o menos un minuto de trabajo, nunca menos de $25
	return maxf(25.0, (auto_rate() + kpc() * 40.0) * pay_base() * rare_ev())


# ================================================================ pedidos de los vecinos

const CUSTOMERS := ["Doña Rosa", "Don Chuy", "La maestra Carmen", "El cartero", "Lupita la de la tiendita", "El padre Tomás", "Don Ernesto el del taller", "La señora del 4", "El doctor", "El alcalde"]
## Para qué quiere las llaves cada vecino (mismo orden que CUSTOMERS).
const CUSTOMER_WHY := ["Son para los cuartos de la pensión.", "Perdió las de la camioneta otra vez.", "Son para los casilleros de la escuela.",
	"Son para los buzones nuevos.", "Cambió todas las chapas de la tiendita.", "Otra vez no encuentra la de la sacristía.",
	"Son para los coches del taller.", "No dice para qué. Nunca dice.", "Perdió las del consultorio. Otra vez.", "Son para el palacio municipal. Lo dice como si fuera muy importante."]

## Pedido activo: {who, type, need, got, time, total, reward}. No se guarda: es cosa del momento.
var order: Dictionary = {}
var _order_t := 150.0
var _order_last_s := 0


## Cada tanto suena la campanita del mostrador: un vecino quiere N llaves de un tipo.
## Solo cuentan las que cuelgas tú (las máquinas no atienden clientes).
func _tick_order(dt: float) -> void:
	if in_intro or not started or growing or order_card == null or panel.visible:
		return
	if order.is_empty():
		if gs.total_sorted() < 150:
			return
		_order_t -= dt
		if _order_t <= 0.0:
			_new_order()
		return
	order["time"] = float(order["time"]) - dt
	if float(order["time"]) <= 0.0:
		_toast(T.t("%s se cansó de esperar") % T.t(String(order["who"])))
		_close_order()
		return
	var s := int(ceil(float(order["time"])))
	if s <= 10 and s != _order_last_s:
		sfx.play("switch", 1.7 if s % 2 == 0 else 1.5, -16.0)
	_order_last_s = s
	order_time.text = "%d:%02d" % [s / 60, s % 60]
	order_time.modulate = Color(1, 1, 1) if s > 15 else Color(1, 1, 1, 0.55 + 0.45 * absf(sin(Time.get_ticks_msec() / 160.0)))


func _new_order() -> void:
	var types: Array = stage_types()
	var t: int = types[rng.randi() % types.size()]
	# más o menos 8–10 vueltas a la montaña en dos minutos
	var need := clampi(int(hand_cap() * rng.randf_range(4.0, 6.0) / types.size()), 8, 500)
	var total := 120.0
	var urgent := gs.stat("orders") >= 2 and rng.randf() < 0.25
	if urgent:
		need = maxi(6, int(need * 0.55))
		total = 60.0
	order = {
		"who": CUSTOMERS[rng.randi() % CUSTOMERS.size()], "type": t, "need": need, "got": 0,
		"time": total, "total": total,
		"reward": snappedf((gift_value() * 1.5 + need * pay_base() * 4.0) * (1.8 if urgent else 1.0), 1.0),
	}
	order_body.text = T.t("%s necesita %d llaves %s.") % [T.t(String(order["who"])), need, T.t(KF.type_name(t)).to_upper()] \
		+ " " + T.t(CUSTOMER_WHY[CUSTOMERS.find(order["who"])]) + "  " + T.t("Paga $%s.") % _fmt_f(float(order["reward"]))
	order_tag.text = T.t("¡PEDIDO URGENTE!" if urgent else "PEDIDO")
	(boards[t] as Board).set_order(true)
	order_bar.max_value = need
	order_bar.value = 0
	order_prog.text = "0 / %d" % need
	order_card.visible = true
	order_card.modulate.a = 0.0
	order_card.scale = Vector2(1.15, 1.15)
	order_card.pivot_offset = Vector2(140, 40)
	var tw := create_tween().set_parallel()
	tw.tween_property(order_card, "modulate:a", 1.0, 0.25)
	tw.tween_property(order_card, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	world.ring_bell(self)
	if gs.stat("orders") == 0 and gs.stat("orders_seen") == 0:
		_toast(T.t("¡Un vecino en el mostrador! Cuelga llaves de ese tipo antes de que se acabe el tiempo"), 4.5)
	gs.stat_add("orders_seen")
	sfx.play("bell", 1.6, -6.0)
	get_tree().create_timer(0.18).timeout.connect(sfx.play.bind("bell", 1.6, -9.0))


func _order_progress() -> void:
	order["got"] = int(order["got"]) + 1
	order_bar.value = int(order["got"])
	order_prog.text = "%d / %d" % [int(order["got"]), int(order["need"])]
	if int(order["got"]) < int(order["need"]):
		return
	var r := float(order["reward"])
	gs.money += r
	gs.stat_add("orders")
	sfx.play("buy", 1.0, 0.0)
	sfx.play("bell", 1.3, -4.0)
	var thanks: String = ["¡%s quedó feliz! +$%s", "%s dice que trabajas igualito que Mateo. +$%s", "%s te dejó un dulce en el mostrador. +$%s", "%s se fue silbando. +$%s"][rng.randi() % 4]
	_toast(T.t(thanks) % [T.t(String(order["who"])), _fmt_f(r)])
	# sello rojo sobre el papelito
	var stamp := UI.label(T.t("¡ENTREGADO!"), 30, Color(0.78, 0.12, 0.1), UI.display(), 0)
	stamp.position = order_card.global_position + Vector2(50, 34)
	stamp.rotation = deg_to_rad(-12.0)
	stamp.pivot_offset = Vector2(90, 20)
	stamp.scale = Vector2(2.2, 2.2)
	stamp.modulate.a = 0.0
	order_card.get_parent().add_child(stamp)
	var st := create_tween().set_parallel()
	st.tween_property(stamp, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	st.tween_property(stamp, "modulate:a", 0.9, 0.18)
	var sf := create_tween()
	sf.tween_interval(1.1)
	sf.tween_property(stamp, "modulate:a", 0.0, 0.4)
	sf.tween_callback(stamp.queue_free)
	order = {}
	_order_t = 999.0  # _close_order pone la espera de verdad
	get_tree().create_timer(1.1).timeout.connect(_close_order)


func _close_order() -> void:
	for b in boards.values():
		(b as Board).set_order(false)
	order = {}
	_order_t = rng.randf_range(100.0, 200.0)
	var tw := create_tween()
	tw.tween_property(order_card, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func(): order_card.visible = false)


## De vez en cuando cae un relámpago: las ventanas destellan y, al rato, retumba el trueno.
func _tick_storm(dt: float) -> void:
	if _thunder == null or in_intro or not started:
		return
	_storm_t -= dt
	if _storm_t > 0.0:
		return
	_storm_t = rng.randf_range(45.0, 140.0)
	world.lightning(self)
	var delay := rng.randf_range(0.8, 3.0)
	_thunder.pitch_scale = rng.randf_range(0.8, 1.1)
	_thunder.volume_db = -4.0 - delay * 3.0  # más lejos, más bajito
	get_tree().create_timer(delay).timeout.connect(_thunder.play)
	gs.stat_add("thunder")
	if gs.stat("thunder") == 1:
		get_tree().create_timer(delay + 0.8).timeout.connect(func(): _toast(T.t("Candado se esconde bajo la mesa. A Mateo le encantaban las tormentas.")))


## Llaves que vuelan solas (solo decoración; el conteo ya se hizo).
func _spawn_cosmetic(z: int, dt: float) -> void:
	cosmetic_t += dt
	if cosmetic_t < 0.09 or cosmetic >= MAX_COSMETIC:
		return
	cosmetic_t = 0.0
	if growing or player.global_position.distance_to(pile.global_position) > 45.0 + pile.radius:
		return
	var p := pile
	var sb := stage_boards()
	var b: Board = sb[rng.randi() % sb.size()]
	var mi := MeshInstance3D.new()
	mi.mesh = KF.key_mesh()
	mi.material_override = KF.solid_material(b.type_idx)
	add_child(mi)
	mi.global_position = p.surface_point(rng)
	var target := b.global_transform * Transform3D(Basis.IDENTITY, Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(0.8, 2.2), 0.1))
	cosmetic += 1
	var mid := (mi.global_position + target.origin) / 2.0 + Vector3(0, 2.0, 0)
	var mp = machines.magnet_point(z, rng)
	if mp != null:
		mid = mp  # los imanes las atraen primero y después caen al tablero
	var tw := create_tween()
	tw.tween_property(mi, "global_position", mid, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(mi, "rotation", Vector3(rng.randf() * 6.0, rng.randf() * 6.0, 0), 0.7)
	tw.tween_property(mi, "global_position", target.origin, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(_cosmetic_done.bind(mi))


func _cosmetic_done(mi: MeshInstance3D) -> void:
	mi.queue_free()
	cosmetic -= 1


func _after_sorted(z: int) -> void:
	_update_pile(z)
	_check_chests(z)
	if not gs.zones_done[z] and int(gs.sorted_zone[z]) >= Zones.size(z):
		gs.zones_done[z] = true
		gs.recuerdos += 3
		sfx.play("bell")
		var upto := 0
		for i in z + 1:
			upto += Zones.size(i)
		_toast(T.t("¡%s llaves ordenadas! +3 Recuerdos") % fmt(upto))
		# cada tramo terminado trae una nota de Mateo (la historia sigue sin entregas)
		if z + 1 < Zones.ZONE_NOTES.size() and not (selftest or instant_delivery):
			sfx.play("door")
			_note(Zones.ZONE_NOTES[z + 1], true, "POR EL TUBO LLEGA UNA NOTA")
	_check_unlock()


func _check_chests(z: int) -> void:
	var total_chests: int = Zones.ZONES[z]["chests"]
	var have: int = int(gs.chests_found[z]) + gs.pending_mystery.count(z)
	while have < total_chests:
		var thr := int(Zones.size(z) * (have + 1) / float(total_chests + 1))
		if int(gs.sorted_zone[z]) < thr:
			break
		gs.pending_mystery.append(z)
		have += 1
		pile.set_mystery(true)
		sfx.play("note", 1.2)
		_toast(T.t("Algo brilla en verde en la montaña…"))
	# Si la montaña se vació, las máquinas encuentran los baúles que quedaban
	if pile_remaining(z) <= 0 and taken[z] == 0 and gs.pending_mystery.has(z):
		while gs.pending_mystery.has(z):
			gs.pending_mystery.erase(z)
			_open_chest(z, true)
		pile.set_mystery(not gs.pending_mystery.is_empty())


func _open_chest(z: int, by_machines: bool, by_lockpick := false) -> void:
	gs.chests_found[z] = int(gs.chests_found[z]) + 1
	gs.recuerdos += 1
	var txt: String = Zones.CHEST_NOTES[gs.chest_note_idx % Zones.CHEST_NOTES.size()]
	gs.chest_note_idx += 1
	sfx.play("chest")
	if player != null and not by_machines:
		_burst(player.global_position + Vector3(0, 1.4, 0) - player.global_transform.basis.z * 1.5,
			[Color(0.45, 1.0, 0.7), UI.GOLD, Color.WHITE], 36, 5.0, 1.2)
		player.shake(0.3)
	var head := T.t("BAÚL ABIERTO · +1 Recuerdo") + (T.t(" (lo abrió la ganzúa)") if by_lockpick else T.t(" (lo encontraron las máquinas)") if by_machines else "")
	_note(txt, false, head.to_upper())


var instant_delivery := false  # capturas y pruebas: sin animación


## Demo (Next Fest): solo las entregas 1 y 2. Se activa exportando con la etiqueta
## de función «demo» o con --demo en la línea de comandos.

const DEMO_TEXT := "¡Gracias por jugar la demo!\n\nEn el juego completo te espera el resto del millón,\nlos baúles de Mateo y lo que hay detrás de la Puerta del Fondo.\n\nSi te gustó, agrégalo a tu lista de deseados en Steam."
var _demo_shown := false


static func is_demo() -> bool:
	return OS.has_feature("demo") or OS.get_cmdline_user_args().has("--demo")


func _check_unlock() -> void:
	# demo: termina al ordenar los dos primeros tramos (20,000 llaves)
	if is_demo() and not _demo_shown and gs.total_sorted() >= Zones.size(0) + Zones.size(1):
		_demo_shown = true
		sfx.play("door")
		_note(T.t(DEMO_TEXT), false, T.t("FIN DE LA DEMO"), 30.0)


func _refresh_hand() -> void:
	for c in player.hand.get_children():
		c.queue_free()
	# El llavero de hierro de Mateo: las llaves cuelgan alrededor del aro
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.05
	tm.outer_radius = 0.06
	tm.rings = 24
	tm.ring_segments = 6
	ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.6, 0.57, 0.52)
	rm.metallic = 0.35
	rm.roughness = 0.4
	rm.rim_enabled = true
	rm.rim = 0.6
	ring.material_override = rm
	ring.rotation = Vector3(PI / 2.0, 0, 0)  # el aro de frente a la cámara
	ring.position = Vector3(0.04, 0.16, 0)
	player.hand.add_child(ring)
	# con las manos vacías el llavero se guarda (no estorba la vista)
	ring.visible = not hand.is_empty()
	var shown := mini(hand.size(), 18)
	var ring_r := 0.055
	for i in shown:
		# abanico por la parte de abajo del aro
		var t := 0.5 if shown == 1 else float(i) / (shown - 1)
		var spread := lerpf(0.5, 2.2, minf(1.0, shown / 10.0))
		var ang := -PI / 2.0 + (t - 0.5) * spread
		var d := Vector3(cos(ang), sin(ang), 0)
		var mi := MeshInstance3D.new()
		mi.mesh = KF.key_mesh()
		mi.material_override = KF.solid_material(hand[i].x)
		var b := Basis(d, Vector3.BACK, d.cross(Vector3.BACK))
		b = b * Basis(Vector3.RIGHT, (i % 3 - 1) * 0.25)
		mi.transform = Transform3D(b.scaled(Vector3.ONE * 0.4), ring.position + d * ring_r + Vector3(0, 0, -0.004 * i))
		player.hand.add_child(mi)
	# Los tableros de lo que llevas en la mano brillan
	var has := {}
	for k in hand:
		has[k.x] = true
	for b in boards.values():
		(b as Board).set_highlight(has.has(b.type_idx) or has.has(KF.MYSTERY))


# ================================================================ pruebas y capturas
# Godot --headless --path . main.tscn -- --selftest
# Godot --path . main.tscn -- --shot=archivo.png --pose=start|boards|panel|zone3

func _handle_cmdline() -> void:
	if OS.get_cmdline_user_args().has("--gentex"):
		# Genera y guarda en assets/gen las texturas de las llaves (una vez, al desarrollar).
		KF.card_material()
		for z in 6:
			KF.key_collage(Zones.types(z))
		var t0 := Time.get_ticks_msec()
		Ambience.rain()
		Ambience.radio()
		Ambience.thunder()
		Ambience.station(1)
		Ambience.station(2)
		print("texturas y sonidos generados (sonido: %d ms)" % (Time.get_ticks_msec() - t0))
		get_tree().quit()
		return
	if selftest:
		await _selftest()
		return
	if OS.get_cmdline_user_args().has("--sim"):
		_simulate()
		return
	var shot := ""
	var pose := ""
	var wait := 0.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
		elif a.begins_with("--pose="):
			pose = a.substr(7)
		elif a.begins_with("--wait="):
			wait = float(a.substr(7))
	if shot == "":
		return
	if pose != "welcome" and pose != "options":
		overlay.visible = false
		started = true
	instant_delivery = true
	match pose:
		"intro":
			_play_intro()
			await get_tree().create_timer(wait).timeout
		"boards":
			var b0: Board = boards[0]
			b0.set_count(37 + 96 * 3)
			(boards[1] as Board).set_count(60)
			gs.money = 63
			hand = [Vector2i(0, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(KF.MYSTERY, 0)]
			_refresh_hand()
			player.teleport(b0.global_position + Vector3(3.2, 0, 0.9))
			player.set_look(Vector2(PI / 2.0 - 0.22, -0.08))
		"pile":
			var p0 := pile
			player.teleport(Vector3(-3.0, 0.1, p0.position.z + p0.radius + 5.0))
			player.set_look(Vector2(-0.1, 0.28))
		"far":
			player.teleport(_spawn_point(0) + Vector3(0, 0, 1.5))
			player.set_look(Vector2(0, 0.12))
		"gift":
			var cp: Vector3 = world.candado.global_position
			player.teleport(Vector3(cp.x - 2.5, 0.1, cp.z - 3.0))
			player.set_look(Vector2(PI * 0.8, -0.35))
			_gift_t = 0.0
		"bell":
			var bp: Vector3 = world.shop_bell.global_position
			player.teleport(Vector3(bp.x - 0.9, 0.1, bp.z - 1.6))
			player.set_look(Vector2(PI + 0.5, 0.42))
			_new_order()
		"order":
			player.set_look(Vector2(0.9, 0.05))
			_new_order()
			for i in (int(order["need"]) if "--done" in OS.get_cmdline_user_args() else 5):
				_order_progress()
		"storm":
			player.set_look(Vector2(1.2, 0.25))
			await get_tree().create_timer(1.0).timeout
			world.lightning(self)
		"pause":
			_show_pause()
		"dev":
			dev_menu.toggle()
		"demoend":
			# tarjeta de fin de la demo (como si terminaras la entrega 2 con --demo)
			_demo_shown = false
			gs.sorted_zone[1] = Zones.size(1)
			_note(T.t(DEMO_TEXT), false, T.t("FIN DE LA DEMO"), 30.0)
			await get_tree().create_timer(0.6).timeout
		"photo":
			# la polaroid que sale al sacar una foto (tecla P)
			player.set_look(Vector2(0.6, 0.1))
			await get_tree().create_timer(0.5).timeout
			_toast(T.t("Foto guardada en la carpeta «fotos» del juego"), 2.5)
			_photo_flash(get_viewport().get_texture().get_image())  # sin guardar archivo
		"options":
			_show_pause()
			_toggle_options()
		"menu":
			# Fondo del menú principal: la montaña a la derecha, sin HUD.
			hud.visible = false
			var pm := pile
			player.teleport(Vector3(-pm.radius * 0.55, 0.1, pm.position.z + pm.radius + 6.5))
			player.set_look(Vector2(0.12, 0.2))
		"panel":
			gs.money = 900
			for id in range(1, 12 if not OS.get_cmdline_user_args().has("--treestart") else 1):
				up.owned[id] = true
			if OS.get_cmdline_user_args().has("--treeall"):
				for n in up.nodes:
					up.owned[int(n["id"])] = true
			_recalc()
			_toggle_panel()
			panel.branch = "Logros" if OS.get_cmdline_user_args().has("--logros") else "Árbol"
			if OS.get_cmdline_user_args().has("--numeros"):
				panel.branch = "Números"
			if OS.get_cmdline_user_args().has("--fundamentos"):
				panel.branch = "Fundamentos"
			if OS.get_cmdline_user_args().has("--recuerdos"):
				panel.branch = "Recuerdos"
				gs.chest_note_idx = 4
			if panel.branch != "Árbol":
				gs.stats["pets"] = 3
				gs.sorted_zone[0] = 1200
				Achievements.check(self)
			panel.refresh()
		"zone3":
			gs.sorted_zone = [2000, 18000, 30000, 0, 0, 0]
			for id in range(1, 150):
				var n := up.get_node_data(id)
				if int(n["zona"]) <= 3 and n["moneda"] == "Sueldo":
					up.owned[id] = true
			_recalc()
			_check_unlock()
			_sync_world()
			note_card.modulate.a = 1.0
			if _note_tween:
				_note_tween.kill()
			player.teleport(_spawn_point() + Vector3(-4, 0, -2))
			player.rotation.y = -0.15
		"ending":
			_finish_game()
		"delivery":
			# Llega la segunda entrega (con animación): captura durante la lluvia de llaves.
			instant_delivery = false
			gs.sorted_zone[0] = 1600
			_after_sorted(0)
			hud.visible = true
		"grab":
			var pg := pile
			player.teleport(Vector3(0, 0.1, pg.position.z + pg.radius + 1.2))
			player.set_look(Vector2(0, -0.25))
			await get_tree().create_timer(0.6).timeout
			_grab(pile)
			await get_tree().create_timer(0.12).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(shot)
			get_tree().quit()
			return
		"gif_loop", "gif_tree", "gif_shrink":
			# Escenas para los GIF del README: se graban con Movie Maker
			# (--write-movie carpeta/f.png --fixed-fps 20) y tools/make_gifs.py las arma.
			_gif_scene(pose)
		"machines", "machines2":
			# Todas las máquinas compradas, en la 4ª entrega mientras trabajan.
			gs.sorted_zone = [2000, 18000, 80000, 60000, 0, 0]
			for n in up.nodes:
				if int(n["zona"]) <= 5 and n["moneda"] == "Sueldo" and n["tipo"] != "goal":
					up.owned[int(n["id"])] = true
			_check_unlock()
			_recalc()
			_sync_world()
			hud.visible = false
			var pm := pile
			if pose == "machines":
				player.teleport(Vector3(pm.radius * 0.2, 0.1, pm.position.z + pm.radius + 7.5))
				player.set_look(Vector2(0.35, 0.12))
			else:
				player.teleport(Vector3(pm.radius + 2.5, 0.1, pm.position.z + 6.0))
				player.set_look(Vector2(0.5, 0.05))
	# --cam=x,z,giro,inclinación pone la cámara donde sea (para revisar rincones)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cam="):
			var c := a.substr(6).split_floats(",")
			player.teleport(Vector3(c[0], 0.1, c[1]))
			player.set_look(Vector2(c[2], c[3]))
		elif a.begins_with("--pick="):
			_set_pick(int(a.substr(7)))
		elif a == "--nohud":
			hud.visible = false
		elif a == "--order":
			get_tree().create_timer(0.3).timeout.connect(_new_order)
		elif a == "--photo":
			get_tree().create_timer(1.5).timeout.connect(_photo)
		elif a == "--noach":
			_ach_showing = true  # capturas para la tienda: sin avisos de logro
	_update_hud()
	if wait > 0.0 and pose != "intro":
		await get_tree().create_timer(wait).timeout
	for i in (2 if pose == "storm" else 70):
		await get_tree().process_frame
	print("FPS ", Engine.get_frames_per_second(), " · dibujadas ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " primitivas")
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot)
	get_tree().quit()


var _sim_t := 0.0


## Escenas actuadas para los GIF de la documentación (corren solas, sin input).
##  - gif_loop: agarrar de la montaña tres veces y colgar en el tablero de las planas.
##  - gif_tree: la libreta abierta comprando mejoras: el árbol se va ramificando.
##  - gif_shrink: las máquinas ordenan a toda velocidad y la montaña baja.
func _gif_scene(pose: String) -> void:
	var w := func(s: float): await get_tree().create_timer(s).timeout
	match pose:
		"gif_loop":
			_set_pick(0)
			var pg := pile
			var a_pos := Vector3(0, 0.1, pg.position.z + pg.radius + 1.6)
			var a_look := Vector2(0, -0.22)
			var b0: Board = boards[0]
			var b_pos := b0.global_position + Vector3(3.2, 0, 0.9)
			var b_look := Vector2(PI / 2.0 - 0.22, -0.08)
			player.teleport(a_pos)
			player.set_look(a_look)
			await w.call(0.6)
			for i in 3:
				_grab(pile)
				await w.call(0.55)
			var tw := create_tween()
			tw.tween_method(func(t: float):
				var e := ease(t, -2.0)
				player.teleport(a_pos.lerp(b_pos, e))
				player.set_look(a_look.lerp(b_look, e)), 0.0, 1.0, 1.3)
			await tw.finished
			await w.call(0.3)
			_hang(b0)
		"gif_tree":
			gs.money = 1.0e12
			_toggle_panel()
			panel.branch = "Árbol"
			panel.refresh()
			await w.call(0.8)
			for i in 60:
				var can := buyable_in("")
				if can.is_empty():
					break
				can.sort_custom(func(x, y): return float(x["costo"]) < float(y["costo"]))
				try_buy(int(can[0]["id"]), true)
				if i % 6 == 5:
					panel._center_tree = true
				panel.refresh()
				await w.call(0.18)
		"gif_shrink":
			hud.visible = true
			player.teleport(_spawn_point(0) + Vector3(0, 0, 1.5))
			player.set_look(Vector2(0, 0.12))
			_ach_showing = true
			await w.call(0.8)
			for i in 45:
				_auto_sort(20000, 0.15)
				_update_hud()
				await w.call(0.15)


## Simulación de una partida (--sim): un jugador que va y viene de la montaña y compra
## siempre la mejora más barata que puede. Sirve para revisar el ritmo de las entregas.
func _simulate() -> void:
	overlay.visible = false
	started = true
	instant_delivery = true
	_sim_t = 0.0
	var last_unlock := gs.unlocked
	var log := PackedStringArray()
	log.append("tiempo   entrega  mejoras  mano  /min auto   dinero")
	var report := func(tag: String):
		log.append("%7s  %-7s  %7d  %4d  %9s  %s" % [_fmt_time(_sim_t), tag, up.owned.size(), hand_cap(), fmt(int(auto_rate())), fmt(int(gs.money))])
	while _sim_t < 40.0 * 3600.0 and not gs.finished:
		# un viaje: agarrar hasta llenar la mano, caminar al tablero, colgar y volver
		var z := gs.unlocked - 1
		while z > 0 and pile_remaining(z) <= 0:
			z -= 1
		var k := mini(hand_cap(), maxi(0, pile_remaining(z)))
		var clicks := ceili(float(hand_cap()) / maxf(kpc(), 0.01))
		var trip := clicks * grab_cooldown() + 2.0 * 11.0 / maxf(player.speed, 0.1) + 1.2
		if not gs.pending_mystery.is_empty():
			_open_chest(gs.pending_mystery.pop_front(), true)
		if k > 0:
			combo = k
			gs.sorted_zone[z] = int(gs.sorted_zone[z]) + k
			gs.money += k * pay_base() * rare_ev()
			combo = 0
			_after_sorted(z)
		_tick_auto(trip)
		_sim_t += trip
		gs.play_time = _sim_t
		# comprar: primero lo que cuesta Recuerdos, luego lo más barato en dinero
		var bought := true
		while bought:
			bought = false
			var best = null
			for n in up.nodes:
				if node_state(n) != UpgradePanel.BUY:
					continue
				if n["moneda"] == "Recuerdos":
					best = n
					break
				if best == null or float(n["costo"]) < float(best["costo"]):
					best = n
			if best != null:
				try_buy(int(best["id"]))
				bought = true
		if gs.unlocked != last_unlock:
			last_unlock = gs.unlocked
			report.call("#%d" % gs.unlocked)
		if k == 0 and auto_rate() <= 0.0 and gs.pending_mystery.is_empty():
			log.append("ATASCADO en la entrega %d" % gs.unlocked)
			break
	report.call("FIN" if gs.finished else "corte")
	print("\n".join(log))
	get_tree().quit()

func _selftest() -> void:
	overlay.visible = false
	started = true
	var fails: PackedStringArray = []

	if up.nodes.size() != 300: fails.append("300 mejoras")
	# agarrar y colgar
	_grab(pile)
	if not (hand.size() == 1 and taken[0] == 1): fails.append("agarrar 1")
	var t := hand[0].x
	var wrong: Board = boards[0] if t != 0 else boards[1]
	var right: Board = boards[t]
	_hang(wrong)
	if not (hand.size() == 1 and combo == 0): fails.append("tablero equivocado")
	_hang(right)
	await get_tree().create_timer(0.5).timeout
	if not (gs.total_sorted() == 1 and hand.is_empty() and taken[0] == 0): fails.append("colgar 1")
	if gs.money < 0.9: fails.append("cobrar")
	# comprar una mejora
	gs.money = 1000.0
	var n1 := up.get_node_data(1)
	if node_state(n1) != UpgradePanel.BUY: fails.append("mejora 1 comprable")
	try_buy(1)
	if not (up.is_owned(1) and absf(float(st["vel"]) - float(n1["valor"])) < 0.001): fails.append("efecto vel")
	if node_state(n1) != UpgradePanel.OWNED: fails.append("estado comprada")
	# llave misteriosa y baúl
	gs.sorted_zone[0] = 700
	_after_sorted(0)
	if not gs.pending_mystery.has(0): fails.append("aparece misteriosa")
	grab_cd = 0.0
	_grab(pile)
	if not (hand.size() >= 1 and hand[0].x == KF.MYSTERY): fails.append("agarrar misteriosa")
	_hang(boards[0])
	await get_tree().create_timer(0.5).timeout
	if gs.recuerdos != 1: fails.append("baúl da recuerdo (%d)" % gs.recuerdos)
	# terminar el primer tramo (ya no hay entregas: el cuarto está completo)
	hand.clear()
	gs.sorted_zone[0] = Zones.size(0)
	_after_sorted(0)
	if not gs.zones_done[0] or stage_boards().size() != 5: fails.append("tramo 1 / 5 tableros")
	# automatización
	for n in up.nodes:
		if n["tipo"] == "auto" and int(n["zona"]) <= 3:
			up.owned[int(n["id"])] = true
	_recalc()
	var before := gs.total_sorted()
	var r := auto_rate()
	for i in 600:
		_tick_auto(0.1)
	var got := gs.total_sorted() - before
	if not (r > 0 and absf(got - r) < r * 0.05 + 2): fails.append("auto ~%d/min (hizo %d)" % [int(r), got])
	# guardar y cargar
	gs.save()
	gs.save()  # dos veces: la segunda reemplaza el archivo y deja la copia .bak
	var g2 = GameState.load_saved()
	if not (g2 != null and g2.total_sorted() == gs.total_sorted() and g2.recuerdos == gs.recuerdos): fails.append("guardar/cargar")
	GameState.delete_save()
	# fuera de línea: una hora fuera = media hora de máquinas, sin terminar la entrega
	var b2 := gs.total_sorted()
	gs.saved_at = int(Time.get_unix_time_from_system()) - 3600
	_apply_offline()
	var off := gs.total_sorted() - b2
	var expect := mini(int(r * 30.0), Zones.size(gs.unlocked - 1))
	if off <= 0 or off > int(r * 30.0 * 1.002) + 2: fails.append("fuera de línea (hizo %d, esperado ~%d)" % [off, expect])
	for z in gs.unlocked:
		if pile_remaining(z) < 1 and not gs.zones_done[z]: fails.append("fuera de línea vació la montaña %d" % z)
	Achievements.check(self)
	if not gs.achievements.has("mil") or not gs.achievements.has("entrega2"): fails.append("logros mil / entrega2")
	print("SELFTEST ", "OK" if fails.is_empty() else "FALLO: " + ", ".join(fails), " · ordenadas=", gs.total_sorted(), " auto/min=", int(r), " zona=", gs.unlocked, " recuerdos=", gs.recuerdos)
	get_tree().quit()
