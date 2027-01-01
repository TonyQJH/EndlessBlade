extends Node

## One clock for the moves, the doubles, the toll and the subtitles.
## The caller owns progression, input mode, HUD visibility and the next scene.
signal finished

const Stage := preload("res://src/world/ash_stage.gd")
const Relics := preload("res://src/world/ash_relics.gd")
const UI := preload("res://src/ui/citadel_style.gd")
const Role := preload("res://src/combat/duel_performance.gd")
const GUARD := Vector3(0, 0, -10.25)
const THRONE := Vector3(0, 12.61, -113.2)
const WELL := Vector3(-6, 0, -11.2)
const RED := Color("#ff593c")
const SCRIPT := {
	"intro": [
		["tablets", 4.25, "阿禾", "哥，刻深一点。别叫雨把我的名字冲走了。"],
		["king", 3.85, "不死之王", "交出名字。从今往后，城里就不会再有死人。"],
		["bell", 3.55, "", "他把满城人的名字，熔成了一口灰钟。"],
		["rise", 3.90, "", "钟一响，昨夜下葬的守卫又站了起来。"],
		["forgotten", 4.25, "", "娘只摆了两副碗筷。她问我，哪来的妹妹？"],
		["mason", 4.20, "刻碑匠   ·   %s", "我刻过上千块碑。阿禾的那块，我不刻。"],
		["bridge", 2.95, "", "要去王座厅，是闯过长桥……"],
		["well", 3.35, "", "还是走阿禾说的那条路，从枯井下去？"],
		["gate", 3.95, "%s", "阿禾，等哥把你的名字带回家。"],
	],
	"pledge": [
		["vow", 3.2, "%s", "我收剑。今夜这口钟，我替你守。"],
		["vigil", 3.3, "", "灰钟停了一夜。阿禾还是没回来。"],
	],
	"crown": [
		["fallen", 3.4, "铁匠", "王已死。从今起，永劫之刃只卖给你。"],
		["seals", 3.3, "%s", "带上它，去解开地底的三枚印记。"],
	],
	"release": [
		["names", 3.25, "%s", "最后两名守卫倒下。所有人的名字都回来了。"],
		["home", 3.70, "阿禾", "哥，我回家了。一个字都没少。"],
	],
}

var shot := ""
var shot_time := 0.0
var duration := 0.0
var _game: Node
var _stage := Stage.new()
var _props := Relics.new()
var _king: EBSkinnedRig
var _command: Role
var _guard: EBSkinnedRig
var _layer := CanvasLayer.new()
var _shade := ColorRect.new()
var _speaker := Label.new()
var _words := Label.new()
var _skip: Button
var _finger := -1
var _script: Array
var _index := -1
var _done := false
var _name: String
var _bell := AudioStreamPlayer.new()
static var _resonance: AudioStreamWAV

func setup(game: Node, chapter := "intro") -> void:
	_game = game
	_name = game.progression.slot_name
	if not SCRIPT.has(chapter):
		chapter = "intro"
	_script = SCRIPT[chapter]
	_layer.layer = 41
	add_child(_layer)
	add_child(_stage)
	_stage.setup(game, _layer)
	_stage.add_child(_props)
	_props.build(chapter, _name)
	_stage.hero.apply_player_loadout(game.progression.equipped)
	add_child(_bell)
	if chapter != "release":
		_king = _actor("the_god_king", THRONE)
	if chapter == "intro":
		_guard = _actor("iron_guard", GUARD)
		game.sfx.voice.assign({"id": "the_god_king", "is_boss": true}, _king._model_key)
		# A late-game replay still opens on a locked gate. This grille
		# has no collision, gates, triggers or saved state of its own.
		if not game.castle.gates.gate_entry.visible:
			var grille := Node3D.new()
			grille.position = Vector3(0, 0, -14)
			_stage.add_child(grille)
			EBCastleMap.Dressing.portcullis(grille, 5.6, 5.2, false)
		if not game.sfx.muted and game._settings.effects > 0:
			if not _resonance:
				_resonance = _cast_bell()
			_bell.stream = _resonance
			_bell.volume_db = linear_to_db(float(game._settings.effects) / 100.0) - 3.5
	_build_subtitles()
	get_viewport().size_changed.connect(_fit)
	_advance()
	_direct(0.0)

func _actor(id: String, at: Vector3) -> EBSkinnedRig:
	var rng := RandomNumberGenerator.new()
	rng.seed = 72
	var actor := EBSkinnedRig.new()
	var part := EBEnemyCatalog.build_enemy(id, 1, 0, 1, rng)
	actor.apply_enemy_style(part)
	if id == "the_god_king":
		_command = Role.new(part)
	actor.position = at
	_stage.add_child(actor)
	actor.hide()
	return actor

