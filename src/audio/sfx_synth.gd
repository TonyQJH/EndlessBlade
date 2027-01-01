class_name EBSfxSynth
extends Node

## Recorded voices and music, and independent duel and workshop banks.

const SAMPLE_RATE := 22050
const DuelVoice := preload("res://src/audio/duel_voice.gd")
const Role := preload("res://src/combat/duel_performance.gd")
const Impact := preload("res://src/audio/impact_bank.gd")
const UiSounds := preload("res://src/ui/ui_sounds.gd")
const E := EBTypes.Element
const EDGE_SFX := {
	E.FIRE: "edge_fire", E.ICE: "edge_ice", E.SHOCK: "edge_shock",
	E.POISON: "edge_poison", E.LIGHT: "edge_light", E.DARK: "edge_dark", E.DRAIN: "edge_drain",
}
# Body rate, surface rate, surface level (dB). Ribs have a bright crack
# over a large cavity; shoulder and leg damp the outside of the blow.
const CONTACT_REGIONS := {
	"head": Vector3(1.14, 1.06, 0.7),
	"shoulder": Vector3(1.07, 0.94, -0.6),
	"torso": Vector3(1.0, 1.0, 0.0),
	"ribs": Vector3(0.96, 1.10, 0.3),
	"leg": Vector3(0.90, 0.86, -1.8),
}

var voice := DuelVoice.new()
var _ui := UiSounds.new()
var _bank := Impact.new()
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _bgm_player: AudioStreamPlayer
var _bgm_mode: String = ""
var _next_player := 0
var _contact_take := 0
var _rng := RandomNumberGenerator.new()
var _alternate_step := false
var _music_db := 0.0
var _effects_db := 0.0
var _duck_db := 0.0
var rush_focus := 0.0
var muted: bool = false:
	set(value):
		muted = value
		voice.silent = muted
		_ui.set_gain(-80.0 if muted else _effects_db)
		if muted:
			voice.stop()
			stop_bgm()
			for player in _players:
				player.stop()

const CC0_SFX_PATHS := {
	"victory": "res://assets/audio/cc0/sfx_victory.mp3",
	"spell_heal": "res://assets/audio/cc0/spell_heal.ogg",
	"chest_open": "res://assets/audio/cc0/chest_open.ogg",
	"coin": "res://assets/audio/cc0/coin_clink.ogg",
	"equip": "res://assets/audio/cc0/equip_metal.ogg",
	"potion_pickup": "res://assets/audio/cc0/potion_pickup.wav",
	"potion_drink": "res://assets/audio/cc0/potion_drink.wav",
	"gate": "res://assets/audio/cc0/gate_grind.ogg",
	"step": "res://assets/audio/cc0/footstep_stone.ogg",
	"step_alt": "res://assets/audio/cc0/footstep_stone_alt.ogg",
	"ui_click": "res://assets/audio/cc0/ui_click.ogg",
}

const SPELL_SFX := {
	EBTypes.SpellId.FIRE: "spell_fire",
	EBTypes.SpellId.ICE: "spell_ice",
	EBTypes.SpellId.SHOCK: "spell_shock",
	EBTypes.SpellId.POISON: "spell_poison",
	EBTypes.SpellId.HEAL: "spell_heal",
	EBTypes.SpellId.SHIELD: "spell_shield",
	EBTypes.SpellId.LIGHT: "spell_light",
	EBTypes.SpellId.DARK: "spell_dark",
}

const ATTACK_SFX := {
	EBTypes.AttackKind.SLASH: "slash",
	EBTypes.AttackKind.BASH: "shield_rush",
	EBTypes.AttackKind.KICK: "kick_rush",
	EBTypes.AttackKind.THRUST: "stab",
	EBTypes.AttackKind.TITAN_SMASH: "heavy_slash",
	EBTypes.AttackKind.STEPBACK_CHARGE: "charge_rush",
}

const CC0_BGM_PATHS := {
	"explore": "res://assets/audio/cc0/bgm_menu.mp3",
	"battle": "res://assets/audio/cc0/bgm_battle.mp3",
	"boss": "res://assets/audio/cc0/bgm_boss_epic.mp3",
}

func _ready() -> void:
	add_child(voice)
	for i in range(12):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.bus = "Master"
	_bgm_player.volume_db = -14.0
	add_child(_bgm_player)
	add_child(_ui)
	_load_cc0_and_synth()

func _exit_tree() -> void:
	voice.clear_scene()
	stop_bgm()
	for player in _players:
		player.stop()
		player.stream = null

