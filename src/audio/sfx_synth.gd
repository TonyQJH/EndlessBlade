class_name EBSfxSynth
extends Node

## CC0 audio clips plus synthesized effects.

const SAMPLE_RATE := 22050
const DuelVoice := preload("res://src/audio/duel_voice.gd")
var voice := DuelVoice.new()
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _bgm_player: AudioStreamPlayer
var _bgm_mode: String = ""
var _next_player := 0
var _alternate_step := false
var _music_db := 0.0
var _effects_db := 0.0
var _duck_db := 0.0
var muted: bool = false:
	set(value):
		muted = value
		voice.silent = muted
		if muted:
			voice.stop()
			stop_bgm()
			for player in _players:
				player.stop()

const CC0_SFX_PATHS := {
	"parry": "res://assets/audio/cc0/parry_ring.mp3",
	"clash": "res://assets/audio/cc0/parry_ring.mp3",
	"hit_heavy": "res://assets/audio/cc0/armor_hit.mp3",
	"hit_light": "res://assets/audio/cc0/flesh_hit.mp3",
	"armor_hit": "res://assets/audio/cc0/armor_hit.mp3",
	"slash": "res://assets/audio/cc0/sword_whoosh.mp3",
	"heavy_slash": "res://assets/audio/cc0/heavy_whoosh.mp3",
	"stab": "res://assets/audio/cc0/stab_swish.mp3",
	"victory": "res://assets/audio/cc0/sfx_victory.mp3",
	"demon_roar": "res://assets/audio/cc0/demon_roar.mp3",
	"demon_howl": "res://assets/audio/cc0/demon_howl.mp3",
	"spell_fire": "res://assets/audio/cc0/spell_fire.mp3",
	"spell_ice": "res://assets/audio/cc0/spell_ice.ogg",
	"spell_shock": "res://assets/audio/cc0/spell_shock.mp3",
	"spell_heal": "res://assets/audio/cc0/spell_heal.ogg",
	"grunt_attack": "res://assets/audio/cc0/grunt_attack.mp3",
	"grunt_pain": "res://assets/audio/cc0/grunt_pain.mp3",
	"impact": "res://assets/audio/cc0/punch_thud.wav",
	"shield_block": "res://assets/audio/cc0/shield_metal.ogg",
	"shield_crack": "res://assets/audio/cc0/shield_crack.ogg",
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
	EBTypes.AttackKind.KICK: "grunt_attack",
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
	_load_cc0_and_synth()

func _exit_tree() -> void:
	voice.clear_scene()
	stop_bgm()
	for player in _players:
		player.stop()
		player.stream = null

func _load_cc0_and_synth() -> void:
	for key in CC0_SFX_PATHS.keys():
		var p: String = CC0_SFX_PATHS[key]
		if ResourceLoader.exists(p):
			var st := load(p) as AudioStream
			if st != null:
				_streams[key] = st
	if not _streams.has("slash"): _streams["slash"] = _make_noise_whoosh(0.16, 1800.0, 420.0)
	if not _streams.has("parry"): _streams["parry"] = _make_metallic_ring(0.55, 1380.0, 2110.0)
	if not _streams.has("clash"): _streams["clash"] = _make_metallic_ring(0.45, 920.0, 1620.0)
	if not _streams.has("hit_heavy"): _streams["hit_heavy"] = _make_impact(0.24, 150.0, 55.0)
	if not _streams.has("hit_light"): _streams["hit_light"] = _make_impact(0.14, 320.0, 120.0)
	if not _streams.has("shield_block"): _streams["shield_block"] = _make_impact(0.20, 240.0, 95.0)
	if not _streams.has("victory"): _streams["victory"] = _make_chord(0.75, [440.0, 554.37, 659.25, 880.0])
	if not _streams.has("shield_crack"): _streams["shield_crack"] = _make_noise_whoosh(0.32, 3200.0, 220.0)
	if not _streams.has("coin"): _streams["coin"] = _make_metallic_ring(0.22, 2600.0, 3900.0)
	if not _streams.has("step"): _streams["step"] = _make_impact(0.06, 120.0, 58.0)
	if not _streams.has("step_alt"): _streams["step_alt"] = _streams["step"]
	_streams["clash_tap"] = _make_metallic_ring(0.09, 920.0, 1620.0)
	_streams["guard_bleed"] = _make_chord(0.22, [659.25, 698.46, 1318.51])
	# Motion, not contact: the defender may still evade the incoming blow.
	_streams["shield_rush"] = _make_noise_whoosh(0.18, 2350.0, 310.0)
	_streams["charge_rush"] = _make_noise_whoosh(0.32, 245.0, 1900.0)
	_streams["heavy_land"] = _make_impact(0.31, 119.0, 39.0)
	_streams["dodge"] = _make_noise_whoosh(0.13, 950.0, 320.0)
	_streams["rune_gather"] = _make_noise_whoosh(0.22, 260.0, 2450.0)
	_streams["spell_impact"] = _make_impact(0.21, 154.0, 46.0)
	_streams["spell"] = _make_chord(0.58, [523.25, 659.25, 783.99, 1046.5])
	_streams["spell_poison"] = _make_noise_whoosh(0.53, 420.0, 2400.0)
	_streams["spell_shield"] = _make_metallic_ring(0.68, 659.25, 987.77)
	_streams["spell_light"] = _make_chord(0.72, [659.25, 987.77, 1318.51, 1975.53])
	_streams["spell_dark"] = _make_chord(0.78, [98.0, 146.83, 196.0, 233.08])
	_streams["super"] = _make_chord(0.52, [220.0, 330.0, 440.0, 660.0])
	_streams["opening"] = _make_metallic_ring(0.17, 1540.0, 2240.0)

func set_levels(music: int, effects: int, voices := 100) -> void:
	_music_db = linear_to_db(clampf(music / 100.0, 0.0001, 1.0))
	_effects_db = linear_to_db(clampf(effects / 100.0, 0.0001, 1.0))
	voice.gain_db = linear_to_db(clampf(voices / 100.0, 0.0001, 1.0))
	if voices == 0:
		voice.stop()
	if _bgm_player:
		_update_music_level()

func _process(dt: float) -> void:
	# Only pull the score down during a prominent vocal. Preserve attack
	# transients; restore the music gradually without changing preferences.
	var target := -6.0 if voice.playing and voice.volume_db > -9.0 else 0.0
	if target != _duck_db:
		_duck_db = move_toward(_duck_db, target, dt * (66.0 if target < _duck_db else 16.0))
		_update_music_level()

func _update_music_level() -> void:
	_bgm_player.volume_db = _music_db + _duck_db + (-15.0 if _bgm_mode == "explore" else -12.0)

func reset_duel() -> void:
	voice.clear_scene()
	_duck_db = 0.0
	_update_music_level()
	for p in _players:
		p.stop()

func drain_for_close() -> void:
	# stop() queues deletion on the mixer thread. Observe its last references
	# without retaining them or relying on an accelerated simulation timer.
	var pending: Array[WeakRef] = []
	for player: AudioStreamPlayer in _players + [_bgm_player, voice]:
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
	play(key if _streams.has(key) else "spell", -9.0 if resisted else -4.0)

func play_attack(kind: int, weight := 0.0) -> void:
	var cue: String = ATTACK_SFX[kind]
	play(cue, -8.0 if cue == "grunt_attack" else -3.0, 0.035, 1.04 - 0.24 * weight)

func play_phase(style: String) -> void:
	# Foley only. Speech and creature calls have their own timed channel.
	match style:
		"sidestep": play("dodge", -11.0)
		"cross": play("parry", -12.0)
		"flourish", "fury_roar": play("heavy_slash", -11.0)
		"brace", "retreat": play("shield_block", -12.0)
		"wall": play("shield_rush", -10.0)
		"roar", "plant": play("step_alt", -7.0, 0.02, 0.70)
		_: play("equip", -12.0)

func play_step() -> void:
	play("step_alt" if _alternate_step else "step", -10.0, 0.04)
	_alternate_step = not _alternate_step

func play(sfx_name: String, volume_db: float = -3.0, pitch_jitter: float = 0.06, pitch := 1.0) -> void:
	var vocal := sfx_name in ["grunt_attack", "grunt_pain", "demon_roar", "demon_howl"]
	var gain := voice.gain_db if vocal else _effects_db
	if muted or gain <= -79.9 or not _streams.has(sfx_name):
		return
	var p: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = _streams[sfx_name]
	# These short swishes peak much higher than their integrated level.
	# Leave room for the impact and grunt immediately behind the swing.
	var trim := 6.0 if sfx_name in ["slash", "heavy_slash", "stab"] else 2.5
	p.volume_db = volume_db + gain - trim
	# The bind and a normal parry share one recording. A lower, longer
	# strike distinguishes a bind without layering the same transient.
	p.pitch_scale = (0.78 if sfx_name == "clash" else pitch) + randf_range(-pitch_jitter, pitch_jitter)
	p.play()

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

func _make_noise_whoosh(dur: float, f_start: float, f_end: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var env := sin(t * PI) * pow(1.0 - t, 0.5)
		var cutoff := lerpf(f_start, f_end, t) / float(SAMPLE_RATE)
		var white := randf_range(-1.0, 1.0)
		lp = lp + clampf(cutoff * 6.0, 0.02, 0.9) * (white - lp)
		_push_i16(data, i, lp * env * 0.85)
	return _make_wav(data)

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
		var s := (sin(TAU * f1 * sec + mod) * 0.55 + sin(TAU * f1 * 2.38 * sec) * 0.25 + randf_range(-1.0, 1.0) * exp(-t * 28.0) * 0.5)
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
		var s := sin(phase) * 0.8 + randf_range(-1.0, 1.0) * exp(-t * 22.0) * 0.45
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
