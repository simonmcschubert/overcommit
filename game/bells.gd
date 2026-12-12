class_name Bells
extends Node

const RATE := 22050
var enabled := true
var notes := {}
var last_strike := 0

func play(note: int, gain: float = -12.0, strike := false) -> void:
	if not enabled:
		return
	if strike:
		var now := Time.get_ticks_msec()
		if now - last_strike < 150:
			return
		last_strike = now
	if not notes.has(note):
		notes[note] = _tone(note)
	var player := AudioStreamPlayer.new()
	player.volume_db = gain
	player.stream = notes[note]
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()

func _tone(hz: int) -> AudioStreamWAV:
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	var bytes := PackedByteArray()
	var samples := RATE * 2 if hz < 400 else RATE / 2
	bytes.resize(samples * 2)
	for i in samples:
		var t := float(i) / RATE
		var phase := t * TAU * hz
		var decay := exp(-7.0 * i / samples)
		var tone := sin(phase) + 0.46 * sin(phase * 2.013) + 0.18 * sin(phase * 3.96)
		bytes.encode_s16(i * 2, int(tone * decay * minf(t * 400, 1) * 16700))
	wave.data = bytes
	return wave