func _load_cc0_and_synth() -> void:
	# Neither rendering noise nor varying a playback should roll game RNG.
	_rng.seed = 0xEB510
	for key in CC0_SFX_PATHS.keys():
		var p: String = CC0_SFX_PATHS[key]
		if ResourceLoader.exists(p):
			var st := load(p) as AudioStream
			if st != null:
				_streams[key] = st
	_bank.load_into(_streams)
	# Legacy names still resolve to a single, isolated strike.
	if _streams.has("strike/slash/0"):
		_streams["cut_body"] = _streams["strike/slash/0"]
		_streams["hit_heavy"] = _streams["strike/blunt/0"]
		_streams["hit_light"] = _streams["strike/slash/1"]
	if not _streams.has("victory"): _streams["victory"] = _make_chord(0.75, [440.0, 554.37, 659.25, 880.0])
	if not _streams.has("coin"): _streams["coin"] = _make_metallic_ring(0.22, 2600.0, 3900.0)
	if not _streams.has("step"): _streams["step"] = _make_impact(0.06, 120.0, 58.0)
	if not _streams.has("step_alt"): _streams["step_alt"] = _streams["step"]
	_streams["spell"] = _make_chord(0.58, [523.25, 659.25, 783.99, 1046.5])
	_streams["spell_shield"] = _make_metallic_ring(0.68, 659.25, 987.77)

func set_levels(music: int, effects: int, voices := 100) -> void:
	_music_db = linear_to_db(clampf(music / 100.0, 0.0001, 1.0))
	_effects_db = linear_to_db(clampf(effects / 100.0, 0.0001, 1.0))
	_ui.set_gain(-80.0 if muted else _effects_db)
	voice.gain_db = linear_to_db(clampf(voices / 100.0, 0.0001, 1.0))
	if voices == 0:
		voice.stop()
	if _bgm_player:
		_update_music_level()

func play_ui(cue: String) -> void:
	_ui.play_cue(cue)

func bind_ui(root: Node) -> void:
	_ui.bind_ui(root)

func _process(dt: float) -> void:
	# Leave space for the air rushing back in and the first counter. Don't
	# stretch attack samples or multiply the score dip under a voice line.
	var target := minf(-5.5 * rush_focus, -6.0 if voice.playing and voice.volume_db > -9.0 else 0.0)
	if target != _duck_db:
		_duck_db = move_toward(_duck_db, target, dt * (66.0 if target < _duck_db else 16.0))
		_update_music_level()

func _update_music_level() -> void:
	_bgm_player.volume_db = _music_db + _duck_db + (-15.0 if _bgm_mode == "explore" else -12.0)

func _duck_for_hit(power: float) -> void:
	# Make room for the first few cycles of a blow. Release through the
	# existing music envelope; don't stack dips under dialogue or a rush.
	if muted or _effects_db <= -79.9 or not _bgm_player.playing:
		return
	_duck_db = minf(_duck_db, -(1.2 + power * 1.6) * db_to_linear(_effects_db))
	_update_music_level()

func reset_duel() -> void:
	voice.clear_scene()
	rush_focus = 0.0
	_duck_db = 0.0
	_update_music_level()
	for p in _players:
		p.stop()

func drain_for_close() -> void:
	# stop() queues deletion on the mixer thread. Observe its last references
	# without retaining them or relying on an accelerated simulation timer.
	var pending: Array[WeakRef] = []
	for player: AudioStreamPlayer in _players + [_bgm_player, voice, _ui]:
		if player.has_stream_playback():
			pending.append(weakref(player.get_stream_playback()))
	muted = true
	var deadline := Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < deadline and pending.any(func(ref: WeakRef): return ref.get_ref() != null):
		await get_tree().process_frame

func play_bgm(mode: String) -> void:
	if muted or _bgm_mode == mode or not CC0_BGM_PATHS.has(mode):
		return
	var p: String = CC0_BGM_PATHS[mode]
	if ResourceLoader.exists(p):
		var st := load(p) as AudioStream
		if st != null:
			_bgm_mode = mode
			if st is AudioStreamMP3:
				st = st.duplicate() as AudioStreamMP3
				(st as AudioStreamMP3).loop = true
			_bgm_player.stream = st
			_update_music_level()
			_bgm_player.play()

func stop_bgm() -> void:
	_bgm_mode = ""
	if _bgm_player:
		_bgm_player.stop()
		_bgm_player.stream = null

func play_spell(spell_id: int, resisted := false) -> void:
	var key: String = SPELL_SFX.get(spell_id, "spell")
	var level := -4.0 if spell_id in [EBTypes.SpellId.HEAL, EBTypes.SpellId.SHIELD] else -7.5
	play(key if _streams.has(key) else "spell", level - (5.0 if resisted else 0.0))

