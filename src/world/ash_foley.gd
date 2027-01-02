extends Node

## The duel mixer owns the score and its voice assignment. Borrow its
## read-only clips, never its players: skipping during a cutscene must be
## able to stop just this reel, even before the next mixer tick.
const RATE := 22050
const GAP := 0.36
const ANSWER := 1.32
const SCORES := {
	"intro": ["toll", "blade_draw"],
	"sacrifice": ["blade_draw", "surge", "toll"],
	"gatekeeper": ["toll"],
	"king_rise": ["blade_draw", "impact_drop"],
	"return": ["blade_draw", "surge", "toll"],
	"pledge": ["blade_draw", "surge", "toll"],
	"crown": ["console", "hologram", "toll"],
	"altar": ["blade_draw", "surge", "hologram"],
	"vault_open": ["surge", "hologram"],
	"mech_drop": ["hologram", "impact_drop"],
	"mech_eject": ["power_down", "blade_draw"],
	"release": ["surge", "power_down", "toll"],
}
static var _bank: Dictionary[String, AudioStreamWAV] = {}
var voice := EBSfxSynth.DuelVoice.new()
var _game: Node
var _players: Array[AudioStreamPlayer] = []
var _levels: Array[float] = []
var _next := 0
var _effects := -80.0

func setup(game: Node, chapter: String) -> void:
	_game = game
	add_child(voice)
	for i in 6:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)
		_levels.append(0.0)
	mix()
	if _effects > -79.9:
		for key: String in SCORES.get(chapter, ["toll"]):
			if not _bank.has(key):
				_bank[key] = _cast(key)

func cast(id: String, skin: String) -> void:
	voice.assign({"id": id, "is_boss": true}, skin)

func mix() -> void:
	var muted: bool = _game.sfx.muted or _game._settings.muted
	var amount := 0.0 if muted else float(_game._settings.effects) / 100.0
	voice.gain_db = minf(_game.sfx.voice.gain_db, linear_to_db(maxf(0.0001, float(_game._settings.voice) / 100.0)))
	voice.silent = muted or voice.gain_db <= -79.9
	if voice.silent and voice.playing:
		voice.stop()
	var gain := minf(_game.sfx._effects_db, linear_to_db(clampf(amount, 0.0001, 1.0)))
	if _effects == gain:
		return
	_effects = gain
	for i in _players.size():
		if gain <= -79.9:
			_players[i].stop()
		else:
			_players[i].volume_db = gain + _levels[i]

func cue(key: String, db := -7.0, pitch := 1.0) -> void:
	if _effects <= -79.9:
		return
	var clip: AudioStream = _game.sfx._streams.get(key)
	if key in ["tap", "answer", "surge", "toll", "hologram", "console", "impact_drop", "power_down", "blade_draw"]:
		if not _bank.has(key):
			_bank[key] = _cast(key)
		clip = _bank[key]
	if not clip:
		return
	var player := _players[_next]
	_levels[_next] = db
	_next = (_next + 1) % _players.size()
	player.stream = clip
	player.volume_db = db + _effects
	player.pitch_scale = pitch
	player.play()

func stop() -> void:
	voice.clear_scene()
	voice.stream = null
	for player in _players:
		player.stop()
		player.stream = null

func _exit_tree() -> void:
	stop()

