extends RefCounted
## Sonido ambiente generado por código y guardado en res://assets/gen/ (se arma con --gentex):
##  - lluvia sobre el techo de lámina (loop de 8 s)
##  - la radio de Mateo: un bolero viejo con guitarra punteada, bajo y una melodía, con
##    filtro de radio de bulbos y chisporroteo (loop de 20 s)

const RATE := 22050
const GEN_DIR := "res://assets/gen/"


static func rain() -> AudioStreamWAV:
	return _cached("amb_rain", _make_rain)


static func radio() -> AudioStreamWAV:
	return _cached("amb_radio", _make_radio)


static func thunder() -> AudioStreamWAV:
	var w := _cached("amb_thunder", _make_thunder)
	w.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return w


## Trueno lejano: un golpe grave y un retumbo que se va apagando (5 s, sin loop).
static func _make_thunder() -> AudioStreamWAV:
	var n := 5 * RATE
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var lp1 := 0.0
	var lp2 := 0.0
	var crack := 0.0
	for i in n:
		var t := float(i) / RATE
		var w := rng.randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, w, 0.02)
		lp2 = lerpf(lp2, lp1, 0.05)
		crack = lerpf(crack, w, 0.25)
		# rachas: el retumbo sube y baja como si rodara por el cielo
		var roll := 0.55 + 0.45 * sin(TAU * 0.9 * t + sin(TAU * 0.37 * t) * 2.0)
		var env := minf(1.0, t * 3.0) * exp(-t * 0.75)
		var hit := crack * exp(-t * 9.0) * 0.6
		s[i] = (lp2 * 9.0 * roll * env + hit) * 0.9
	return _wav(s)


static func _cached(name: String, maker: Callable) -> AudioStreamWAV:
	var path := GEN_DIR + name + ".res"
	if ResourceLoader.exists(path):
		var r = load(path)
		if r is AudioStreamWAV:
			return r
	var w: AudioStreamWAV = maker.call()
	if not OS.has_feature("template"):
		DirAccess.make_dir_recursive_absolute(GEN_DIR)
		ResourceSaver.save(w, path)
	return w