func play_attack(kind: int, weight := 0.0, travel := 0.0) -> void:
	if kind in [EBTypes.AttackKind.SLASH, EBTypes.AttackKind.TITAN_SMASH]:
		var heavy := kind == EBTypes.AttackKind.TITAN_SMASH
		play_swing(travel if travel > 0.0 else (0.16 if heavy else 0.12), heavy)
		return
	var cue: String = ATTACK_SFX[kind]
	play(cue, -3.0 if kind == EBTypes.AttackKind.THRUST else -10.5, 0.025, 1.04 - 0.20 * weight)

func play_swing(travel: float, heavy: bool) -> void:
	# Start at silence instead of seeking into a loud waveform. Let each
	# gust crest shortly before the physical contact, even on a fast cut.
	var peak := 0.108 if heavy else 0.075
	var pitch := clampf(peak / maxf(0.055, travel - 0.031), 0.78, 1.29)
	play("heavy_slash" if heavy else "slash", -16.0, 0.017, pitch)

func play_guard(power: float, plate: float, wooden := false) -> void:
	power = clampf(power, 0.0, 1.0)
	plate = clampf(plate, 0.0, 1.0)
	_duck_for_hit(power)
	play("shield_wood" if wooden else "shield_block", -8.5 + 2.4 * power, 0.02, 1.12 - 0.27 * plate - 0.10 * power)
	play("impact", -9.0 + 3.6 * power, 0.02, 1.12 - 0.25 * power)

func play_parry(clean: bool) -> void:
	_duck_for_hit(0.88 if clean else 0.52)
	play("parry", -5.0 if clean else -4.4, 0.02, 1.045 if clean else 0.96)
	if clean:
		play("parry_clean", -8.5, 0.016)

func play_dodge_break(count: int) -> void:
	var chain := clampi(count, 1, 4) - 1
	play("dodge_break", -6.5 + 0.6 * chain, 0.015, 0.97 + 0.07 * chain)

func play_contact(power: float, surface: String, technique: String, region: String, incoming: bool) -> void:
	if muted or _effects_db <= -79.9:
		return
	power = clampf(power, 0.0, 1.0)
	if technique not in Impact.TECHNIQUES:
		technique = "slash"
	if surface not in Impact.SURFACES:
		surface = "flesh"
	_duck_for_hit(power)
	var shape: Vector3 = CONTACT_REGIONS.get(region, CONTACT_REGIONS.torso)
	# Three takes against two give six pairs before pitch scatter. The
	# defender hears a darker, more internal blow under the pain vocal.
	var body := "strike/%s/%d" % [technique, _contact_take % Impact.STRIKE_TAKES]
	var shell := "surface/%s/%d" % [surface, _contact_take % Impact.SURFACE_TAKES]
	_contact_take += 1
	var body_rate := shape.x * lerpf(1.10, 0.85, power) * (0.93 if incoming else 1.0)
	var shell_rate := shape.y * lerpf(1.04, 0.95, power) * (0.84 if incoming else 1.0)
	# Keep the short mid-bass impact in front of the ring of the armour.
	# A louder tail masks both the next cut and the opponent's exhale.
	play(body, lerpf(-8.8, -1.7, power), 0.017, body_rate)
	play(shell, lerpf(-12.8, -9.7, power) + shape.z - (2.0 if incoming else 0.0), 0.019, shell_rate)

func play_cut(power: float, body: String) -> void:
	# Surface and force are independent. A light sword still rings on
	# plate; a heavy cut into stone should not sound like a steel shield.
	var surface := "flesh"
	match body:
		"stone_golem": surface = "stone"
		"skeleton_warrior": surface = "bone"
		"robot_mech": surface = "machine"
		"wraith": surface = "spectral"
		"knight", "captain", "armored_knight_gold", "man_at_arms": surface = "plate"
	play_contact(power, surface, "slash", "torso", false)

func play_edge(element: int, resisted: bool) -> void:
	if element == E.NONE:
		return
	if resisted:
		play("ward", -12.0, 0.02)
	elif EDGE_SFX.has(element):
		play(EDGE_SFX[element], -12.5 if element in [E.LIGHT, E.DARK] else -13.5, 0.025)

func play_challenge(role: Role) -> void:
	if muted:
		return
	match role.opening:
		Role.Call.ROAR, Role.Call.HOIST, Role.Call.IGNITE:
			# The breath starts before the hoist; don't retrigger the
			# vocal on the metallic accent at the top of the lift.
			play("settle", -15.0, 0.02, 0.72)
		Role.Call.CROSS, Role.Call.HUNT:
			play("slash", -10.0, 0.01, 1.21)
		Role.Call.KNOCK, Role.Call.WALL, Role.Call.RAM:
			play("shield_block", -10.0, 0.01, 0.82 if role.opening != Role.Call.KNOCK else 1.09)
		Role.Call.WHEEL, Role.Call.POINT:
			play("heavy_slash", -10.0)
		Role.Call.PLANT:
			play("impact", -12.0, 0.01, 0.81)
		_:
			play("settle", -14.0)