## Procedural foley beds for medieval steel, bronze bells, ancient tech
## consoles, holographic resonance and seismic leaps. Private RNG only.
static func _cast(key: String) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3781 + key.hash()
	var length := 1.4
	match key:
		"toll": length = 4.2
		"surge": length = 3.2
		"hologram": length = 3.8
		"console": length = 1.0
		"impact_drop": length = 1.6
		"power_down": length = 2.6
		"blade_draw": length = 1.1
		"answer": length = 1.7
		"tap": length = 0.28
	var count := roundi(RATE * length)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var low := 0.0
	var mid := 0.0
	for i in count:
		var t := float(i) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		var wave := 0.0
		match key:
			"toll":
				var hum := 0.20 * sin(TAU * 73.4 * t) + 0.16 * sin(TAU * 74.1 * t)
				var body := 0.22 * sin(TAU * 147.1 * t) + 0.14 * sin(TAU * 176.5 * t) + 0.08 * sin(TAU * 296.2 * t)
				var edge := 0.08 * sin(TAU * 419.2 * t) + 0.06 * sin(TAU * 617.4 * t)
				wave = hum * exp(-t * 0.85) + body * exp(-t * 1.42) + edge * exp(-t * 3.1)
			"hologram":
				var env := smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(length - 0.85, length, t))
				var shimmer := 0.5 + 0.5 * sin(TAU * 3.2 * t)
				wave = env * (0.18 * sin(TAU * 164.8 * t) + 0.14 * sin(TAU * 329.6 * t)
					+ 0.11 * sin(TAU * 494.4 * t + 0.4 * sin(TAU * 4.5 * t))
					+ 0.07 * shimmer * sin(TAU * 880.0 * t) + 0.04 * sin(TAU * 1318.5 * t))
			"console":
				var b1 := exp(-t * 9.0) * sin(TAU * 587.3 * t)
				var b2 := (0.0 if t < 0.14 else exp(-(t - 0.14) * 8.5) * sin(TAU * 880.0 * (t - 0.14)))
				var b3 := (0.0 if t < 0.28 else exp(-(t - 0.28) * 6.0) * sin(TAU * 1174.6 * (t - 0.28)))
				wave = 0.28 * b1 + 0.26 * b2 + 0.30 * b3
			"surge":
				low = lerpf(low, noise, 0.03)
				var rise := smoothstep(0.0, 0.45, t) * exp(-maxf(0.0, t - 0.45) * 1.15)
				var freq := 82.0 + 190.0 * smoothstep(0.0, 1.1, t)
				wave = rise * (0.34 * sin(TAU * freq * t) + 0.22 * sin(TAU * freq * 2.01 * t) + 0.45 * low)
			"impact_drop":
				low = lerpf(low, noise, 0.045)
				var thud := 0.55 * sin(TAU * (105.0 * exp(-t * 6.5) + 34.0) * t) * exp(-t * 3.8)
				var clang := (0.18 * sin(TAU * 312.0 * t) + 0.12 * sin(TAU * 529.0 * t)) * exp(-t * 9.5)
				wave = thud + clang + 0.38 * low * exp(-t * 5.2)
			"power_down":
				var sweep := 420.0 * exp(-t * 1.15) + 42.0
				var env := smoothstep(0.0, 0.06, t) * exp(-t * 0.85)
				mid = lerpf(mid, noise, 0.08)
				wave = env * (0.30 * sin(TAU * sweep * t) + 0.16 * sin(TAU * sweep * 1.5 * t) + 0.18 * mid)
			"blade_draw":
				var sweep := 390.0 + 620.0 * smoothstep(0.0, 0.65, t)
				var env := smoothstep(0.0, 0.05, t) * exp(-t * 3.2)
				wave = env * (0.24 * sin(TAU * sweep * t) + 0.16 * sin(TAU * sweep * 1.87 * t) + 0.10 * noise * exp(-t * 6.0))
			_:
				var reply := key == "answer"
				var phase := TAU * t * (131.0 if reply else 244.0)
				wave = 0.31 * noise * exp(-t * 154.0) + 0.27 * sin(phase * 3.14) * exp(-t * 39.0)
				wave += 0.48 * sin(phase + 5.0 * t * exp(-t * 38.0)) * exp(-t * (8.0 if reply else 23.0))
				wave += 0.24 * sin(phase * 1.63) * exp(-t * (5.0 if reply else 31.0))
		wave *= smoothstep(0, 0.0025, t) * smoothstep(0, 0.075, length - t)
		pcm.encode_s16(i * 2, clampi(roundi(wave * 32767), -32767, 32767))
	var stream := AudioStreamWAV.new()
	stream.mix_rate = RATE
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.data = pcm
	return stream
