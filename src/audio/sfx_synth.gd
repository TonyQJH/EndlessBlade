class_name EBSfxSynth
extends Node

## High-definition procedural 16-bit PCM SFX synthesizer (zero external audio files needed).
## Synthesizes metallic Parry ring, Sword Whoosh, Flesh/Armor Impact, Shield Thud/Crack,
## Dodge Whoosh, Spell Chime, Coin Clink, Stone Footsteps, and Dark Citadel Wind!

const MIX_RATE: int = 22050
var enabled: bool = true
var sfx_volume_db: float = -4.0

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0

func _ready() -> void:
	for _i in range(8):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_build_all_sounds()

func play(sound_name: String, pitch_jitter: float = 0.06) -> void:
	if not enabled or not _streams.has(sound_name) or _players.is_empty():
		return
	var p: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = _streams[sound_name]
	p.volume_db = sfx_volume_db
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	p.play()

func _build_all_sounds() -> void:
	_streams["parry"] = _synth_parry()
	_streams["slash"] = _synth_whoosh(0.16, 420.0, 140.0)
	_streams["hit"] = _synth_impact(0.18, 130.0)
	_streams["combo"] = _synth_impact(0.32, 92.0)
	_streams["block"] = _synth_shield(false)
	_streams["shield_break"] = _synth_shield(true)
	_streams["dodge"] = _synth_whoosh(0.18, 260.0, 95.0)
	_streams["spell"] = _synth_spell()
	_streams["coin"] = _synth_coin()
	_streams["footstep"] = _synth_impact(0.08, 72.0)

func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v: int = clampi(int(round(samples[i] * 32767.0)), -32768, 32767)
		bytes.encode_s16(i * 2, v)
	wav.data = bytes
	return wav

## Resonant dual-harmonic forged steel clang!
func _synth_parry() -> AudioStreamWAV:
	var dur: float = 0.42
	var n: int = int(dur * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var env: float = exp(-t * 9.5)
		var ring: float = (
			sin(TAU * 1380.0 * t) * 0.45
			+ sin(TAU * 2210.0 * t + sin(TAU * 430.0 * t) * 1.4) * 0.35
			+ sin(TAU * 3690.0 * t) * 0.22
		)
		var burst: float = randf_range(-1.0, 1.0) * exp(-t * 48.0) * 0.55
		buf[i] = clampf((ring * env + burst) * 0.85, -1.0, 1.0)
	return _make_wav(buf)

func _synth_whoosh(dur: float, f_start: float, f_end: float) -> AudioStreamWAV:
	var n: int = int(dur * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	for i in range(n):
		var p: float = float(i) / float(n)
		var env: float = sin(p * PI)
		var cut: float = lerpf(f_start, f_end, p) / float(MIX_RATE)
		lp += (randf_range(-1.0, 1.0) - lp) * clampf(cut * 5.0, 0.02, 0.65)
		buf[i] = clampf(lp * env * 1.4, -1.0, 1.0)
	return _make_wav(buf)

func _synth_impact(dur: float, base_hz: float) -> AudioStreamWAV:
	var n: int = int(dur * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var env: float = exp(-t * (14.0 if dur > 0.2 else 24.0))
		var freq: float = base_hz * exp(-t * 6.0) + 36.0
		var body: float = sin(TAU * freq * t) * 0.72
		var crunch: float = randf_range(-1.0, 1.0) * exp(-t * 36.0) * 0.45
		buf[i] = clampf((body * env + crunch), -1.0, 1.0)
	return _make_wav(buf)

func _synth_shield(cracked: bool) -> AudioStreamWAV:
	var dur: float = 0.36 if cracked else 0.22
	var n: int = int(dur * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var env: float = exp(-t * (7.5 if cracked else 16.0))
		var thud: float = sin(TAU * (98.0 if not cracked else 180.0) * t) * 0.55
		var clang: float = sin(TAU * (520.0 if not cracked else 910.0) * t) * 0.25
		var crack_n: float = (randf_range(-1.0, 1.0) * exp(-t * 14.0) * 0.6) if cracked else 0.0
		buf[i] = clampf((thud + clang) * env + crack_n, -1.0, 1.0)
	return _make_wav(buf)

func _synth_spell() -> AudioStreamWAV:
	var dur: float = 0.48
	var n: int = int(dur * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var env: float = sin(minf(1.0, t / 0.08) * PI * 0.5) * exp(-t * 4.5)
		var s: float = (
			sin(TAU * (523.25 + t * 180.0) * t) * 0.40
			+ sin(TAU * (783.99 + t * 240.0) * t) * 0.32
			+ sin(TAU * 1046.5 * t) * 0.22
		)
		buf[i] = clampf(s * env, -1.0, 1.0)
	return _make_wav(buf)

func _synth_coin() -> AudioStreamWAV:
	var dur: float = 0.24
	var n: int = int(dur * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var f: float = 1760.0 if t < 0.06 else 2349.3
		var env: float = exp(-(t if t < 0.06 else t - 0.06) * 18.0)
		buf[i] = clampf(sin(TAU * f * t) * env * 0.65, -1.0, 1.0)
	return _make_wav(buf)
