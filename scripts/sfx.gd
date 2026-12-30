extends Node
class_name GameSfx

## Tiny synthesised sound effects. No audio files are needed.

const MIX_RATE := 22050
const VOICES := 6

var _players: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _cache: Dictionary = {}


func _ready() -> void:
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		player.volume_db = -5.0
		add_child(player)
		_players.append(player)

	_cache["pickup"] = _make_notes([880.0, 1108.73, 1318.51, 1567.98], 0.065, 0.26, 0.42)
	_cache["complete"] = _make_notes([659.25, 783.99, 987.77, 1174.66, 1567.98], 0.075, 0.34, 0.48)
	_cache["denied"] = _make_notes([246.94, 196.0], 0.1, 0.2, 0.3, 0.12)
	_cache["start"] = _make_notes([392.0, 523.25, 659.25, 783.99], 0.085, 0.38, 0.38)
	_cache["jump"] = _make_notes([392.0, 587.33], 0.045, 0.1, 0.14)
	_cache["land"] = _make_notes([110.0, 73.42], 0.04, 0.1, 0.2, 0.3)
	_cache["win"] = _make_notes([523.25, 659.25, 783.99, 1046.5, 1318.51, 1567.98, 2093.0], 0.11, 0.5, 0.45)
	_cache["lose"] = _make_notes([392.0, 329.63, 261.63, 196.0], 0.18, 0.42, 0.34, 0.2)
	_cache["click"] = _make_notes([660.0, 880.0], 0.035, 0.09, 0.22)
	_cache["door"] = _make_notes([196.0, 164.81, 146.83], 0.075, 0.2, 0.26, 0.5)


func play(sound: String, pitch: float = 1.0) -> void:
	if not _cache.has(sound):
		return
	var player := _players[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES
	player.stream = _cache[sound]
	player.pitch_scale = pitch
	player.play()


func play_pickup(found: int) -> void:
	play("pickup", 1.0 + 0.055 * float(found - 1))


func _make_notes(freqs: Array, step: float, note_length: float, volume: float,
		harmonic: float = 0.28) -> AudioStreamWAV:
	var total := step * float(freqs.size() - 1) + note_length + 0.04
	var sample_count := int(total * MIX_RATE)
	var mix := PackedFloat32Array()
	mix.resize(sample_count)
	for n in freqs.size():
		var freq: float = float(freqs[n])
		var start := int(float(n) * step * MIX_RATE)
		var length := int(note_length * MIX_RATE)
		var phase := 0.0
		for i in length:
			var idx := start + i
			if idx >= sample_count:
				break
			var t := float(i) / float(length)
			phase += TAU * freq / float(MIX_RATE)
			var env := minf(1.0, t * 45.0) * pow(1.0 - t, 1.65)
			var tone := sin(phase) + harmonic * sin(phase * 2.0) + 0.1 * harmonic * sin(phase * 3.0)
			mix[idx] += tone * env * volume

	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in sample_count:
		var v := int(clampf(mix[i], -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav
