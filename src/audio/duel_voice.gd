extends AudioStreamPlayer

## One foreground voice. Timed lines belong to the duel clock, not audio
## callbacks: silence, pause and a skipped beat cannot delay the next attack.
const TEXT := {
	"gate": "这道门，你过不得。",
	"reply": "让路。",
	"stand": "门在人在！",
	"pursue": "跟得上吗？",
	"watch": "别眨眼。",
	"steel": "好一把利刃。",
	"oath": "我还没倒下。",
	"yield": "放下你的剑。",
	"defy": "你先。",
	"last": "到此为止。",
}
# Only the traveller keeps his two spoken answers. All enemy stresses
# come from the envelopes baked alongside the performances.
const STRESSES := {"reply": [0.11, 0.42], "defy": [0.10, 0.28]}
const REPLIES := {
	"reply": preload("res://assets/audio/voices/reply.ogg"),
	"defy": preload("res://assets/audio/voices/defy.ogg"),
}

## Dramatic captions for the castle's invented language. Creatures express
## the challenge in breath, body and armour alone.
const TAUNTS := {
	"iron_guard": "再走一步试试。",
	"hedge_knight": "这把剑，值点钱。",
	"cavalier": "你先。别让我等。",
	"rogue_knight": "你的头，比剑值钱。",
	"knight_templar": "以剑为誓。",
	"warden": "这里，只有死路。",
	"inferno_paladin": "你的盾，能挡住火吗？",
	"frost_paladin": "一剑就好。",
	"storm_paladin": "听见雷声就晚了。",
	"venom_paladin": "小伤也能要你的命。",
	"sun_champion": "抬头！看我！",
	"assassin": "左手？右手？",
	"wood_jester": "再来，再来！",
	"shadow_reaver": "看好你的背后。",
	"rookbane": "你过得了这一关吗？",
	"wick_keeper": "天亮之前，不准熄灯。",
	"bell_founder": "高塔钟鸣，凡人不得安眠。",
	"sluice_diver": "你也敢闯进地底禁区？",
	"bone_fisher": "要我把谁捞上来？",
	"the_dark_knight": "证明你的血脉配见吾王！",
	"the_god_king": "区区凡人，也敢直视不朽者？",
	"kuero": "愚蠢的凡人，踏入禁室便是自寻死路！",
	"gortoel": "永劫之刃的气息……你唤醒了禁忌！",
	"ealoseum": "今日，我们之中必有一人彻底死去。",
	"zero_mech": "侵入神王重生圣殿。交还永劫之刃。",
	"archarin": "当年我也曾站在你这个位置。可惜，你太天真了。",
}
const REEL := preload("res://assets/audio/voices/cast.wav")
const INDEX := preload("res://assets/audio/voices/cast.json")
enum Beat { SECOND, THIRD, ATTACK, HURT, FALL, RESIST }
# The two stage inserts share dramatic roles, not sound files.
const CAST := {
	"watch": ["gate", "stand"], "rogue": ["pursue", "watch"],
	"knight": ["steel", "oath"], "marshal": ["yield", "last"],
	"bone": ["hollow", "echo"], "beast": ["feral", "fang"],
	"stone": ["stone", "quarry"], "machine": ["iron", "quarry"],
}
const ANSWERS := {"gate": "reply", "yield": "defy"}

var takes: Dictionary[String, AudioStreamWAV] = {}
var taunt := ""
var _envelope: Dictionary = {}
var _attack_alt := false
var _hurt_alt := false
var role := "knight"
var caption := ""
var answering := false
var accent := 0.0
var focus := 0.0
var gain_db := 0.0
var silent := false
var _challenging := false
var _line := ""
var _take := ""
var _answer := ""
var _cue := ""
var _start := 0.0
var _reply_at := 0.0
var _end := 0.0

func assign(enemy: Dictionary, model: String) -> void:
	clear_scene()
	match model:
		"wraith", "skeleton_warrior": role = "bone"
		"dragonkin", "brute": role = "beast"
		"stone_golem": role = "stone"
		"robot_mech": role = "machine"
		"inquisitor": role = "rogue"
		_:
			role = "watch" if enemy.id == "iron_guard" else ("marshal" if enemy.is_boss else "knight")
	taunt = TAUNTS.get(enemy.id, "")
	_attack_alt = false
	_hurt_alt = false
	takes.clear()
	_envelope.clear()
	var actor: Dictionary = INDEX.data.get(enemy.id, INDEX.data.iron_guard)
	var pcm := REEL.data
	assert(REEL.format == AudioStreamWAV.FORMAT_16_BITS and not REEL.stereo and REEL.mix_rate == 24000)
	for key: String in actor:
		var part: Array = actor[key]
		var clip := AudioStreamWAV.new()
		clip.format = AudioStreamWAV.FORMAT_16_BITS
		clip.mix_rate = REEL.mix_rate
		clip.data = pcm.slice(2 * int(part[0]), 2 * (int(part[0]) + int(part[1])))
		clip.resource_name = "%s/%s" % [enemy.id, key]
		takes[key] = clip
		_envelope[key] = part[2]