func _build_subtitles() -> void:
	for label in [_speaker, _words]:
		label.theme = UI.theme()
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", Stage.face(label == _words))
		label.add_theme_color_override("font_color", UI.GOLD if label == _speaker else UI.TEXT)
		label.add_theme_color_override("font_outline_color", Color("#04090ec9"))
		label.add_theme_constant_override("outline_size", 6)
		label.add_theme_font_size_override("font_size", 27 if label == _speaker else 37)
		_layer.add_child(label)
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skip = UI.button("跳过", Vector2(152, 82), UI.LINK)
	_skip.theme = UI.theme()
	_skip.add_theme_font_override("font", Stage.face())
	_skip.add_theme_font_size_override("font_size", 26)
	_skip.pressed.connect(skip)
	_skip.draw.connect(_draw_skip)
	_layer.add_child(_skip)
	_shade.color = Color.BLACK
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_shade)
	_fit()

func _draw_skip() -> void:
	for x in [111, 121]:
		_skip.draw_polyline(PackedVector2Array([Vector2(x, 34), Vector2(x + 7, 41), Vector2(x, 48)]), UI.BRASS, 2.0, true)

func _fit() -> void:
	var screen := get_viewport().get_visible_rect().size
	var safe := Stage.safe_rect(get_viewport())
	var matte := clampf(0.5 - screen.aspect() / 4.45, 0.058, 0.112)
	_stage.veil.set_shader_parameter("matte", matte)
	_skip.position = Vector2(safe.end.x - 185, safe.position.y + 7)
	var baseline := minf(safe.end.y - 45.0, screen.y * (1.0 - matte) - 50.0)
	_words.size = Vector2(safe.size.x - 96, 78)
	_words.position = Vector2(safe.position.x + 48, baseline - 39)
	_speaker.size = Vector2(safe.size.x - 96, 48)
	_speaker.position = _words.position - Vector2(0, 39)