func play_last_support(role: Role) -> void:
	match role.loss:
		Role.Loss.RIM, Role.Loss.TOWER, Role.Loss.DRAG:
			play("shield_block", -11.0, 0.02, 0.69)
		Role.Loss.PROP, Role.Loss.LEVER, Role.Loss.STALL, Role.Loss.RATTLE:
			play("settle", -13.0, 0.02, 0.81)
		Role.Loss.KNEEL, Role.Loss.ROCK, Role.Loss.ROLL:
			play("heavy_land", -11.0, 0.02, 0.77)
		_:
			play("step_alt", -13.0, 0.02, 0.92)

func play_phase(style: String) -> void:
	# Foley only. Speech and creature calls have their own timed channel.
	match style:
		"sidestep": play("dodge", -11.0)
		"cross": play("parry", -12.0)
		"flourish", "fury_roar": play("heavy_slash", -11.0)
		"brace", "retreat": play("shield_block", -12.0)
		"wall": play("shield_rush", -10.0)
		"roar", "plant": play("step_alt", -7.0, 0.02, 0.70)
		_: play("settle", -14.0)

func play_step() -> void:
	play("step_alt" if _alternate_step else "step", -10.0, 0.04)
	_alternate_step = not _alternate_step

func play(sfx_name: String, volume_db: float = -3.0, pitch_jitter: float = 0.06, pitch := 1.0, start := 0.0) -> void:
	var vocal := sfx_name in ["grunt_attack", "grunt_pain"]
	var gain := voice.gain_db if vocal else _effects_db
	if muted or gain <= -79.9 or not _streams.has(sfx_name):
		return
	# Repeated taps and passing air must leave space for a real hit.
	var trim := 2.5
	match sfx_name:
		"stab": trim = 13.0
		"clash_tap", "guard_bleed": trim = 5.5
		"clash": pitch *= 0.83
		"dodge": trim = 9.5
		"super": trim = 4.5
	var stream := _bank.choose(sfx_name, _streams[sfx_name])
	_play_stream(stream, volume_db + gain - trim, pitch_jitter, pitch, start)

func _play_stream(stream: AudioStream, volume_db: float, pitch_jitter: float, pitch: float, start: float) -> void:
	if muted or volume_db <= -79.9:
		return
	var p: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch + _rng.randf_range(-pitch_jitter, pitch_jitter)
	p.play(start)

func _make_wav(samples: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = samples
	return wav

func _push_i16(buf: PackedByteArray, idx: int, val: float) -> void:
	var s := int(clampf(val, -1.0, 1.0) * 32767.0)
	buf[idx * 2] = s & 0xFF
	buf[idx * 2 + 1] = (s >> 8) & 0xFF

func _make_metallic_ring(dur: float, f1: float, f2: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var sec := float(i) / float(SAMPLE_RATE)
		var t := float(i) / float(n)
		var attack := minf(1.0, sec / 0.004)
		var decay := exp(-t * 5.5)
		var mod := sin(TAU * f2 * sec) * 2.2 * exp(-t * 8.0)
		var s := (sin(TAU * f1 * sec + mod) * 0.55 + sin(TAU * f1 * 2.38 * sec) * 0.25 + _rng.randf_range(-1.0, 1.0) * exp(-t * 28.0) * 0.5)
		_push_i16(data, i, s * attack * decay * 0.85)
	return _make_wav(data)

func _make_impact(dur: float, f_start: float, f_end: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var f := lerpf(f_start, f_end, pow(t, 0.5))
		phase += TAU * f / float(SAMPLE_RATE)
		var env := exp(-t * 9.0)
		var s := sin(phase) * 0.8 + _rng.randf_range(-1.0, 1.0) * exp(-t * 22.0) * 0.45
		_push_i16(data, i, s * env * 0.9)
	return _make_wav(data)

func _make_chord(dur: float, freqs: Array) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var sec := float(i) / float(SAMPLE_RATE)
		var t := float(i) / float(n)
		var env := minf(1.0, sec / 0.03) * exp(-t * 3.2)
		var acc := 0.0
		for f in freqs:
			acc += sin(TAU * float(f) * sec)
		_push_i16(data, i, (acc / float(max(1, freqs.size()))) * env * 0.72)
	return _make_wav(data)