func expression(seconds: float, key := "call") -> float:
	if seconds < 0 or not _envelope.has(key):
		return 0.0
	var values: Array = _envelope[key]
	var frame := (seconds + 0.035) * 25.0
	var i := floori(frame)
	if i + 1 >= values.size():
		return 0.0
	return 0.01 * lerpf(values[i], values[i+1], frame - i)

func _sound(key: String, gain: float, speed := 1.0) -> void:
	if silent or gain_db <= -79.9:
		return
	_challenging = false
	stream = takes[key] if takes.has(key) else REPLIES[key]
	volume_db = gain_db + gain
	pitch_scale = speed
	play()

func reaction(beat: int) -> void:
	if takes.is_empty() or not _line.is_empty() or (beat == Beat.ATTACK and playing):
		return
	match beat:
		Beat.ATTACK:
			_sound("attack2" if _attack_alt else "attack", -9.5)
			_attack_alt = not _attack_alt
		Beat.HURT:
			# A flurry gets one coherent exhale instead of restarting a
			# vowel on every contact. The edge still sounds every time.
			if playing and (stream == takes.hurt or stream == takes.hurt2) and get_playback_position() < 0.26:
				return
			_sound("hurt2" if _hurt_alt else "hurt", -7.8)
			_hurt_alt = not _hurt_alt
		Beat.RESIST: _sound("resist", -7.0)
		Beat.FALL: _sound("fall", -5.2)

func inhale() -> void:
	if takes.is_empty() or silent or gain_db <= -79.9:
		return
	_sound("inhale", -11.0)
	_challenging = true

func challenge() -> void:
	if takes.is_empty() or silent or gain_db <= -79.9:
		return
	_sound("call", -4.0)
	_challenging = true

func end_challenge() -> void:
	if _challenging:
		stop()
		_challenging = false

## Original dramatic captions accompany short CC0 invented-language
## performances. Never submit a player name or text to an external service.
func story_line(cue: String) -> void:
	if cue == "offer" or cue == "proclamation":
		var take := "second" if cue == "offer" else "call"
		if takes.has(take):
			_sound(take, -4.5, 0.92 if cue == "offer" else 0.96)
	elif REPLIES.has(cue):
		_sound(cue, -5.0, 0.96 if cue == "reply" else 1.02)

func has_dialogue(stage: int) -> bool:
	return TEXT.has(CAST[role][Beat.THIRD if stage == 3 else Beat.SECOND])

func begin_scene(stage: int, seconds: float) -> void:
	clear_scene()
	_take = "third" if stage == 3 else "second"
	_line = CAST[role][Beat.THIRD if stage == 3 else Beat.SECOND]
	_answer = ANSWERS.get(_line, "")
	_end = seconds
	_reply_at = seconds - (0.76 if not _answer.is_empty() else 0.0)
	# Leave the tail under the cut back to the next playable camera.
	_start = clampf(_reply_at - takes[_take].get_length() - 0.12, 0.08, minf(0.32, seconds * 0.24))

func advance(elapsed: float, fast: bool) -> void:
	if _line.is_empty():
		return
	var before := elapsed < _start
	answering = not _answer.is_empty() and elapsed >= _reply_at
	var key := _answer if answering else _line
	var start := _reply_at if answering else _start
	var end := _end if answering else _reply_at
	var local := elapsed - start
	var clip: AudioStream = REPLIES[key] if answering else takes[_take]
	var length := clip.get_length()
	var rate := clampf(length / maxf(0.1, end - start - 0.035), 1.0, 1.16)
	if not before and _cue != key:
		_cue = key
		# A long frame or fast-forward can cross an entire line. Never queue
		# it for later or restart it when the player releases the button.
		if not fast and local < 0.14:
			_sound(key if answering else _take, -3.0 if TEXT.has(key) else -5.0, rate)
	if fast and playing:
		stop()
	caption = ""
	accent = 0.0
	focus = 0.0
	if not before and elapsed < end:
		var envelope := smoothstep(0.0, 0.12, local) * smoothstep(0.0, 0.15, end - elapsed)
		if TEXT.has(key):
			caption = TEXT[key]
			focus = envelope * (-1.0 if answering else 1.0)
		if not answering:
			accent = expression(local * rate, _take) * envelope
		else:
			for peak: float in STRESSES[key]:
				var distance := absf(local * rate + 0.045 - peak)
				accent = maxf(accent, envelope * (1.0 - smoothstep(0.0, 0.16, distance)))

func clear_scene() -> void:
	stop()
	_challenging = false
	_line = ""
	_answer = ""
	_cue = ""
	caption = ""
	answering = false
	accent = 0.0
	focus = 0.0
