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
# Seconds in the trimmed clips, located from 50 ms energy peaks. Cue the
# neck just before a stress so the bone blend lands on it, even when muted.
const STRESSES := {
	"gate": [0.18, 0.54, 0.97], "reply": [0.11, 0.42], "stand": [0.22, 0.57, 0.88],
	"pursue": [0.08, 0.28, 0.68], "watch": [0.08, 0.33, 0.82],
	"steel": [0.19, 0.58, 0.98], "oath": [0.12, 0.82, 1.12],
	"yield": [0.18, 0.73, 1.03], "defy": [0.10, 0.28], "last": [0.12, 0.83, 1.07],
}

## Two inserts, exertion, loss of balance and fall. No words on a beast,
## automaton or revenant. The gate and the hall have a short call and answer.
enum Beat { SECOND, THIRD, ATTACK, HURT, FALL }
const CAST := {
	"watch": ["gate", "stand", "effort", "wound", "fall"],
	"rogue": ["pursue", "watch", "exhale", "effort", "wound"],
	"knight": ["steel", "oath", "helm_push", "helm_hurt", "helm_fall"],
	"marshal": ["yield", "last", "hall_push", "hall_hurt", "hall_fall"],
	"bone": ["hollow", "echo", "rasp", "snarl", "rattle"],
	"beast": ["feral", "fang", "snarl", "rasp", "growl"],
	"stone": ["stone", "quarry", "snarl", "growl", "rattle"],
	"machine": ["iron", "quarry", "rasp", "iron", "growl"],
}
const ANSWERS := {"gate": "reply", "yield": "defy"}

var clips: Dictionary[String, AudioStream] = {}
var role := "knight"
var caption := ""
var answering := false
var accent := 0.0
var focus := 0.0
var gain_db := 0.0
var silent := false
var _pitch := 1.0
var _line := ""
var _answer := ""
var _cue := ""
var _start := 0.0
var _reply_at := 0.0
var _end := 0.0

func _ready() -> void:
	for group: Array in CAST.values():
		for key: String in group:
			if not clips.has(key):
				clips[key] = load("res://assets/audio/voices/%s.ogg" % key)
	for key: String in ANSWERS.values():
		clips[key] = load("res://assets/audio/voices/%s.ogg" % key)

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
	_pitch = 1.0 - 0.12 * float(enemy.get("weight", 0.0))

func _sound(key: String, gain: float, speed: float) -> void:
	if silent or gain_db <= -79.9:
		return
	stream = clips[key]
	volume_db = gain_db + gain
	pitch_scale = speed
	play()

func reaction(beat: int) -> void:
	if not _line.is_empty() or (beat == Beat.ATTACK and playing):
		return
	var volume := -10.0 if beat == Beat.ATTACK else (-6.0 if beat == Beat.HURT else -3.0)
	_sound(CAST[role][beat], volume, _pitch)

func has_dialogue(stage: int) -> bool:
	return TEXT.has(CAST[role][Beat.THIRD if stage == 3 else Beat.SECOND])

func begin_scene(stage: int, seconds: float) -> void:
	clear_scene()
	_line = CAST[role][Beat.THIRD if stage == 3 else Beat.SECOND]
	_answer = ANSWERS.get(_line, "")
	_end = seconds
	_reply_at = seconds - (0.76 if not _answer.is_empty() else 0.0)
	# Leave the tail under the cut back to the next playable camera.
	_start = clampf(_reply_at - clips[_line].get_length() - 0.12, 0.08, seconds * 0.24)

func advance(elapsed: float, fast: bool) -> void:
	if _line.is_empty():
		return
	var before := elapsed < _start
	answering = not _answer.is_empty() and elapsed >= _reply_at
	var key := _answer if answering else _line
	var start := _reply_at if answering else _start
	var end := _end if answering else _reply_at
	var local := elapsed - start
	var length := clips[key].get_length()
	var rate := clampf(length / maxf(0.1, end - start - 0.035), 1.0, 1.16)
	if not before and _cue != key:
		_cue = key
		# A long frame or fast-forward can cross an entire line. Never queue
		# it for later or restart it when the player releases the button.
		if not fast and local < 0.14:
			_sound(key, -3.0 if TEXT.has(key) else -5.0, rate)
	if fast and playing:
		stop()
	caption = ""
	accent = 0.0
	focus = 0.0
	if not before and TEXT.has(key) and elapsed < end:
		caption = TEXT[key]
		var envelope := smoothstep(0.0, 0.12, local) * smoothstep(0.0, 0.15, end - elapsed)
		focus = envelope * (-1.0 if answering else 1.0)
		for peak: float in STRESSES[key]:
			var distance := absf(local * rate + 0.045 - peak)
			accent = maxf(accent, envelope * (1.0 - smoothstep(0.0, 0.16, distance)))

func clear_scene() -> void:
	stop()
	_line = ""
	_answer = ""
	_cue = ""
	caption = ""
	answering = false
	accent = 0.0
	focus = 0.0
