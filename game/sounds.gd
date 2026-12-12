class_name Sounds
extends Node

const RATE := 22050
var enabled := true
var samples := {}
var last_strike := 0

func play(note: int, gain: float = -12.0, strike := false) -> void:
	if not enabled:
		return
	if strike:
		var now := Time.get_ticks_msec()
		if now - last_strike < 150:
			return
		last_strike = now
	if not samples.has(note):
		samples[note] = _tap(note)
	var player := AudioStreamPlayer.new()
	player.volume_db = gain
	player.stream = samples[note]
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()

func _tap(hz: int) -> AudioStreamWAV:
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	# A short pitch drop and a dry attack, like a tap on wood.
	var bytes := PackedByteArray()
	bytes.resize(RATE / 5 * 2)
	for i in RATE / 5:
		var t := float(i) / RATE
		var phase := TAU * hz * (t + 0.009 * (1.0 - exp(-90.0 * t)))
		var signal_value := sin(phase) * exp(-34.0 * t) + 0.35 * sin(phase * 3.0) * exp(-150.0 * t)
		bytes.encode_s16(i * 2, int(signal_value * 19000))
	wave.data = bytes
	return wave
