extends Node
## All sound is made in code when the game starts, so there are no audio files.

const RATE: int = 22050

var _sounds: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next: int = 0


func _ready() -> void:
	# name: start pitch, end pitch, seconds, noise share, loudness
	_sounds["chop"] = _tone(210.0, 90.0, 0.13, 0.55, 0.6)
	_sounds["swing"] = _tone(500.0, 180.0, 0.10, 0.9, 0.22)
	_sounds["hurt"] = _tone(260.0, 80.0, 0.25, 0.35, 0.7)
	_sounds["craft"] = _tone(420.0, 840.0, 0.16, 0.0, 0.4)
	_sounds["build"] = _tone(150.0, 110.0, 0.22, 0.5, 0.8)
	_sounds["eat"] = _tone(300.0, 220.0, 0.12, 0.6, 0.4)
	_sounds["drink"] = _tone(500.0, 760.0, 0.16, 0.1, 0.35)
	_sounds["fire"] = _tone(140.0, 260.0, 0.30, 0.8, 0.35)
	_sounds["poof"] = _tone(180.0, 60.0, 0.32, 0.85, 0.5)
	_sounds["rumble"] = _tone(55.0, 38.0, 2.2, 0.55, 0.9)
	_sounds["boom"] = _tone(95.0, 32.0, 0.8, 0.6, 1.0)
	_sounds["thunder"] = _tone(120.0, 30.0, 1.6, 0.85, 1.0)
	_sounds["drum"] = _tone(130.0, 62.0, 0.5, 0.12, 1.0)
	_sounds["hammer"] = _tone(700.0, 320.0, 0.07, 0.35, 0.5)
	_sounds["splash"] = _tone(300.0, 90.0, 0.7, 0.95, 0.6)
	_sounds["dash"] = _tone(260.0, 620.0, 0.12, 0.8, 0.25)
	_sounds["combo"] = _tune([659.0, 880.0], 0.09)
	_sounds["click"] = _tone(660.0, 720.0, 0.05, 0.0, 0.3)
	_sounds["found"] = _tune([523.0, 659.0, 784.0, 1047.0], 0.11)
	_sounds["win"] = _tune([523.0, 659.0, 784.0, 659.0, 784.0, 1047.0, 1319.0], 0.17)
	_sounds["lose"] = _tune([392.0, 349.0, 311.0, 233.0], 0.28)
	for i: int in range(10):
		var v: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(v)
		_voices.append(v)
	var sea: AudioStreamPlayer = AudioStreamPlayer.new()
	sea.stream = _waves()
	sea.volume_db = -17.0
	add_child(sea)
	sea.play()


func play(sound: String, volume_db: float = 0.0) -> void:
	if not _sounds.has(sound):
		return
	var v: AudioStreamPlayer = _voices[_next]
	_next = (_next + 1) % _voices.size()
	v.stream = _sounds[sound]
	v.volume_db = volume_db - 5.0
	v.pitch_scale = randf_range(0.93, 1.07) if sound != "win" and sound != "lose" else 1.0
	v.play()


func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i: int in range(samples.size()):
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	return wav


func _tone(from: float, to: float, seconds: float, noise: float, loud: float) -> AudioStreamWAV:
	var n: int = int(seconds * RATE)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var phase: float = 0.0
	var soft: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		phase += TAU * lerpf(from, to, t) / float(RATE)
		soft = lerpf(soft, randf_range(-1.0, 1.0), 0.35)
		var fade: float = minf(float(i) / 90.0, 1.0) * (1.0 - t) * (1.0 - t)
		out[i] = (sin(phase) * (1.0 - noise) + soft * noise * 1.6) * fade * loud
	return _wav(out)


func _tune(notes: Array, step: float) -> AudioStreamWAV:
	var each: int = int(step * RATE)
	var n: int = each * (notes.size() + 3)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	for k: int in range(notes.size()):
		var pitch: float = notes[k]
		for i: int in range(each * 4):
			var at: int = k * each + i
			if at >= n:
				break
			var t: float = float(i) / float(RATE)
			var fade: float = minf(t * 80.0, 1.0) * exp(-t * 5.0)
			out[at] += (sin(TAU * pitch * t) + 0.3 * sin(TAU * pitch * 2.0 * t)) * fade * 0.28
	return _wav(out)


func _waves() -> AudioStreamWAV:
	var n: int = RATE * 8
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var soft: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		soft = lerpf(soft, randf_range(-1.0, 1.0), 0.12)
		out[i] = soft * (0.35 + 0.65 * pow(sin(TAU * t) * 0.5 + 0.5, 2.0)) * 1.6
	var wav: AudioStreamWAV = _wav(out)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav
