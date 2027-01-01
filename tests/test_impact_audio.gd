extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://tests/test_impact_audio.gd
const Synth := preload("res://src/audio/sfx_synth.gd")
const RATE := Synth.Impact.RATE
var sfx: Synth
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func _run() -> void:
	seed(35817)
	var after_init := randi()
	var after_play := randi()
	seed(35817)
	sfx = Synth.new()
	root.add_child(sfx)
	_expect(randi() == after_init, "Rendering the library leaves game RNG untouched")
	_test_bank()
	_test_contacts()
	_test_defence_and_motion()
	_test_overlaps()
	await _test_levels()
	_expect(randi() == after_play, "Playback scatter never rolls game RNG")
	sfx.free()
	await process_frame
	print("Impact audio: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _samples(wav: AudioStreamWAV) -> PackedFloat32Array:
	# Measure what survives a single phone speaker, not alternating samples
	# of the two channels interpreted as a half-speed mono sound.
	var data := wav.data
	var samples := PackedFloat32Array()
	samples.resize(data.size() / Synth.Impact.FRAME_BYTES)
	var peak := 0.0
	var width := 0.0
	var centre := 0.0
	var dc := Vector2.ZERO
	for i in samples.size():
		var a := data.decode_s16(i * 4) / 32768.0
		var b := data.decode_s16(i * 4 + 2) / 32768.0
		samples[i] = (a + b) * 0.5
		centre += (a + b) * (a + b)
		width += (a - b) * (a - b)
		peak = maxf(peak, maxf(absf(a), absf(b)))
		dc += Vector2(a, b)
	_expect(data.decode_u32(0) == 0 and data.decode_u32(data.size() - 4) == 0
		and dc.length() / samples.size() < 0.01 and peak > 0.35 and peak < 0.85,
		"Stereo taper, DC and peak: " + wav.resource_name)
	_expect(width > 0.0001 * centre and width < 0.12 * centre, "Centred attack with stereo room: " + wav.resource_name)
	return samples

func _rms(samples: PackedFloat32Array, start_ms: int, end_ms: int) -> float:
	var first := roundi(start_ms * RATE * 0.001)
	var last := roundi(end_ms * RATE * 0.001)
	var energy := 0.0
	for i in range(first, last):
		energy += samples[i] * samples[i]
	return sqrt(energy / (last - first))

## Sum DFT bins over the first 50 ms (Goertzel). Measure actual bass and
## intelligible mids independently; a boosted sine or click can't pass both.
func _band_rms(samples: PackedFloat32Array, lo: int, hi: int) -> float:
	var n := roundi(RATE * 0.05)
	var energy := 0.0
	for k in range(roundi(lo * 0.05), roundi(hi * 0.05)):
		var c := 2.0 * cos(TAU * k / n)
		var a := 0.0
		var b := 0.0
		for i in n:
			var next := samples[i] + c * a - b
			b = a
			a = next
		energy += a * a + b * b - c * a * b
	return sqrt(2.0 * energy) / n

func _test_bank() -> void:
	var unique := {}
	var mono := {}
	var bytes := 0
	var min_bass := 1.0
	var min_mid := 1.0
	for key: String in sfx._bank.takes:
		for wav: AudioStreamWAV in sfx._bank.takes[key]:
			_expect(wav.mix_rate == 48000 and wav.stereo and wav.format == AudioStreamWAV.FORMAT_16_BITS
				and wav.get_length() > 0.10 and wav.get_length() < 0.60 and wav.loop_mode == AudioStreamWAV.LOOP_DISABLED,
				"Short stereo PCM: " + key)
			var mix := _samples(wav)
			unique[hash(wav.data)] = true
			bytes += wav.data.size()
			if key in ["parry", "clash", "shield_block", "shield_wood", "shield_crack", "armor_hit"]:
				# The former parry put most of its energy above 4.5 kHz.
				var body := _band_rms(mix, 20, 4500)
				_expect(body * body > 0.75 * pow(_rms(mix, 0, 50), 2), "No treble-only contact: " + key)
			if key == "parry":
				_expect(_rms(mix, 170, 230) < 0.24 * _rms(mix, 0, 50), "Ring fades before the next blade")
			if key == "grunt_pain":
				_expect(wav.get_length() < 0.4, "One received blow cannot call out a second time")
			if key == "slash" or key == "heavy_slash":
				var peak_at := 0
				for t in range(5, 165, 5):
					if _rms(mix, t, t + 5) > _rms(mix, peak_at, peak_at + 5):
						peak_at = t
				var crest := 108 if key == "heavy_slash" else 75
				_expect(abs(peak_at - crest) <= 20, "Air peaks ahead of contact: " + key)
			mono[key] = mix
		if key.begins_with("strike/"):
			var samples: PackedFloat32Array = mono[key]
			var bass := _band_rms(samples, 60, 240)
			var mid := _band_rms(samples, 400, 2600)
			min_bass = minf(min_bass, bass)
			min_mid = minf(min_mid, mid)
			_expect(bass > 0.10 and mid > 0.075, "Bass and phone transients: " + key)
			_expect(_rms(samples, 0, 8) > 0.26 and _rms(samples, 80, 146) < 0.06, "Punch without a sustained buzz: " + key)
	_expect(unique.size() == 89 and mono.size() == 70 and bytes < 5 * 1024 * 1024,
		"Distinct takes without a material × move × region sample bank")
	var flesh: PackedFloat32Array = mono["surface/flesh/0"]
	var plate: PackedFloat32Array = mono["surface/plate/0"]
	var machine: PackedFloat32Array = mono["surface/machine/0"]
	var stone: PackedFloat32Array = mono["surface/stone/0"]
	var bone: PackedFloat32Array = mono["surface/bone/0"]
	var ghost: PackedFloat32Array = mono["surface/spectral/0"]
	_expect(_rms(plate, 50, 85) > 3.0 * _rms(flesh, 50, 85), "Steel rings after hide is damped")
	_expect(_rms(machine, 43, 75) > _rms(plate, 43, 75), "Mechanical return after the first clank")
	_expect(_rms(stone, 70, 110) > 3.0 * _rms(bone, 70, 110), "Stone grit outlasts dry bone")
	_expect(_rms(ghost, 50, 95) > 1.5 * _rms(plate, 50, 95), "Air returns through a spectral target")
	var cut: PackedFloat32Array = mono["strike/slash/0"]
	var kick: PackedFloat32Array = mono["strike/kick/0"]
	_expect(_band_rms(cut, 2600, 5200) > 1.5 * _band_rms(kick, 2600, 5200), "A cutting edge carries more treble than a boot")
	var accent: PackedFloat32Array = mono.parry_clean
	var gust: PackedFloat32Array = mono.dodge_break
	_expect(_rms(accent, 0, 8) > 3.0 * _rms(gust, 0, 8) and _rms(gust, 90, 130) > 3.0 * _rms(accent, 90, 130),
		"Steel speaks at contact; a dodge opening swells after the miss")
	print("Impact bank: %d bytes; minimum 50 ms RMS 60–240 / 400–2600 Hz: %.3f / %.3f" % [bytes, min_bass, min_mid])

func _player(cursor: int, offset := 0) -> AudioStreamPlayer:
	return sfx._players[(cursor + offset) % sfx._players.size()]

func _issued(cursor: int, keys: Array) -> bool:
	if sfx._next_player != (cursor + keys.size()) % sfx._players.size():
		return false
	for i in keys.size():
		if _player(cursor, i).stream not in sfx._bank.takes.get(keys[i], [sfx._streams[keys[i]]]):
			return false
	return true

## Decode the assigned streams at their actual gain and pitch, independent
## of the headless driver's clock. Return stereo peak and initial 50 ms RMS.
func _mix(cursor: int, count: int) -> Vector2:
	var frames := roundi(AudioServer.get_mix_rate() * 0.25)
	var mix := PackedVector2Array()
	mix.resize(frames)
	for i in count:
		var player := _player(cursor, i)
		var source := player.stream.instantiate_playback()
		source.start()
		var pcm := source.mix_audio(player.pitch_scale, frames)
		source.stop()
		var gain := db_to_linear(player.volume_db)
		for j in pcm.size():
			mix[j] += pcm[j] * gain
	var peak := 0.0
	var sum := 0.0
	for i in frames:
		peak = maxf(peak, maxf(absf(mix[i].x), absf(mix[i].y)))
		if i < frames * 0.2:
			sum += mix[i].length_squared()
	return Vector2(peak, sqrt(sum / (frames * 0.4)))

func _test_contacts() -> void:
	_expect(sfx._players.size() == 12 and sfx._streams.has("cut_body"), "Use the original effects pool and retain legacy cues")
	var cursor := sfx._next_player
	for i in 6:
		var before := sfx._next_player
		sfx.play_contact(0.0, "plate", "slash", "torso", false)
		_expect(_issued(before, ["strike/slash/%d" % (i % 3), "surface/plate/%d" % (i % 2)]), "Two cached stems per blow")
	_expect(cursor == sfx._next_player, "Six contacts wrap the original pool")
	var light := _mix(cursor, 2)
	var light_rate := _player(cursor).pitch_scale
	sfx.play_contact(1.0, "plate", "slash", "torso", false)
	var heavy := _mix(cursor, 2)
	_expect(heavy.y > 1.5 * light.y and _player(cursor).pitch_scale < light_rate * 0.82, "Force increases punch and lowers body pitch")
	var pivots := {}
	for region in ["head", "shoulder", "torso", "ribs", "leg"]:
		cursor = sfx._next_player
		sfx.play_contact(0.7, "flesh", "stab", region, false)
		pivots[region] = Vector2(_player(cursor).pitch_scale, _player(cursor, 1).pitch_scale)
	_expect(pivots.head.x > pivots.shoulder.x and pivots.shoulder.x > pivots.torso.x
		and pivots.leg.y < pivots.shoulder.y and pivots.ribs.y > pivots.torso.y, "Independent target and cavity rates")
	cursor = sfx._next_player
	sfx.play_contact(0.7, "flesh", "stab", "torso", true)
	_expect(_player(cursor).pitch_scale < pivots.torso.x and _player(cursor, 1).pitch_scale < pivots.torso.y * 0.9,
		"Received blow sounds inside the armour")
	var loudest := 0.0
	for technique in Synth.Impact.TECHNIQUES:
		for surface in Synth.Impact.SURFACES:
			cursor = sfx._next_player
			sfx.play_contact(1.0, surface, technique, "head", false)
			sfx.play_edge(EBTypes.Element.SHOCK, false)
			var mix := _mix(cursor, 3)
			_expect(mix.x < 0.9 and mix.y > 0.08, "Accented head hit: %s on %s" % [technique, surface])
			loudest = maxf(loudest, mix.x)
	cursor = sfx._next_player
	sfx.play("impact", -7.0)
	sfx.play_contact(1.0, "plate", "kick", "ribs", true)
	sfx.play("grunt_pain", -9.0)
	var received := _mix(cursor, 4)
	_expect(received.x < 0.94 and received.y > 0.08, "Shield penetration, received kick and vocal leave headroom")
	print("First 50 ms RMS light/heavy: %.3f / %.3f; peak with edge: %.1f dBFS" % [light.y, heavy.y, linear_to_db(loudest)])

func _test_defence_and_motion() -> void:
	var cursor := sfx._next_player
	sfx.play_guard(1.0, 1.0)
	sfx.play("guard_bleed", -6.0)
	var guard := _mix(cursor, 3)
	_expect(_issued(cursor, ["shield_block", "impact", "guard_bleed"]) and guard.x > 0.16 and guard.x < 0.94,
		"Shield recoil with one bleed accent")
	var tower_rate := _player(cursor).pitch_scale
	cursor = sfx._next_player
	sfx.play_guard(1.0, 0.0)
	_expect(_player(cursor).pitch_scale > tower_rate + 0.2, "A buckler rings higher")
	cursor = sfx._next_player
	sfx.play_parry(false)
	_expect(_issued(cursor, ["parry"]), "Ordinary parry rings once")
	cursor = sfx._next_player
	sfx.play_parry(true)
	var clean := _mix(cursor, 2)
	_expect(_issued(cursor, ["parry", "parry_clean"]) and clean.x > 0.16 and clean.x < 0.9, "Clean parry has a second, bounded high glint")
	cursor = sfx._next_player
	sfx.play_guard(0.5, 0.3, true)
	_expect(_issued(cursor, ["shield_wood", "impact"]), "Wood has a separate response under its iron rim")
	_expect(sfx._streams.parry != sfx._streams.clash and sfx._streams.graze != sfx._streams.armor_hit
		and sfx._streams.heavy_land != sfx._streams.hammer_floor, "Distinct binds, glances and floor contacts")
	for key in ["slash", "heavy_slash", "stab", "parry", "clash_tap", "shield_block", "shield_wood", "heavy_land"]:
		var sounds := {}
		for i in 3:
			cursor = sfx._next_player
			sfx.play(key)
			sounds[_player(cursor).stream] = true
		_expect(sounds.size() == 3, "Three independent recordings before repeating: " + key)
	cursor = sfx._next_player
	sfx.play("dodge")
	sfx.play_dodge_break(1)
	sfx.play_dodge_break(3)
	_expect(_issued(cursor, ["dodge", "dodge_break", "dodge_break"]) and _player(cursor, 2).pitch_scale > _player(cursor, 1).pitch_scale + 0.1,
		"An earned opening rises with the chain; it is not another sidestep")
	cursor = sfx._next_player
	sfx.play_swing(0.10, false)
	sfx.play_attack(EBTypes.AttackKind.TITAN_SMASH, 1.0, 0.19)
	sfx.play_attack(EBTypes.AttackKind.THRUST)
	_expect(_issued(cursor, ["slash", "heavy_slash", "stab"]) and _player(cursor).volume_db < -18.0
		and _player(cursor, 1).volume_db < -18.0, "Recorded motion stays clear of the louder contact")

func _test_overlaps() -> void:
	# Cover all six body/material pairings of a repeated hit, not just
	# one lucky alignment of the first transient with the edge accent.
	for element in Synth.EDGE_SFX:
		var peak := 0.0
		for i in 6:
			var start := sfx._next_player
			sfx.play_contact(1.0, "plate", "slash", "head", false)
			sfx.play_edge(element, false)
			sfx.play("finish", -11.0, 0.02, 0.84)
			peak = maxf(peak, _mix(start, 4).x)
		_expect(peak < 0.90, "Head strike, enchantment and finisher leave headroom: %s (%.3f)" % [
			Synth.EDGE_SFX[element], peak])
	var cursor := sfx._next_player
	sfx.play_edge(EBTypes.Element.SHOCK, true)
	_expect(_issued(cursor, ["ward"]), "A resisted enchantment plays the ward alone")
	sfx.play_bgm("battle")
	var level := sfx._bgm_player.volume_db
	sfx.play_parry(true)
	sfx.play_contact(1.0, "stone", "blunt", "torso", false)
	_expect(sfx._bgm_player.volume_db < level - 2 and sfx._bgm_player.volume_db > level - 3,
		"Hits briefly clear space without stacking music dips")
	sfx._process(0.25)
	_expect(is_equal_approx(sfx._bgm_player.volume_db, level), "Music returns after the impact")
	sfx.set_levels(100, 0, 100)
	sfx.play_guard(1.0, 0.7)
	_expect(is_equal_approx(sfx._bgm_player.volume_db, level), "Muted effects do not duck the score")
	sfx.set_levels(100, 100, 100)

func _test_levels() -> void:
	var cursor := sfx._next_player
	sfx.play_contact(1.0, "bone", "blunt", "torso", true)
	var body_db := _player(cursor).volume_db
	var surface_db := _player(cursor, 1).volume_db
	sfx.set_levels(35, 0, 70)
	cursor = sfx._next_player
	sfx.play_contact(1.0, "stone", "bash", "leg", false)
	sfx.play_parry(true)
	sfx.play_guard(0.7, 0.3)
	sfx.play_dodge_break(2)
	sfx.play_swing(0.2, false)
	sfx.play_edge(EBTypes.Element.FIRE, false)
	_expect(_issued(cursor, []), "No effects or player allocation at zero effects gain")
	sfx.play("grunt_pain")
	_expect(_issued(cursor, ["grunt_pain"]) and is_equal_approx(sfx.voice.gain_db, linear_to_db(0.7)), "Effects mute does not silence vocals")
	sfx.set_levels(35, 50, 0)
	cursor = sfx._next_player
	sfx.play("grunt_pain")
	_expect(_issued(cursor, []), "Voice mute includes pain")
	sfx.play_contact(1.0, "bone", "blunt", "torso", true)
	_expect(is_equal_approx(_player(cursor).volume_db, body_db + linear_to_db(0.5))
		and is_equal_approx(_player(cursor, 1).volume_db, surface_db + linear_to_db(0.5)), "Both stems use effects, not music or speech gain")
	# Let the real mixer release the short-lived playbacks as we mute.
	await sfx.drain_for_close()
	sfx.set_levels(100, 100, 100)
	cursor = sfx._next_player
	sfx.play_contact(1.0, "plate", "slash", "head", false)
	sfx.play_parry(true)
	sfx.play_dodge_break(1)
	sfx.play("grunt_attack")
	_expect(_issued(cursor, []) and sfx.voice.silent and not sfx._players.any(func(p): return p.playing), "Global mute stops the pool and suppresses every new trigger")