func _advance() -> void:
	_index += 1
	if _index == _script.size():
		skip()
		return
	var take: Array = _script[_index]
	shot = take[0]
	duration = take[1]
	_speaker.text = take[2].replace("%s", _name)
	_words.text = take[3]
	var hero := _stage.hero
	_game.sfx.voice.clear_scene()
	hero.hide()
	if _king:
		_king.hide()
	if _guard:
		_guard.hide()
	if _props.bell:
		_props.bell.visible = shot == "bell"
	_stage.veil.set_shader_parameter("dawn", 0.0)
	_stage.veil.set_shader_parameter("fire", 0.58)
	_stage.fill.light_energy = 0.0
	match shot:
		"tablets", "forgotten", "vigil", "home":
			_stage.veil.set_shader_parameter("fire", 0.24)
			_stage.light(_stage.key, Relics.TREE + Vector3(0.58, 0.40, 0.68), Stage.WARM, 1.55, 2.0)
			_stage.light(_stage.edge, Relics.TREE + Vector3(-0.69, 0.22, 0.42), Stage.COLD, 0.6, 1.6)
			if shot == "home":
				_stage.veil.set_shader_parameter("dawn", 0.92)
				_game.sfx.play("spell_heal", -12.0, 0.0, 0.87)
			elif shot == "tablets":
				_game.sfx.play("coin", -17.0, 0.0, 0.72)
		"king", "fallen", "vow":
			_king.show()
			_stage.light(_stage.key, THRONE + Vector3(-1.83, 2.73, 1.78), UI.GOLD, 5.5, 6.0)
			_stage.light(_stage.edge, THRONE + Vector3(0.91, 2.0, -1.07), RED, 6.7)
			if shot == "king":
				_king.begin_arrival(_command)
				_king.speech_accent = 0.0
				_game.sfx.play("equip", -9.5, 0.0, 0.63)
			else:
				hero.position = THRONE + Vector3(-0.82, 0, 1.76)
				hero.rotation.y = PI - 0.52
				hero.show()
				_stage.light(_stage.fill, hero.position + Vector3(-1.2, 1.48, 0.4), Stage.COLD, 1.4)
				if shot == "vow":
					hero.play_pose("collapse", 1.0)
					hero.set_process(false)
					hero.advance_pose(0.30)
					_game.sfx.play("equip", -7.0, 0.0, 0.78)
				else:
					_king.play_pose("death", 1.0)
					_king.advance_pose(1.0)
					_game.sfx.play("settle", -7.0, 0.0, 0.8)
		"bell":
			_stage.light(_stage.key, Relics.BELL + Vector3(-2.9, -0.73, 2.07), Stage.WARM, 6.3, 5.5)
			_stage.light(_stage.edge, Relics.BELL + Vector3(2.1, -1.2, 1.26), Stage.COLD, 5.0, 5.0)
			_stage.light(_stage.fill, Relics.BELL + Vector3(0, -3.92, 0.48), RED, 1.4, 6.0)
			_game.sfx.play("gate", -10.0, 0.0, 0.76)
		"rise":
			_guard.show()
			_guard.set_process(false)
			_guard.play_pose("death", 1.0)
			_guard.advance_pose(1.0)
			_stage.light(_stage.key, GUARD + Vector3(1.92, 1.25, 1.2), Stage.COLD, 2.6)
			_stage.light(_stage.edge, GUARD + Vector3(-0.87, 1.93, -1.36), Stage.WARM, 7.2)
		"mason":
			hero.position = Vector3(-3.65, 0, -4.28)
			hero.rotation.y = -0.96
			hero.show()
			hero.socket_shield_l.hide()
			hero.play_pose("ready", duration + 0.25)
			_stage.light(_stage.key, hero.position + Vector3(-1.25, 1.77, 0.82), Stage.WARM, 2.2)
			_stage.light(_stage.edge, hero.position + Vector3(0.80, 1.98, -0.64), Stage.COLD, 5.3)
		"bridge":
			_stage.light(_stage.key, Vector3(0.0, 4.3, -42), Stage.COLD, 3.6, 11)
			_stage.light(_stage.edge, Vector3(4.82, 5.12, -45.18), UI.GOLD, 5.1, 6)
		"well":
			_stage.light(_stage.key, WELL + Vector3(1.3, 2.88, 1.49), Stage.WARM, 1.9)
			_stage.light(_stage.edge, WELL + Vector3(0, 1.02, 0), Stage.COLD, 0.84, 2.8)
		"gate":
			_guard.show()
			_guard.play_pose("idle")
			_guard.advance_pose(0.3)
			_guard.set_process(true)
			hero.rotation.y = PI
			hero.socket_shield_l.show()
			hero.show()
			hero.play_pose("walk")
			_stage.light(_stage.key, Vector3(-3, 3.7, -1.2), Stage.WARM, 4.0, 7.0)
			_stage.light(_stage.edge, Vector3(1.15, 2.65, -2.7), Stage.COLD, 4.85, 5.8)
			_stage.light(_stage.fill, WELL + Vector3(0, 1.08, 0), Stage.COLD, 1.1, 2.8)
		"seals", "names":
			if shot == "names":
				hero.position = Relics.ALTAR + Vector3(-1.45, -1.99, 3.34)
				hero.rotation.y = PI - 0.39
				hero.show()
			_stage.light(_stage.key, Relics.ALTAR + Vector3(1.85, 1.9, 1.4), Stage.COLD, 3.6, 6.5)
			_stage.light(_stage.edge, Relics.ALTAR + Vector3(-1.7, 0.3, 1.6), Stage.WARM, 4.5, 5)
			_stage.light(_stage.fill, Relics.ALTAR + Vector3(0, 0.7, -1.2), UI.GOLD, 0.0, 6)
			_game.sfx.play("spell_shield", -11.0, 0.0, 0.58)

func _process(delta: float) -> void:
	if _done or not _game:
		return
	shot_time += delta
	while not _done and shot_time >= duration:
		shot_time -= duration
		_advance()
	if not _done:
		_direct(delta)

func _crossed(moment: float, delta: float) -> bool:
	return shot_time >= moment and shot_time - delta < moment