static func _wav(s: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = s.size()
	return w


# ------------------------------------------------------------------ lluvia

static func _make_rain() -> AudioStreamWAV:
	var n := 8 * RATE
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1961
	# Fondo: ruido rosado suave (lluvia lejana)
	var b0 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	for i in n:
		var w := rng.randf_range(-1.0, 1.0)
		b0 = 0.99765 * b0 + w * 0.099
		b1 = 0.963 * b1 + w * 0.2965
		b2 = 0.57 * b2 + w * 1.0527
		s[i] = (b0 + b1 + b2 + w * 0.1848) * 0.05
	# Gotas sobre la lámina: "tics" metálicos cortos
	for k in 2600:
		var at := rng.randi_range(0, n - 1)
		var f := rng.randf_range(1800.0, 5200.0)
		var amp := rng.randf_range(0.02, 0.09)
		var dec := rng.randf_range(180.0, 420.0)
		for j in 300:
			var idx := (at + j) % n
			var t := float(j) / RATE
			s[idx] += sin(TAU * f * t) * amp * exp(-t * dec)
	# Goteras gordas de vez en cuando
	for k in 40:
		var at := rng.randi_range(0, n - 1)
		var f := rng.randf_range(500.0, 900.0)
		for j in 1500:
			var idx := (at + j) % n
			var t := float(j) / RATE
			s[idx] += sin(TAU * (f + 400.0 * exp(-t * 40.0)) * t) * 0.12 * exp(-t * 30.0)
	# Fundido circular para que el loop no haga "clic"
	var fade := int(0.05 * RATE)
	for i in fade:
		var a := float(i) / fade
		s[i] = s[i] * a + s[n - fade + i] * (1.0 - a)
	return _wav(s.slice(0, n - fade))


# ------------------------------------------------------------------ la radio

const A3 := 220.0


static func _note(semi: int) -> float:
	return A3 * pow(2.0, semi / 12.0)


## Guitarra punteada (Karplus-Strong) sumada en `out` desde `start`.
static func _pluck(out: PackedFloat32Array, start: int, freq: float, amp: float, dur: float, rng: RandomNumberGenerator, bright := 0.5) -> void:
	var period := maxi(2, int(RATE / freq))
	var buf := PackedFloat32Array()
	buf.resize(period)
	for i in period:
		buf[i] = rng.randf_range(-1.0, 1.0)
	var n := mini(int(dur * RATE), out.size() - start)
	var idx := 0
	var prev := 0.0
	for i in n:
		var cur := buf[idx]
		var nxt := buf[(idx + 1) % period]
		var v := (cur * (0.5 + bright * 0.5) + nxt * (0.5 - bright * 0.5)) * 0.996
		buf[idx] = v
		idx = (idx + 1) % period
		prev = v
		out[start + i] += prev * amp


## Voz suave (como un violín de radio) con vibrato.
static func _voice(out: PackedFloat32Array, start: int, freq: float, amp: float, dur: float) -> void:
	var n := mini(int(dur * RATE), out.size() - start)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var vib := 1.0 + 0.006 * sin(TAU * 5.5 * t) * minf(1.0, t * 3.0)
		ph += TAU * freq * vib / RATE
		var env := minf(1.0, t * 12.0) * minf(1.0, (dur - t) * 8.0)
		out[start + i] += (sin(ph) * 0.7 + sin(ph * 2.0) * 0.22 + sin(ph * 3.0) * 0.08) * amp * env


static func _make_radio() -> AudioStreamWAV:
	var bpm := 92.0
	var beat := 60.0 / bpm
	var bars := 8
	var n := int(bars * 4 * beat * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 74
	# Acordes (semitonos desde A3): Am Dm E7 Am | F G C E7
	var chords := [
		[0, 3, 7], [5, 8, 12], [7, 11, 14, 17], [0, 3, 7],
		[-4, 0, 3], [-2, 2, 5], [3, 7, 10], [7, 11, 14, 17],
	]
	var roots := [0, 5, 7, 0, -4, -2, 3, 7]
	# Melodía (semitonos, duración en tiempos) por compás
	var melody := [
		[[12, 1.5], [10, 0.5], [12, 1.0], [15, 1.0]],
		[[17, 2.0], [15, 1.0], [12, 1.0]],
		[[14, 1.5], [12, 0.5], [11, 1.0], [8, 1.0]],
		[[12, 3.0], [-99, 1.0]],
		[[15, 1.5], [12, 0.5], [8, 1.0], [12, 1.0]],
		[[14, 1.5], [10, 0.5], [7, 1.0], [10, 1.0]],
		[[15, 1.0], [14, 1.0], [12, 1.0], [10, 1.0]],
		[[11, 2.0], [14, 1.0], [-99, 1.0]],
	]
	for bar in bars:
		var t0 := bar * 4 * beat
		var ch: Array = chords[bar]
		# bajo en 1 y 3 (bolero: 1, "y" del 2, 3)
		for bt: float in [0.0, 1.5, 2.0]:
			var semi: int = roots[bar] - 12 + (7 if bt == 2.0 else 0)
			_pluck(s, int((t0 + bt * beat) * RATE), _note(semi), 0.5, beat * 1.4, rng, 0.2)
		# guitarra: arpegio en corcheas
		for e in 8:
			var semi: int = ch[[0, 1, 2, 1, 0, 2, 1, 2][e] % ch.size()]
			_pluck(s, int((t0 + e * beat * 0.5) * RATE), _note(semi), 0.22, beat * 1.2, rng, 0.6)
		# melodía
		var mt := t0
		for nd in melody[bar]:
			var dur: float = nd[1] * beat
			if int(nd[0]) > -99:
				_voice(s, int(mt * RATE), _note(int(nd[0])), 0.16, dur * 0.95)
			mt += dur
	# Radio de bulbos: pasa-banda (quita graves y agudos), saturación suave, chisporroteo y zumbido
	var lp := 0.0
	var hp_prev_in := 0.0
	var hp := 0.0
	for i in n:
		var x := s[i]
		lp += (x - lp) * 0.35            # corta agudos (~2.5 kHz)
		hp = 0.97 * (hp + lp - hp_prev_in)  # corta graves (~100 Hz)
		hp_prev_in = lp
		var y := tanh(hp * 1.6) * 0.55
		if rng.randf() < 0.0009:
			y += rng.randf_range(-0.25, 0.25)
		y += rng.randf_range(-0.012, 0.012)
		y += sin(TAU * 60.0 * i / RATE) * 0.008
		s[i] = y
	return _wav(s)
