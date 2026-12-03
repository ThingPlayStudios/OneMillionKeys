extends SceneTree
## Guarda los sonidos ambiente como .wav y muestra pico / volumen medio.
## Godot --headless --path . --script res://tools/audio_check.gd -- --out=carpeta

const Ambience = preload("res://scripts/ambience.gd")


func _init() -> void:
	var out := "user://"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	for pair in [["lluvia", Ambience.rain()], ["radio", Ambience.radio()], ["radio_vals", Ambience.station(1)], ["radio_cumbia", Ambience.station(2)], ["trueno", Ambience.thunder()]]:
		var w: AudioStreamWAV = pair[1]
		var d := w.data
		var peak := 0.0
		var sum := 0.0
		var n := d.size() / 2
		for i in n:
			var v := absf(d.decode_s16(i * 2) / 32768.0)
			peak = maxf(peak, v)
			sum += v * v
		print("%s: %.1f s  pico=%.2f  rms=%.3f" % [pair[0], n / float(w.mix_rate), peak, sqrt(sum / n)])
		w.save_to_wav(out.path_join(pair[0] + ".wav"))
	quit()