func _direct(delta: float) -> void:
	var t := shot_time / duration
	var s := smoothstep(0, 1, t)
	var hero := _stage.hero
	# Time the challenge to the helmet lift, the short reply to the
	# lowered sword. Don't spill a skipped utterance into the next shot.
	if _crossed(0.48, delta) and shot_time < 0.70:
		match shot:
			"king": _game.sfx.voice.story_line("proclamation")
			"mason", "vow": _game.sfx.voice.story_line("reply")
			"gate", "fallen": _game.sfx.voice.story_line("defy")
	var alpha := smoothstep(0.06, 0.32, shot_time) * smoothstep(0.04, 0.29, duration - shot_time)
	_words.modulate.a = alpha
	_speaker.modulate.a = alpha
	_shade.color.a = 1.0 - smoothstep(0.0, 0.47, shot_time) if _index == 0 else 0.0
	if _index == _script.size() - 1:
		_shade.color.a = 1.0 - smoothstep(0.0, 0.41, duration - shot_time)
	match shot:
		"tablets", "forgotten", "vigil", "home":
			var lost := smoothstep(0.13, 0.66, t)
			if shot == "tablets":
				lost = 0.0
			elif shot == "vigil":
				lost = 1.0
			elif shot == "home":
				lost = 1.0 - lost
				var ending := smoothstep(0.57, 0.67, t)
				_speaker.modulate.a *= 1.0 - ending
				if t < 0.67:
					_words.modulate.a *= 1.0 - ending
				else:
					_words.text = "新旅程已解锁"
					_words.modulate = Color(UI.GOLD, alpha * smoothstep(0.67, 0.74, t))
			_props.wind(shot_time, 1.0 - lost)
			_stage.key.light_energy = 1.55 - 1.40 * lost
			_stage.edge.light_energy = 0.53 + 0.63 * lost
			var close := shot in ["forgotten", "vigil"]
			var path := Vector3(0.50 - 0.25 * s, 0.11 - 0.17 * t, 0.91 - 0.14 * t)
			if close:
				path = Vector3(0.19 + 0.15 * t, -0.08, 0.45 + 0.12 * t)
			_stage.frame(Relics.TREE + path, Relics.TREE + Vector3(0.07 if close else 0.0, -0.035, 0),
				41.0, 0.48, 0.14, 1.8 - 2.3 * s)
		"king":
			_king.speech_accent = _game.sfx.voice.expression((shot_time - 0.48) * 0.96)
			var height := _king.rig_height
			var from := THRONE + Vector3(1.52 - t * 1.68, height * (0.46 + 0.11 * t), 2.95 - t * 0.35)
			_stage.frame(from, THRONE + Vector3(0, height * 0.79, 0), 35.0, 0.52, 0.09, -2.6 + s * 2.6)
			if _crossed(2.58, delta):
				_game.sfx.play("shield_block", -12.0, 0, 0.68)
		"bell":
			var blast := _props.toll(shot_time)
			_stage.fill.light_energy = 1.4 + 24.0 * blast
			_stage.veil.set_shader_parameter("fire", 0.4 + 2.2 * blast)
			if _crossed(1.65, delta):
				if _bell.stream and not _game.sfx.muted:
					_bell.play()
				_game.sfx.play("hammer_floor", -8.0, 0, 0.65)
			var shake := sin(shot_time * 45.0) * blast if _game.cam_director.shake_enabled else 0.0
			_stage.frame(Relics.BELL + Vector3(-1.75 + 2.20 * t, -3.5 - 0.84 * s, 4.87 - t * 0.88),
				Relics.BELL + Vector3(0.2 * s, -1.73 + 0.05 * shake, 0), 53.0, 0.5, 0.04, 3.0 - 4.0 * s + shake)
		"rise":
			var rise := smoothstep(0.12, 0.72, t)
			# Rewind only the stand-in's fall, never the live enemy or its AI.
			if t < 0.78:
				_guard._pose_time = maxf(0.0, 0.88 - 0.72 * rise - delta)
			elif _guard._pose == "death":
				_guard.play_pose("idle")
			_guard.advance_pose(delta)
			_stage.frame(GUARD + Vector3(2.85 - 1.85 * t, 0.38 + rise * 0.64, 0.89 + t * 1.68),
				GUARD + Vector3(0, 0.43 + rise * 1.06, -1.17 + rise * 1.17), 43.0 - s * 6.0, 0.51, 0.085, 4.0 - rise * 4.0)
			if _crossed(1.03, delta):
				_game.sfx.play("armor_hit", -10.0, 0.0, 0.69)
			if _crossed(2.65, delta):
				_game.sfx.play("step_alt", -8.0, 0.0, 0.85)
		"mason":
			hero.speech_accent = 0.48 * sin(shot_time * 3.0) + 0.48
			_stage.frame(hero.position + Vector3(-0.80 + 0.95 * t, 1.68 - 0.39 * s, 2.02 - 0.34 * t),
				hero.position + Vector3(-0.05, 1.52, 0), 34.0, 0.59, 0.14)
			if _crossed(2.46, delta):
				_game.sfx.play("equip", -12, 0, 0.81)
		"bridge":
			_stage.frame(Vector3(-2.28 + 1.0 * t, 2.53 - 0.69 * t, -36.58 - 4.03 * t),
				Vector3(0.33, 2.27, -49.1), 51.0, 0.5, 0.02)
		"well":
			_stage.frame(WELL + Vector3(3.65 - 1.4 * s, 1.54 + 1.0 * t, 4.36 - 0.76 * t),
				WELL + Vector3.UP * 1.25, 46.0 - 2.0 * t, 0.47, 0.078, -1.6 + s * 2.64)
		"gate":
			hero.position = Vector3(0, 0, 0.94 - 2.65 * t)
			_stage.frame(Vector3(1.36 - 1.09 * t, 2.39 - 0.55 * s, 3.42 - 2.19 * t),
				Vector3(-1.73 + t * 0.7, 1.68, -7.5), 54.0, 0.47)
			for step in 8:
				if _crossed(0.23 + step * 0.462, delta):
					_game.sfx.play_step()
		"vow", "fallen":
			if shot == "fallen":
				_stage.frame(THRONE + Vector3(4.22 - 0.78 * t, 1.05 + 0.57 * s, 2.96),
					THRONE + Vector3(-0.19, 0.98, 0), 39.0, 0.53, 0.035, -3.0 + 2.0 * t)
			else:
				# Plant a knee without the recoil at the start of a defeat.
				hero._pose_time = maxf(0, 0.30 + 0.64 * smoothstep(0.10, 0.84, t) - delta)
				hero.advance_pose(delta)
				_stage.frame(THRONE + Vector3(-4.68 + 0.28 * t, 1.14, 2.68 - 0.95 * t),
					THRONE + Vector3(-0.39, 1.12, 0.99), 47.0, 0.5, 0.045)
		"seals", "names":
			_props.unseal(t, shot == "names")
			if shot == "names":
				_stage.fill.light_energy = 16.0 * s
				_stage.veil.set_shader_parameter("dawn", s)
				if _crossed(1.45, delta):
					_game.sfx.play("spell", -14.0, 0.0, 0.78)
			var elevation := (-0.43 + 0.48 * t) if shot == "names" else (0.61 - 0.39 * t)
			_stage.frame(Relics.ALTAR + Vector3(-1.85 + 2.4 * t, elevation, 6.5 - 0.87 * t),
				Relics.ALTAR + Vector3.UP * (0.44 * t), 38.0, 0.5, 0.0 if shot == "names" else 0.054)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _skip:
		_finger = -1
		_skip.modulate = Color.WHITE

