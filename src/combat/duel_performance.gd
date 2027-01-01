extends RefCounted

## A fighter's entrance and last attempt to recover. The attack that
## actually killed them is independent (FinishBeat). No combat RNG here.
enum Call { SALUTE, KNOCK, POINT, CROSS, HUNT, PLANT, WHEEL, WALL, RAM, ROAR, HOIST, IGNITE }
enum Loss { RIM, OATH, TURN, CROWN, RATTLE, SCISSORS, SLIP, REACH, PROP, LEVER, TOWER, DRAG, ROLL, KNEEL, ROCK, STALL }
enum Sign { PEEK, BAR, WEIGH, BECKON, BOW, DISMISS, SCRAPE, THROAT, VOW, SKY, TWIRL, CROUCH,
	INSPECT, HISS, CACKLE, VEIL, PROD, HAUL, DRUM, FLINCH, CHEST, SNIFF, WAKE, QUAKE, COMMAND, LOCK }
enum Reply { BARGE, RISE, SIDE, LOW, POINT, HIGH, BIND, HOOK, PLUNGE, REVERSE }
enum Release { KEEP, SWORD, GUARD, BOTH }
const Family := EBTypes.EnemyArchetype

# Blocking in chronological order: approach / challenge / parting gesture,
# then failed recovery / hero's answer / what is knocked loose. Last three
# columns are the supporting side, entrance seconds, post-contact seconds.
const CAST := {
	"iron_guard": [Sign.PEEK, Call.KNOCK, Sign.BAR, Loss.RIM, Reply.BARGE, Release.GUARD, 0.70, 4.25, 4.65],
	"hedge_knight": [Sign.WEIGH, Call.SALUTE, Sign.BECKON, Loss.RIM, Reply.HOOK, Release.SWORD, -0.83, 4.05, 4.32],
	"cavalier": [Sign.TWIRL, Call.POINT, Sign.DISMISS, Loss.TURN, Reply.REVERSE, Release.GUARD, 0.92, 4.32, 4.51],
	"rogue_knight": [Sign.SCRAPE, Call.KNOCK, Sign.THROAT, Loss.TURN, Reply.LOW, Release.SWORD, -1.0, 4.62, 4.78],
	"knight_templar": [Sign.BOW, Call.SALUTE, Sign.VOW, Loss.OATH, Reply.POINT, Release.KEEP, 0.65, 4.76, 5.30],
	"warden": [Sign.DRUM, Call.WALL, Sign.BECKON, Loss.TOWER, Reply.LOW, Release.SWORD, -0.81, 4.52, 4.97],
	"inferno_paladin": [Sign.SKY, Call.POINT, Sign.TWIRL, Loss.RIM, Reply.HIGH, Release.SWORD, 0.96, 4.45, 4.72],
	"frost_paladin": [Sign.VEIL, Call.KNOCK, Sign.DISMISS, Loss.OATH, Reply.BARGE, Release.GUARD, -0.86, 4.73, 5.14],
	"storm_paladin": [Sign.FLINCH, Call.SALUTE, Sign.SKY, Loss.TURN, Reply.BIND, Release.SWORD, 0.75, 4.11, 4.57],
	"venom_paladin": [Sign.INSPECT, Call.POINT, Sign.CROUCH, Loss.OATH, Reply.SIDE, Release.SWORD, -1.0, 4.41, 4.88],
	"sun_champion": [Sign.VOW, Call.SALUTE, Sign.COMMAND, Loss.CROWN, Reply.HIGH, Release.GUARD, 0.90, 4.86, 5.39],
	"skeleton_knight": [Sign.WAKE, Call.KNOCK, Sign.HISS, Loss.RATTLE, Reply.LOW, Release.BOTH, -0.89, 4.20, 4.50],
	"assassin": [Sign.BOW, Call.CROSS, Sign.FLINCH, Loss.SCISSORS, Reply.RISE, Release.BOTH, 1.0, 3.92, 4.46],
	"wood_jester": [Sign.CACKLE, Call.HUNT, Sign.TWIRL, Loss.SLIP, Reply.HOOK, Release.GUARD, -0.91, 4.15, 4.34],
	"marrow_fiend": [Sign.HISS, Call.CROSS, Sign.CHEST, Loss.RATTLE, Reply.HIGH, Release.SWORD, 0.82, 3.86, 4.40],
	"shadow_reaver": [Sign.VEIL, Call.HUNT, Sign.THROAT, Loss.REACH, Reply.SIDE, Release.BOTH, -0.88, 4.25, 4.85],
	"void_stalker": [Sign.CROUCH, Call.CROSS, Sign.VEIL, Loss.SLIP, Reply.BIND, Release.BOTH, 0.77, 4.48, 4.64],
	"horned_guardian": [Sign.HAUL, Call.PLANT, Sign.PROD, Loss.PROP, Reply.POINT, Release.KEEP, 0.79, 4.66, 5.12],
	"rookbane": [Sign.SCRAPE, Call.WHEEL, Sign.BAR, Loss.LEVER, Reply.BARGE, Release.SWORD, -0.97, 4.50, 4.92],
	"plated_sorok": [Sign.PROD, Call.WHEEL, Sign.SKY, Loss.PROP, Reply.REVERSE, Release.KEEP, -0.87, 4.34, 5.06],
	"blood_sentinel": [Sign.VOW, Call.PLANT, Sign.HAUL, Loss.LEVER, Reply.RISE, Release.SWORD, 0.93, 4.89, 4.78],
	"brute": [Sign.SNIFF, Call.RAM, Sign.DRUM, Loss.ROLL, Reply.HOOK, Release.GUARD, 0.86, 4.31, 4.92],
	"executioner": [Sign.WEIGH, Call.RAM, Sign.SCRAPE, Loss.DRAG, Reply.SIDE, Release.SWORD, -0.97, 5.11, 5.38],
	"iron_warden": [Sign.WAKE, Call.WALL, Sign.QUAKE, Loss.DRAG, Reply.LOW, Release.GUARD, 0.75, 4.95, 5.27],
	"feral_troll": [Sign.CHEST, Call.ROAR, Sign.SNIFF, Loss.ROLL, Reply.RISE, Release.SWORD, -0.99, 5.23, 5.26],
	"iron_golem": [Sign.WAKE, Call.HOIST, Sign.QUAKE, Loss.KNEEL, Reply.PLUNGE, Release.SWORD, 0.84, 5.42, 5.82],
	"plated_golem": [Sign.LOCK, Call.ROAR, Sign.CHEST, Loss.ROCK, Reply.LOW, Release.SWORD, 0.92, 5.08, 5.41],
	"stone_titan": [Sign.QUAKE, Call.HOIST, Sign.COMMAND, Loss.ROCK, Reply.PLUNGE, Release.KEEP, -0.89, 5.57, 5.92],
	"wick_keeper": [Sign.SKY, Call.SALUTE, Sign.PEEK, Loss.RIM, Reply.POINT, Release.BOTH, 0.86, 4.28, 4.81],
	"bell_founder": [Sign.WEIGH, Call.WALL, Sign.DRUM, Loss.TOWER, Reply.BARGE, Release.GUARD, -0.75, 4.94, 5.16],
	"sluice_diver": [Sign.CROUCH, Call.HUNT, Sign.BAR, Loss.SCISSORS, Reply.HOOK, Release.SWORD, 0.87, 4.08, 4.61],
	"bone_fisher": [Sign.BAR, Call.WHEEL, Sign.PROD, Loss.PROP, Reply.RISE, Release.KEEP, -0.88, 4.63, 5.08],
	"tide_bearer": [Sign.SNIFF, Call.HOIST, Sign.CHEST, Loss.KNEEL, Reply.RISE, Release.SWORD, -0.90, 5.51, 5.73],
	"mute_cantor": [Sign.VOW, Call.KNOCK, Sign.BOW, Loss.OATH, Reply.REVERSE, Release.GUARD, -0.77, 4.89, 5.23],
	"stone_scribe": [Sign.WAKE, Call.RAM, Sign.BAR, Loss.DRAG, Reply.BIND, Release.SWORD, 0.95, 4.97, 5.28],
	"the_dark_knight": [Sign.SCRAPE, Call.POINT, Sign.VEIL, Loss.CROWN, Reply.BIND, Release.SWORD, -0.93, 5.62, 6.12],
	"the_god_king": [Sign.COMMAND, Call.KNOCK, Sign.DISMISS, Loss.CROWN, Reply.POINT, Release.BOTH, 1.0, 6.12, 6.52],
	"kuero": [Sign.TWIRL, Call.HUNT, Sign.BECKON, Loss.SCISSORS, Reply.REVERSE, Release.SWORD, -1.0, 4.82, 5.33],
	"gortoel": [Sign.DRUM, Call.ROAR, Sign.QUAKE, Loss.KNEEL, Reply.HIGH, Release.SWORD, -1.0, 5.84, 6.18],
	"ealoseum": [Sign.HISS, Call.RAM, Sign.THROAT, Loss.TOWER, Reply.BIND, Release.BOTH, 0.99, 5.36, 5.87],
	"zero_mech": [Sign.LOCK, Call.IGNITE, Sign.PROD, Loss.STALL, Reply.POINT, Release.SWORD, 0.92, 5.90, 6.33],
	"archarin": [Sign.INSPECT, Call.SALUTE, Sign.BOW, Loss.OATH, Reply.BIND, Release.KEEP, -0.97, 5.73, 6.37],
}
const SETTLE := 0.24
const PLANT := 0.265
const CHALLENGE := 0.43
const ANSWER := 0.755

