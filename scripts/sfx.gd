extends Node
## Efectos de sonido generados por código (sin archivos). Reemplazables luego por sonidos reales.

const RATE := 22050
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last_play: Dictionary = {}


func _ready() -> void:
	var bus := AudioServer.get_bus_name(load("res://scripts/options_panel.gd").effects_bus())
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = bus
		add_child(p)
		_players.append(p)
	_streams["clink"] = _tone([2400.0, 3610.0, 5230.0], [0.5, 0.3, 0.15], 0.16, 38.0)
	_streams["grab"] = _jingle()
	_streams["error"] = _boing()
	_streams["bell"] = _tone([880.0, 1320.0, 1760.0, 2215.0], [0.45, 0.3, 0.2, 0.1], 1.3, 3.2)
	_streams["buy"] = _coin()
	_streams["door"] = _rumble()
	_streams["chest"] = _arp([523.25, 659.25, 783.99, 1046.5])
	_streams["note"] = _arp([783.99, 1046.5])
	_streams["switch"] = _click()
	_streams["lamp"] = _lamp()
	_streams["creak"] = _creak()
	_streams["purr"] = _purr()
	_streams["step"] = _step()
	_streams["page"] = _page()


## Hoja de libreta que se pasa: soplido de papel (ruido filtrado que sube y baja) con un roce al final.
func _page() -> AudioStreamWAV:
	var dur := 0.24
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	var lp1 := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := rng.randf_range(-1.0, 1.0)
		# pasa-banda: diferencia de dos pasa-bajos (se queda con el "shhh" del papel)
		var cut := 0.25 + 0.35 * t / dur
		lp1 = lerpf(lp1, x, cut)
		lp2 = lerpf(lp2, x, 0.04)
		var band := lp1 - lp2
		var env := sin(PI * clampf(t / dur, 0.0, 1.0))
		env = env * env
		var flick := exp(-maxf(0.0, t - dur * 0.78) * 60.0) * (1.0 if t > dur * 0.78 else 0.0)
		s[i] = band * (env * 0.9 + flick * 0.8) * 0.55
	return _wav(s)


## Ronroneo de gato: rumor grave que sube y baja con la respiración.
func _purr() -> AudioStreamWAV:
	var n := int(2.4 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.08)
		var pulse := 0.5 + 0.5 * sin(TAU * 26.0 * t)
		var breath := 0.55 + 0.45 * sin(TAU * 0.9 * t - PI / 2.0)
		var env := minf(1.0, t * 5.0) * minf(1.0, (2.4 - t) * 3.0)
		s[i] = (lp * 2.5 * pulse + sin(TAU * 52.0 * t) * 0.15 * pulse) * breath * env * 0.6
	return _wav(s)


## Paso en el cemento: golpe sordo de suela con un poquito de roce.
func _step() -> AudioStreamWAV:
	var n := int(0.16 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.18)
		var thud := sin(TAU * (95.0 - 40.0 * t / 0.16) * t) * exp(-t * 38.0)
		var scuff := lp * exp(-t * 22.0) * 0.6
		s[i] = (thud * 0.8 + scuff) * minf(1.0, t * 400.0) * 0.6
	return _wav(s)


## Interruptor de luz: dos chasquidos secos.
func _click() -> AudioStreamWAV:
	var n := int(0.12 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for h in [0.0, 0.035]:
			var dt: float = t - h
			if dt > 0.0:
				v += (rng.randf_range(-1.0, 1.0) * 0.7 + sin(TAU * 1800.0 * dt) * 0.4) * exp(-dt * 160.0)
		s[i] = v * 0.7
	return _wav(s)


## Foco que se enciende: "tunk" grave con zumbido corto.
func _lamp() -> AudioStreamWAV:
	var n := int(0.5 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var thump := sin(TAU * 70.0 * t) * exp(-t * 14.0) * 0.8
		var hum := (sin(TAU * 120.0 * t) * 0.25 + sin(TAU * 240.0 * t) * 0.12) * exp(-t * 5.0)
		s[i] = (thump + hum) * minf(1.0, t * 300.0) * 0.7
	return _wav(s)


## Bisagra de puerta vieja.
func _creak() -> AudioStreamWAV:
	var n := int(1.3 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 300.0 + 180.0 * sin(TAU * 0.7 * t) + 40.0 * sin(TAU * 13.0 * t)
		phase += TAU * f / RATE
		var grit := 0.5 + 0.5 * signf(sin(TAU * 31.0 * t))
		s[i] = (sin(phase) * 0.5 + sin(phase * 2.01) * 0.25) * grit * minf(1.0, t * 6.0) * exp(-t * 1.6) * 0.45
	return _wav(s)


## min_gap evita que un sonido muy repetido (automatización) sature.
func play(name: String, pitch := 1.0, volume_db := 0.0, min_gap := 0.0) -> void:
	if not _streams.has(name):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if min_gap > 0.0 and now - float(_last_play.get(name, -99.0)) < min_gap:
		return
	_last_play[name] = now
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[name]
	p.pitch_scale = pitch
	p.volume_db = volume_db
	p.play()


func _wav(s: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


func _tone(freqs: Array, amps: Array, dur: float, decay: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for k in freqs.size():
			v += float(amps[k]) * sin(TAU * float(freqs[k]) * t)
		var attack := minf(1.0, t * 400.0)
		s[i] = v * exp(-t * decay) * attack * 0.8
	return _wav(s)


func _jingle() -> AudioStreamWAV:
	var n := int(0.22 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var hits := []
	for h in 5:
		hits.append([rng.randf_range(0.0, 0.1), rng.randf_range(2600.0, 5200.0)])
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for h in hits:
			var dt: float = t - float(h[0])
			if dt > 0.0:
				v += sin(TAU * float(h[1]) * dt) * exp(-dt * 45.0) * 0.3
		s[i] = v
	return _wav(s)


func _boing() -> AudioStreamWAV:
	var n := int(0.32 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 210.0 - 110.0 * t / 0.32 + 18.0 * sin(TAU * 22.0 * t)
		phase += TAU * f / RATE
		s[i] = (0.6 * sin(phase) + 0.25 * signf(sin(phase))) * exp(-t * 7.0) * 0.55
	return _wav(s)


func _coin() -> AudioStreamWAV:
	var n := int(0.38 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var f := 987.77 if t < 0.07 else 1318.5
		var t0 := t if t < 0.07 else t - 0.07
		var sq := signf(sin(TAU * f * t)) * 0.25 + sin(TAU * f * t) * 0.35
		s[i] = sq * exp(-t0 * (30.0 if t < 0.07 else 9.0)) * 0.6
	return _wav(s)


func _rumble() -> AudioStreamWAV:
	var n := int(0.9 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.04)
		var creak := sin(TAU * (90.0 + 40.0 * sin(TAU * 3.0 * t)) * t) * 0.3
		s[i] = (lp * 2.2 + creak) * minf(1.0, t * 8.0) * exp(-t * 3.0) * 0.6
	return _wav(s)


func _arp(notes: Array) -> AudioStreamWAV:
	var step := 0.09
	var n := int((step * notes.size() + 0.5) * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for k in notes.size():
			var dt := t - k * step
			if dt > 0.0:
				v += (sin(TAU * float(notes[k]) * dt) * 0.5 + sin(TAU * float(notes[k]) * 2.0 * dt) * 0.15) * exp(-dt * 6.0)
		s[i] = v * 0.4
	return _wav(s)