func _input(event: InputEvent) -> void:
	if _done or not _game:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_SPACE]:
		get_viewport().set_input_as_handled()
		skip()
	elif event is InputEventScreenTouch and _skip:
		var inside := _skip.get_global_rect().has_point(event.position)
		if event.pressed and inside and _finger == -1:
			_finger = event.index
			_skip.modulate = UI.GOLD
		elif not event.pressed and event.index == _finger:
			_finger = -1
			_skip.modulate = Color.WHITE
			if inside and not event.canceled:
				skip()
		get_viewport().set_input_as_handled()

func skip() -> void:
	if _done:
		return
	_done = true
	set_process(false)
	set_process_input(false)
	if _bell.playing:
		_bell.stop()
	_game.sfx.voice.clear_scene()
	_layer.hide()
	_stage.release()
	finished.emit()

## An inharmonic bronze strike. The higher partials lose energy much faster
## than the two beating hum tones; the tail carries into the resurrection.
static func _cast_bell() -> AudioStreamWAV:
	const RATE := 22050
	const COUNT := RATE * 5
	var pcm := PackedByteArray()
	pcm.resize(COUNT * 2)
	for i in COUNT:
		var t := float(i) / RATE
		var hum := 0.19 * sin(TAU * 73.4 * t) + 0.15 * sin(TAU * 74.1 * t)
		var body := 0.21 * sin(TAU * 147.1 * t) + 0.13 * sin(TAU * 176.5 * t) + 0.08 * sin(TAU * 296.2 * t)
		var edge := 0.08 * sin(TAU * 419.2 * t) + 0.07 * sin(TAU * 617.4 * t) + 0.055 * sin(TAU * 1032.6 * t)
		var wave := hum * exp(-t * 0.82) + body * exp(-t * 1.39) + edge * exp(-t * 3.1)
		wave *= smoothstep(0, 0.014, t) * smoothstep(0.0, 0.28, 5.0 - t)
		pcm.encode_s16(i * 2, clampi(roundi(wave * 32767), -32767, 32767))
	var stream := AudioStreamWAV.new()
	stream.mix_rate = RATE
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.data = pcm
	return stream