var id: String
var family: int
var greeting: int
var opening: int
var taunt: int
var loss: int
var reply: int
var release: int
var lean: float
var duration: float
var closing: float
var approach: float
var accent: float
var answer_hit: float
var portrait_in := 0.214
var portrait_out := 0.664

func _init(enemy: Dictionary) -> void:
	id = enemy.get("id", "iron_guard")
	family = enemy.get("archetype", Family.SWORD_SHIELD)
	var row: Array = CAST.get(id, CAST.iron_guard)
	greeting = row[0]
	opening = row[1]
	taunt = row[2]
	loss = row[3]
	reply = row[4]
	release = row[5]
	lean = row[6]
	duration = row[7]
	closing = row[8]
	approach = 0.60 + 0.16 * float(enemy.get("weight", 0.0)) + 0.12 * absf(lean)
	accent = 0.295 if family == Family.DUAL_BLADE else (0.38 if giant() else 0.34)
	answer_hit = 0.48 if family == Family.DUAL_BLADE else (0.565 if giant() else 0.525)
	if enemy.get("is_boss", false):
		answer_hit += 0.031
	match opening:
		Call.CROSS, Call.HUNT:
			portrait_in = 0.225 # let the bow read before following the wrists
			portrait_out = 0.638
		Call.PLANT, Call.WHEEL:
			portrait_in = 0.289 # retain the full shaft for the sweeping step
			portrait_out = 0.626
		Call.WALL, Call.RAM:
			portrait_in = 0.178
			portrait_out = 0.686
		Call.ROAR, Call.HOIST, Call.IGNITE:
			portrait_in = 0.255
			portrait_out = 0.703
	if greeting in [Sign.SCRAPE, Sign.QUAKE]:
		portrait_in = 0.256
	elif greeting == Sign.COMMAND:
		portrait_in = 0.136
		portrait_out = 0.711

func giant() -> bool:
	return family == Family.GIANT_TITAN

func prone() -> bool:
	# A failing support hand takes the chest towards the ground. Let the
	# camera track that fall towards the player, not past the enemy mark.
	match loss:
		Loss.KNEEL, Loss.REACH, Loss.STALL: return true
		Loss.SCISSORS: return reply == Reply.RISE
		Loss.SLIP: return reply == Reply.HOOK
		Loss.DRAG, Loss.OATH: return reply == Reply.SIDE
		Loss.ROCK: return reply == Reply.PLUNGE
	return false

func kneels() -> bool:
	return loss in [Loss.KNEEL, Loss.OATH, Loss.PROP, Loss.TOWER, Loss.STALL]

func floor_beat() -> float:
	match loss:
		Loss.SCISSORS, Loss.SLIP: return 0.755
		Loss.ROLL, Loss.TURN: return 0.79
		Loss.CROWN, Loss.KNEEL, Loss.STALL: return 0.87
	return 0.81

func fall_start() -> float:
	# Give a heavier body more wall-clock time to tip, not a long,
	# constant-speed tilt starting before the last exchange.
	return floor_beat() - (1.09 if giant() else 0.84) / closing
