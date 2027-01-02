class_name EBCombatEngine
extends RefCounted

## Deterministic combat state machine.
## Zero rendering dependencies — driven by step(dt) and player action calls,
## emitting structured events for 3D rigs, VFX, audio, HUD, and headless tests.

const TIME_EPS: float = 1e-9
const IMPACT_FRACTION := 0.55
const PARRY_LEAD := 0.16
const ASSIST_LEAD := 0.32
const ASSIST_ANGLE := 48.0
const ASSIST_SWIPE := 28.0
# Feedback only. A narrowly timed read does not change success, RNG,
# the size of the counter window or the chance to expose a joint.
const CLEAN_PARRY_LEAD := 0.085
const CLEAN_PARRY_ANGLE := 14.0
const DODGE_WINDOW_BASE: float = 0.38
const DODGE_WINDOW_HOLD_MAX: float = 0.58
# A clean ending buys time *inside* the dodge break. Durations here are
# battle seconds. At most 0.88 extra seconds, still shorter than a parry.
const RUSH_MIN := 2
const RUSH_RATE := 0.25
const RELEASE_RATE := 0.50
const RELEASE_SPAN := 0.16
const BREAK_DURATIONS := {
	EBTypes.BreakKind.PARRY: 3.0,
	EBTypes.BreakKind.DODGE: 2.0,
	EBTypes.BreakKind.BLOCK: 1.5,
	EBTypes.BreakKind.SUPER: 4.8,
	EBTypes.BreakKind.CLASH: 3.4,
	EBTypes.BreakKind.STAB: 2.4,
	EBTypes.BreakKind.SHOCK: 0.9,
}
const DOT_INTERVAL: float = 1.0 / 3.0
const DOT_TOTAL_TICKS: int = 10
const BURN_INTERVAL := 0.5
const BURN_TICKS := 3
const BURN_TICK_RATIO := 0.20
const CHILL_MOVES := 2
const CHILL_SPEED := 0.70
const RUNE_RATE := 0.80
const CAST_RATE := 0.88
const CAST_SPAN := 0.32
const DARK_DRAIN_RATIO := 0.30
const CLASH_DURATION: float = 2.6
const CLASH_TAPS_NEEDED: int = 8
const CLASH_SINGLE_LIMIT := 2.05
const CLASH_DOUBLE_LIMIT := 0.85
const Motion := preload("res://src/core/duel_motion.gd")
const Elements := preload("res://src/core/element_rules.gd")
const BLADE_RELEASE := 0.22
const CHAIN_STAB_DELAY := 0.25
const STAB_BREAK_BONUS := 0.60

var phase: int = EBTypes.CombatPhase.INTRO
var phase_timer: float = 0.0
var battle_time: float = 0.0
var arrival_left := 0.0

# Player combat state
var player_max_hp: int = 600
var player_hp: int = 600
var player_attack: int = 12
var player_element: int = EBTypes.Element.NONE
var player_element_power: int = 0
var player_shield_stat: int = 10
var player_shield_max: int = 10
var player_shield_hp: int = 10
var player_resistances: Array = []
var player_magic_stat: int = 1
var player_spells: Array = [] # [{id: SpellId, level: int}]
var player_level: int = 1

var super_charge: float = 0.0 # 0..100
var magic_charge: float = 0.0 # 0..100

var is_blocking: bool = false
var parry_assist := true
var dodge_side: int = EBTypes.DodgeSide.NONE
var dodge_timer: float = 0.0
var dodge_held: bool = false
var _dodge_extension_left := 0.0
var magic_drawing: bool = false
var _cast_left := 0.0

# Enemy combat state
var enemy: Dictionary = {}
var enemy_max_hp: int = 300
var enemy_hp: int = 300
var current_chain: Array = []
var chain_index: int = 0
var current_move: Dictionary = {}
var move_resolved: bool = false
var consecutive_dodges: int = 0
var consecutive_blocks: int = 0
var consecutive_parries: int = 0
var _chain_defended := false

# God King & 3-segment (2/3 HP & 1/3 HP) mid-battle cutscene flags
var enemy_stage: int = 1            # 1 (100-67%), 2 (66-34%), 3 (33-0%)
var stage2_triggered: bool = false
var stage3_triggered: bool = false
var active_cutscene_style: String = ""
var god_king_choice_done: bool = false
var god_king_arena_shifted: bool = false
# A clash owns the input. A stab is an optional opportunity inside a
# recovery or earned break, never an extra phase that stops the fight.
var clash_taps: int = 0
var stab_targets_left: int = 0
var _spot := Motion.Spot.NONE
var _spot_at := 0.0

# Break & combo state
var break_kind: int = EBTypes.BreakKind.NONE
var rush_dodges := 0
var _rush_left := 0.0
var combo_tracker: EBGestureDetector.ComboTracker = EBGestureDetector.ComboTracker.new()

# One damage schedule per victim and element, each with its own deadline.
var active_dots: Array[Dictionary] = []
var incoming_dots: Array[Dictionary] = []
var _pending_chill := 0

# Snapshot for exact "Restart Battle"
var _initial_player: Dictionary = {}
var _initial_enemy: Dictionary = {}

# Battle telemetry for exact 5-component XP rewards & achievements
var stats: Dictionary = {}
var events: Array[Dictionary] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

func _init(seed_val: int = -1) -> void:
	if seed_val >= 0:
		_rng.seed = seed_val
	else:
		_rng.randomize()

func start_battle(player_snapshot: Dictionary, enemy_def: Dictionary) -> void:
	_initial_player = player_snapshot.duplicate(true)
	_initial_enemy = enemy_def.duplicate(true)
	_apply_player(player_snapshot)
	_apply_enemy(enemy_def)
	_reset_telemetry()
	phase = EBTypes.CombatPhase.NEUTRAL
	phase_timer = 0.85
	battle_time = 0.0
	events.clear()
	_emit("battle_started", {"enemy_id": enemy.get("id", ""), "enemy_level": enemy.get("level", 1)})

## Optional time before the opening guard. The first accepted action
## can cut it short. It never charges a spell or spends the speed bonus.
func stage_arrival(seconds: float, follow_up := false) -> void:
	if phase != EBTypes.CombatPhase.NEUTRAL or (battle_time > 0.0 and not follow_up) or not is_finite(seconds):
		return
	_skip_arrival()
	arrival_left = maxf(0.0, seconds - phase_timer)
	phase_timer += arrival_left

func _skip_arrival() -> void:
	if arrival_left > 0.0:
		phase_timer -= arrival_left
		arrival_left = 0.0

## Restart from the pre-fight snapshots, without spending or settling rewards.
func restart_battle() -> void:
	if _initial_player.is_empty() or _initial_enemy.is_empty():
		return
	start_battle(_initial_player, _initial_enemy)
	_emit("battle_restarted", {})

## Seamless zero-heal transition (e.g. Zero Mech -> Archarin!).
func transition_follow_up_enemy(next_enemy_def: Dictionary) -> void:
	_apply_enemy(next_enemy_def)
	phase = EBTypes.CombatPhase.NEUTRAL
	phase_timer = 0.9
	_emit("follow_up_boss", {"enemy_id": enemy.get("id", ""), "player_hp": player_hp})

func _apply_player(p: Dictionary) -> void:
	player_max_hp = maxi(1, int(p.get("max_hp", 600)))
	player_hp = clampi(int(p.get("hp", player_max_hp)), 1, player_max_hp)
	player_attack = maxi(1, int(p.get("attack", 12)))
	player_element = int(p.get("element", EBTypes.Element.NONE))
	player_element_power = maxi(0, int(p.get("element_power", 0)))
	player_shield_stat = maxi(1, int(p.get("shield", 10)))
	player_shield_max = player_shield_stat
	player_shield_hp = player_shield_max
	player_resistances = p.get("resistances", []).duplicate()
	player_magic_stat = maxi(1, int(p.get("magic", 1)))
	player_spells = p.get("spells", []).duplicate(true)
	player_level = maxi(1, int(p.get("level", 1)))
	super_charge = clampf(float(p.get("super_charge", 0.0)), 0.0, 100.0)
	magic_charge = clampf(float(p.get("magic_charge", 100.0 if not player_spells.is_empty() else 0.0)), 0.0, 100.0)

func _clear_actions() -> void:
	_skip_arrival()
	is_blocking = false
	_cancel_dodge()
	magic_drawing = false
	_cast_left = 0.0
	clash_taps = 0
	_clear_stab()
	_clear_break()

func _apply_enemy(e: Dictionary) -> void:
	enemy = e.duplicate(true)
	enemy_max_hp = maxi(1, int(enemy.get("max_hp", 300)))
	enemy_hp = enemy_max_hp
	current_chain = []
	chain_index = 0
	current_move = {}
	move_resolved = false
	consecutive_dodges = 0
	consecutive_blocks = 0
	consecutive_parries = 0
	enemy_stage = 1
	stage2_triggered = false
	stage3_triggered = false
	active_cutscene_style = ""
	god_king_choice_done = false
	god_king_arena_shifted = false
	_chain_defended = false
	_clear_actions()
	active_dots.clear()
	incoming_dots.clear()
	_pending_chill = 0

func _reset_telemetry() -> void:
	stats = {
		"damage_taken": 0,
		"damage_dealt": 0,
		"physical_dealt": 0,
		"elemental_dealt": 0,
		"elemental_taken": 0,
		"elemental_blocked": 0,
		"life_stolen": 0,
		"enemy_stolen": 0,
		"clean_parries": 0,
		"parries": 0,
		"dodges": 0,
		"dodge_rushes": 0,
		"blocks": 0,
		"stabs": 0,
		"clashes_won": 0,
		"combos": 0,
		"huge_hits": 0,
		"mega_hits": 0,
		"ultra_hits": 0,
		"supers_used": 0,
		"spells_cast": 0,
		"scratch_hits": 0,
		"shield_broken": false,
		"joined_god_king": false,
	}

func pop_events() -> Array[Dictionary]:
	var out: Array[Dictionary] = events.duplicate(true)
	events.clear()
	return out

func _emit(kind: String, payload: Dictionary) -> void:
	var ev: Dictionary = payload.duplicate(true)
	ev["type"] = kind
	ev["time"] = battle_time
	events.append(ev)

func _clock_stopped() -> bool:
	return phase in [EBTypes.CombatPhase.INTRO, EBTypes.CombatPhase.VICTORY,
		EBTypes.CombatPhase.DEFEAT, EBTypes.CombatPhase.GOD_KING_CHOICE]

func _can_act() -> bool:
	# The clash owns input; a blue circle does not.
	return not _clock_stopped() and phase not in [EBTypes.CombatPhase.PHASE_TRANSITION,
		EBTypes.CombatPhase.CLASH_QTE]

func _finish_battle(result: int) -> void:
	_clear_actions()
	active_dots.clear()
	incoming_dots.clear()
	_pending_chill = 0
	active_cutscene_style = ""
	phase = result
	phase_timer = 0.0

## Stop at each impact, phase boundary or tick. Carry unused time into the
## next state, but never charge a new timer for time spent in the old state.
func step(dt: float) -> void:
	if dt <= 0.0 or not is_finite(dt):
		return
	var remaining := dt
	if arrival_left > 0.0:
		var spent := minf(remaining, arrival_left)
		arrival_left -= spent
		phase_timer -= spent
		remaining -= spent
	while remaining > 0.0 and not _clock_stopped():
		var previous_phase := phase
		var boundary := 0.0
		if phase == EBTypes.CombatPhase.ENEMY_ACTIVE and not move_resolved:
			boundary = float(current_move.get("active", 0.22)) * (1.0 - IMPACT_FRACTION)
		var rate := focus_rate()
		# Runes slow only the opponent. Poison, recharge, the speed
		# bonus and the player's input windows don't borrow this time.
		var tempo := enemy_rate()
		var elapsed := minf(remaining * rate, maxf(0.0, phase_timer - boundary) / tempo)
		if _cast_left > 0.0:
			elapsed = minf(elapsed, _cast_left)
		if rate < 1.0:
			# A tick, stage change or long frame can straddle either speed
			# change. Only consume the time actually spent at this rate.
			elapsed = minf(elapsed, _rush_left - (RELEASE_SPAN if rate == RUSH_RATE else 0.0))
		for dot in active_dots:
			elapsed = minf(elapsed, maxf(0.0, float(dot["timer"])))
		# Holding fast-forward must never damage the player while they are
		# locked out of healing. Resume from the same fraction after the cut.
		var vulnerable := phase != EBTypes.CombatPhase.PHASE_TRANSITION
		if vulnerable:
			for dot in incoming_dots:
				elapsed = minf(elapsed, maxf(0.0, float(dot.timer)))

		var input_time := elapsed / rate
		remaining -= input_time
		_rush_left = maxf(0.0, _rush_left - elapsed)
		_cast_left = maxf(0.0, _cast_left - elapsed)
		battle_time += elapsed
		phase_timer -= elapsed * tempo
		_step_player_timers(elapsed, input_time)
		# A simultaneous lethal tick or stage change cancels the pending strike.
		var ticked := _step_dots(active_dots, elapsed, false)
		if vulnerable and not _clock_stopped():
			_step_dots(incoming_dots, elapsed, true)
		if ticked and not _clock_stopped():
			_check_enemy_stage()
		if phase == previous_phase and phase_timer <= boundary + TIME_EPS:
			_advance_phase()

func _step_player_timers(dt: float, input_time: float) -> void:
	if stab_targets_left > 0 and battle_time + TIME_EPS >= _spot_at + Motion.STAB_SPAN:
		_clear_stab()
	# Passive magic charge scales with Magic stat
	if not player_spells.is_empty() and magic_charge < 100.0:
		var charge_rate: float = 5.5 + float(player_magic_stat) * 0.45
		magic_charge += charge_rate * dt
		if magic_charge >= 100.0 - TIME_EPS:
			magic_charge = 100.0

	# Update player dodge window
	if dodge_side != EBTypes.DodgeSide.NONE:
		dodge_timer -= input_time
		if dodge_timer <= TIME_EPS:
			dodge_timer = 0.0
			dodge_side = EBTypes.DodgeSide.NONE
			dodge_held = false

func _advance_phase() -> void:
	match phase:
		EBTypes.CombatPhase.NEUTRAL:
			_begin_next_chain()
		EBTypes.CombatPhase.ENEMY_WINDUP:
			phase = EBTypes.CombatPhase.ENEMY_ACTIVE
			phase_timer = float(current_move.get("active", 0.22))
			move_resolved = false
			_emit("enemy_strike_active", {"move": current_move})
		EBTypes.CombatPhase.ENEMY_ACTIVE:
			if not move_resolved:
				_resolve_enemy_impact()
			elif rush_pending():
				# The last edge is clear. Catch the missed stroke here, before
				# the ordinary recovery can take the opponent back to guard.
				_advance_chain_or_neutral()
			else:
				phase = EBTypes.CombatPhase.ENEMY_RECOVERY
				phase_timer = float(current_move.get("recovery", 0.24))
				# The weapon has now passed the player. A missed rush can
				# expose the flank BETWEEN blows, before the chain resumes.
				var spot := int(current_move.get("overreach", 0))
				if spot and consecutive_dodges > 0 and chain_index + 1 < current_chain.size():
					phase_timer = maxf(phase_timer, Motion.OVERREACH)
					_offer_stab(spot, Motion.RECOIL)
					_emit("overextended", {"duration": phase_timer})
		EBTypes.CombatPhase.ENEMY_RECOVERY:
			_advance_chain_or_neutral()
		EBTypes.CombatPhase.BREAK_WINDOW:
			_clear_stab()
			_clear_break()
			phase = EBTypes.CombatPhase.NEUTRAL
			phase_timer = 0.55
			_emit("break_ended", {})
		EBTypes.CombatPhase.CLASH_QTE:
			_receive_strike(false, true)
			if phase != EBTypes.CombatPhase.DEFEAT:
				phase = EBTypes.CombatPhase.NEUTRAL
				phase_timer = 0.65
		EBTypes.CombatPhase.PHASE_TRANSITION:
			active_cutscene_style = ""
			phase = EBTypes.CombatPhase.NEUTRAL
			phase_timer = 0.55
			_emit("cutscene_ended", {"stage": enemy_stage})

## Timeline seek for deterministic simulations. Held input in main advances
## the whole simulation and the camera together, not just the phase timer.
func fast_forward_cutscene(dt: float = 0.12) -> bool:
	if phase != EBTypes.CombatPhase.PHASE_TRANSITION or dt <= 0.0 or not is_finite(dt):
		return false
	phase_timer = maxf(0.0, phase_timer - dt * 3.5)
	return true

func _begin_next_chain() -> void:
	var chains: Array = enemy.get("chains", [])
	if chains.is_empty():
		phase_timer = 1.0
		return
	var idx: int = _rng.randi_range(0, chains.size() - 1)
	var base_chain: Array = chains[idx]
	# Preserve the draw order, including the zero-chance roll in stage one.
	var fury_chance: float = 0.0 if enemy_stage == 1 else (0.22 if enemy_stage == 2 else 0.48)
	var stepback := base_chain.size() >= 2 and _rng.randf() < fury_chance
	_start_chain(base_chain, stepback)

func _start_chain(base_chain: Array, stepback: bool) -> void:
	_skip_arrival()
	current_chain = EBEnemyCatalog.stage_chain(base_chain, enemy_stage, stepback)
	if current_chain.size() > base_chain.size():
		_emit("stepback_started", {"stage": enemy_stage})
	chain_index = 0
	consecutive_dodges = 0
	consecutive_blocks = 0
	consecutive_parries = 0
	_chain_defended = true
	_start_move(current_chain[0])

## Include the current swing until its recovery ends. A new cast refreshes
## the next two attacks; time in a break or cutscene spends no charges.
func chilled_moves_left() -> int:
	if phase in [EBTypes.CombatPhase.ENEMY_WINDUP, EBTypes.CombatPhase.ENEMY_ACTIVE, EBTypes.CombatPhase.ENEMY_RECOVERY] \
			and current_move.get("chilled", false):
		return mini(CHILL_MOVES, _pending_chill + 1)
	return _pending_chill

func _start_move(move: Dictionary) -> void:
	_clear_stab()
	current_move = move
	# Normalize legacy snapshots once, before the tell, strike and impact
	# consume the move. An explicitly physical technique stays physical.
	if not current_move.has("element"):
		current_move.element = enemy.get("element", EBTypes.Element.NONE)
	if _pending_chill > 0:
		# Scale the staged move once. Both animation events and the impact
		# boundary now use the same durations, without slowing the player.
		_pending_chill -= 1
		current_move = move.duplicate()
		current_move.chilled = true
		current_move.windup = float(move.get("windup", 0.55)) / CHILL_SPEED
		current_move.active = float(move.get("active", 0.22)) / CHILL_SPEED
		current_move.recovery = float(move.get("recovery", 0.24)) / CHILL_SPEED
	move_resolved = false
	phase = EBTypes.CombatPhase.ENEMY_WINDUP
	phase_timer = float(current_move.get("windup", 0.55))
	_emit("enemy_windup", {
		"dir": move["dir"],
		"kind": move["kind"],
		"element": current_move.element,
		"parryable": move["parryable"],
		"blockable": move["blockable"],
		"dodge_safe": move["dodge_safe"],
		"offhand": move.get("offhand", false),
		"feint": move.get("feint", false),
		"overreach": move.get("overreach", 0),
		"beat": move.get("beat", EBEnemyCatalog.Motion.Beat.OPEN),
		"windup": phase_timer,
	})

func _advance_chain_or_neutral() -> void:
	chain_index += 1
	if chain_index < current_chain.size():
		_start_move(current_chain[chain_index])
	else:
		# Alternating defenses is necessary against some chains. The last
		# defense determines recovery, but an earlier direct hit spoils it.
		if _chain_defended and consecutive_dodges > 0:
			_enter_break(EBTypes.BreakKind.DODGE)
			var spot := int(current_move.get("overreach", 0))
			if spot:
				_offer_stab(spot, Motion.RECOIL * focus_rate())
		elif _chain_defended and consecutive_blocks > 0:
			_enter_break(EBTypes.BreakKind.BLOCK)
		else:
			phase = EBTypes.CombatPhase.NEUTRAL
			phase_timer = 0.72

func rush_pending() -> bool:
	return phase == EBTypes.CombatPhase.ENEMY_ACTIVE and move_resolved and _chain_defended \
		and consecutive_dodges >= RUSH_MIN and chain_index + 1 == current_chain.size()

func focus_rate() -> float:
	if _rush_left > RELEASE_SPAN + TIME_EPS:
		return RUSH_RATE
	return RELEASE_RATE if _rush_left > TIME_EPS else 1.0

## Use the same clock for the tell, contact boundary and posed weapon.
## An earned opening, clash or cinematic has its own timer.
func enemy_rate() -> float:
	if phase not in [EBTypes.CombatPhase.NEUTRAL, EBTypes.CombatPhase.ENEMY_WINDUP,
			EBTypes.CombatPhase.ENEMY_ACTIVE, EBTypes.CombatPhase.ENEMY_RECOVERY]:
		return 1.0
	if magic_drawing:
		return RUNE_RATE
	return CAST_RATE if _cast_left > 0.0 else 1.0

## In the player's clock, excluding hit stops and the practice speed setting.
func counter_seconds() -> float:
	return phase_timer + maxf(0.0, _rush_left - RELEASE_SPAN) * (1.0 / RUSH_RATE - 1.0) \
		+ minf(_rush_left, RELEASE_SPAN) * (1.0 / RELEASE_RATE - 1.0)

func _clear_break() -> void:
	rush_dodges = 0
	_rush_left = 0.0
	break_kind = EBTypes.BreakKind.NONE
	combo_tracker.reset()

func _enter_break(kind: int, minimum := 0.0) -> void:
	_skip_arrival()
	move_resolved = true
	_clear_stab()
	_clear_break()
	break_kind = kind
	phase = EBTypes.CombatPhase.BREAK_WINDOW
	phase_timer = maxf(minimum, float(BREAK_DURATIONS.get(kind, 2.0)))
	if kind == EBTypes.BreakKind.DODGE and _chain_defended and consecutive_dodges >= RUSH_MIN:
		rush_dodges = consecutive_dodges
		_rush_left = RELEASE_SPAN + minf(0.24, 0.12 + 0.08 * (rush_dodges - RUSH_MIN))
		stats.dodge_rushes += 1
	_emit("enemy_broken", {"break_kind": kind, "duration": phase_timer, "rush": rush_dodges})

## Player pressed dodge left (-1) or right (+1).
func press_dodge(side: int) -> bool:
	if side != EBTypes.DodgeSide.LEFT and side != EBTypes.DodgeSide.RIGHT:
		return false
	if not _can_act():
		return false
	_skip_arrival()
	_clear_stab()
	if magic_drawing:
		magic_drawing = false
	is_blocking = false
	dodge_side = side
	dodge_held = true
	dodge_timer = DODGE_WINDOW_BASE
	_dodge_extension_left = DODGE_WINDOW_HOLD_MAX - DODGE_WINDOW_BASE
	_emit("player_dodge", {"side": side})
	return true

## Cap the total evasion, not the shrinking countdown. The pose consumes
## precisely the same time grant as the combat logic, including partial holds.
func hold_dodge_extend(dt: float) -> float:
	if not dodge_held or dodge_side == EBTypes.DodgeSide.NONE or dt <= 0.0 or not is_finite(dt):
		return 0.0
	var extra := minf(dt * 0.45, _dodge_extension_left)
	_dodge_extension_left -= extra
	dodge_timer += extra
	return extra

func release_dodge() -> void:
	dodge_held = false

## Releasing the button finishes the short step. Replacing the pose with
## another action, on the other hand, must also give up the invulnerability.
func _cancel_dodge() -> void:
	dodge_side = EBTypes.DodgeSide.NONE
	dodge_held = false
	dodge_timer = 0.0
	_dodge_extension_left = 0.0

## Player holds or releases shield block.
## Note: IB1 lets players slide directly off the shield button into a slash without lifting!
func set_block(active: bool) -> void:
	if active and not _can_act():
		return
	if active and player_shield_hp <= 0:
		is_blocking = false
		_emit("shield_cracked_refuse", {})
		return
	if active and magic_drawing:
		magic_drawing = false
	if active:
		_skip_arrival()
		_cancel_dodge()
		_clear_stab()
	is_blocking = active

func parry_lead() -> float:
	if not parry_assist:
		return PARRY_LEAD
	# Reserve the start of even the shortest return for its tell.
	return clampf(0.70 * float(current_move.get("windup", 0.0)), PARRY_LEAD, ASSIST_LEAD)

func parry_open() -> bool:
	if magic_drawing or move_resolved or not current_move.get("parryable", false):
		return false
	return phase == EBTypes.CombatPhase.ENEMY_ACTIVE or \
		(phase == EBTypes.CombatPhase.ENEMY_WINDUP and phase_timer <= parry_lead() + TIME_EPS)

func can_parry(angle: float) -> bool:
	return parry_open() and EBGestureDetector.is_parry_aligned(angle, current_move.angle,
		ASSIST_ANGLE if parry_assist else EBGestureDetector.PARRY_ANGLE_TOLERANCE_DEG)

func classify_swipe(start: Vector2, end: Vector2) -> Dictionary:
	# Only consume a short drag if it can actually turn this blow.
	# A tap, a counter, or a stroke on the wrong axis keeps its normal threshold.
	var short := parry_assist and can_parry((end - start).angle())
	return EBGestureDetector.classify_swipe(start, end,
		ASSIST_SWIPE if short else EBGestureDetector.DEFAULT_MIN_SWIPE_PX)

## Player swiped across the screen with angle & Dir8.
## Automatically routes to Parry if enemy strike is in parry window,
## else Full Hit (Break), Scratch Hit (between enemy swings), Blocked, or Missed!
func submit_slash(dir: int, swipe_angle: float, zone := EBTypes.HitZone.TORSO) -> Dictionary:
	if dir < EBTypes.Dir8.RIGHT or dir > EBTypes.Dir8.UP_RIGHT or not is_finite(swipe_angle):
		return {"hit": EBTypes.HitQuality.MISSED, "damage": 0}
	if not _can_act() or magic_drawing:
		return {"hit": EBTypes.HitQuality.MISSED, "damage": 0}
	_skip_arrival()

	# Slide-off-shield seamlessly drops guard and attacks!
	is_blocking = false
	_cancel_dodge()
	_clear_stab()

	# 1) Check Parry during late windup or active window
	if can_parry(swipe_angle):
		var active := float(current_move["active"])
		var lead := phase_timer + active * IMPACT_FRACTION
		if phase == EBTypes.CombatPhase.ENEMY_ACTIVE:
			lead -= active
		var clean := lead <= CLEAN_PARRY_LEAD + TIME_EPS and EBGestureDetector.is_parry_aligned(
			swipe_angle, float(current_move["angle"]), CLEAN_PARRY_ANGLE)
		return _on_parry_success(clean)

	# 2) Full Hit during Break Window (with Huge / Mega / Ultra combos!)
	if phase == EBTypes.CombatPhase.BREAK_WINDOW:
		var combo_res: Dictionary = combo_tracker.push_slash(dir)
		var mult: float = float(combo_res["multiplier"])
		var combo_kind: int = int(combo_res["combo"])
		if combo_kind != EBTypes.ComboKind.NONE:
			stats["combos"] += 1
			if combo_kind == EBTypes.ComboKind.HUGE:
				stats["huge_hits"] += 1
			elif combo_kind == EBTypes.ComboKind.MEGA:
				stats["mega_hits"] += 1
			elif combo_kind == EBTypes.ComboKind.ULTRA:
				stats["ultra_hits"] += 1
		var dmg: int = _apply_player_strike(EBTypes.HitQuality.FULL, mult, combo_kind, String(combo_res["label"]), "slash", dir, 0, zone)
		return {"hit": EBTypes.HitQuality.FULL, "damage": dmg, "combo": combo_kind, "label": combo_res["label"]}

	# 3) Missed during stepback charge or giant titan chop active frame
	var kind: int = int(current_move.get("kind", EBTypes.AttackKind.SLASH))
	if (phase == EBTypes.CombatPhase.ENEMY_WINDUP or phase == EBTypes.CombatPhase.ENEMY_ACTIVE) and (
		kind == EBTypes.AttackKind.STEPBACK_CHARGE or kind == EBTypes.AttackKind.TITAN_SMASH
	):
		_emit("player_hit_missed", {})
		return {"hit": EBTypes.HitQuality.MISSED, "damage": 0}

	# 4) Scratch Hit (20% physical only, no elemental!) between enemy moves
	if phase == EBTypes.CombatPhase.ENEMY_WINDUP or phase == EBTypes.CombatPhase.ENEMY_RECOVERY:
		stats["scratch_hits"] += 1
		var dmg: int = _apply_player_strike(EBTypes.HitQuality.SCRATCH, 0.20, EBTypes.ComboKind.NONE, "SCRATCH", "slash", dir, 0, zone)
		return {"hit": EBTypes.HitQuality.SCRATCH, "damage": dmg}

	# 5) Blocked (0% damage when hitting a guarding non-dizzy titan in NEUTRAL)
	_emit("player_hit_blocked", {"dir": dir})
	return {"hit": EBTypes.HitQuality.BLOCKED, "damage": 0}

func _on_parry_success(clean: bool) -> Dictionary:
	move_resolved = true
	stats["parries"] += 1
	consecutive_blocks = 0
	consecutive_dodges = 0
	consecutive_parries += 1
	_gain_rage(14.0)

	var is_chain_end: bool = (chain_index >= current_chain.size() - 1)
	var clash_roll: float = _rng.randf()
	var starts_clash := is_chain_end and clash_roll < float(current_move.get("clash_chance", 0.28))
	if clean and not starts_clash:
		stats.clean_parries += 1
	_emit("parry_success", {"consecutive": consecutive_parries, "dir": current_move["dir"],
		"starts_clash": starts_clash, "clean": clean})
	if starts_clash:
		phase = EBTypes.CombatPhase.CLASH_QTE
		phase_timer = CLASH_DURATION
		clash_taps = 0
		_emit("clash_started", {"taps_needed": CLASH_TAPS_NEEDED, "duration": CLASH_DURATION})
		return {"hit": EBTypes.HitQuality.FULL, "parry": true, "clash": true, "clean": clean, "damage": 0}

	# Do not silently delete the kick or sweep that follows two quick
	# parries. A normal parry disarms this blow, not the rest of the chain.
	if is_chain_end:
		_enter_break(EBTypes.BreakKind.PARRY)
		if _rng.randf() < float(current_move.get("stab_chance", 0.22)):
			_offer_stab(Motion.Spot.CHEST, BLADE_RELEASE)
	else:
		phase = EBTypes.CombatPhase.ENEMY_RECOVERY
		phase_timer = 0.20
	return {"hit": EBTypes.HitQuality.FULL, "parry": true, "clean": clean, "damage": 0}

func tap_clash() -> bool:
	if phase != EBTypes.CombatPhase.CLASH_QTE:
		return false
	clash_taps += 1
	_emit("clash_tap", {"taps": clash_taps, "needed": CLASH_TAPS_NEEDED})
	if clash_taps >= CLASH_TAPS_NEEDED:
		stats["clashes_won"] += 1
		# Winning always breaks the guard. A decisive push earns a single
		# target, a very fast one can chain two. No extra combat RNG draw.
		var elapsed := CLASH_DURATION - phase_timer
		_emit("clash_won", {})
		_enter_break(EBTypes.BreakKind.CLASH)
		if elapsed <= CLASH_SINGLE_LIMIT + TIME_EPS:
			var targets := 2 if elapsed <= CLASH_DOUBLE_LIMIT + TIME_EPS else 1
			_offer_stab(Motion.Spot.RIGHT_SHOULDER, BLADE_RELEASE, targets)
	return true

func _offer_stab(spot: int, delay: float, targets := 1) -> void:
	_spot = spot
	_spot_at = battle_time + delay
	stab_targets_left = targets

func _clear_stab() -> void:
	_spot = Motion.Spot.NONE
	_spot_at = 0.0
	stab_targets_left = 0

func opening_ratio() -> float:
	if not stab_targets_left or magic_drawing or phase not in [
			EBTypes.CombatPhase.ENEMY_RECOVERY, EBTypes.CombatPhase.BREAK_WINDOW]:
		return 0.0
	return Motion.opening_ratio(battle_time - _spot_at)

func stab_spot() -> int:
	return _spot if opening_ratio() > 0.0 else Motion.Spot.NONE

func tap_stab() -> int:
	var spot := stab_spot()
	if spot == 0:
		return 0
	var follow_up := stab_targets_left > 1
	var earned := counter_seconds() if phase == EBTypes.CombatPhase.BREAK_WINDOW else 0.0
	_clear_actions()
	stats["stabs"] += 1
	var dmg := _apply_player_strike(EBTypes.HitQuality.FULL, 2.0, EBTypes.ComboKind.NONE, "STAB!", "stab", EBTypes.Dir8.UP, spot, Motion.stab_zone(spot))
	# Never cut a longer earned break short. Death and threshold events
	# cancel the next target, even if this was the first of a double stab.
	if phase in [EBTypes.CombatPhase.ENEMY_RECOVERY, EBTypes.CombatPhase.BREAK_WINDOW]:
		_enter_break(EBTypes.BreakKind.STAB, earned + STAB_BREAK_BONUS)
		if follow_up:
			_offer_stab(Motion.Spot.LEFT_SHOULDER, CHAIN_STAB_DELAY)
	return dmg

## Once per encounter, not once per health segment. A chained opponent
## carries the same ledger. Only a new fight / full restart resets it.
func super_spent() -> bool:
	return stats.get("supers_used", 0) > 0

func _gain_rage(points: float) -> void:
	if not super_spent():
		super_charge = minf(100.0, super_charge + points)

func activate_super() -> bool:
	if super_spent() or super_charge < 100.0 or not _can_act():
		return false
	_skip_arrival()
	super_charge = 0.0
	magic_drawing = false
	is_blocking = false
	_cancel_dodge()
	stats["supers_used"] += 1
	_emit("super_activated", {})
	_enter_break(EBTypes.BreakKind.SUPER)
	return true

## Drawing does not stop a committed attack. Block, dodge or a hit
## immediately cancels the draw without spending the charge.
func begin_magic_draw() -> bool:
	if magic_charge < 100.0 or player_spells.is_empty() or magic_drawing or not _can_act():
		return false
	_skip_arrival()
	is_blocking = false
	_clear_stab()
	_cancel_dodge()
	magic_drawing = true
	_emit("magic_draw_started", {"spells": player_spells})
	return true

func cancel_magic_draw() -> void:
	magic_drawing = false

func get_equipped_spell_ids() -> Array[int]:
	var ids: Array[int] = []
	for sp in player_spells:
		ids.append(int(sp["id"]))
	return ids

func submit_magic_stroke(points: PackedVector2Array, recognizer: EBRuneRecognizer) -> Dictionary:
	if not magic_drawing or magic_charge < 100.0:
		return {"cast": false, "spell": EBTypes.SpellId.NONE}
	var allowed: Array[int] = get_equipped_spell_ids()
	var res: Dictionary = recognizer.recognize(points, allowed)
	if not bool(res["matched"]):
		return {"cast": false, "spell": EBTypes.SpellId.NONE, "score": res["score"]}
	return cast_spell(int(res["spell"]))

## Before resistance, elemental advantage or any subsequent damage ticks.
## The stat screen previews the same level-one hit the engine will resolve.
static func spell_scale(magic: int, rank: int) -> float:
	return pow(1.85, rank - 1) * (1.0 + maxi(0, magic - 10) * 0.01)

static func spell_power(magic: int, rank := 1) -> float:
	return magic * 10.0 * spell_scale(magic, rank)

func cast_spell(spell_id: int) -> Dictionary:
	if magic_charge < 100.0 or not _can_act():
		return {"cast": false, "spell": EBTypes.SpellId.NONE}
	var spell_level: int = 0
	for sp in player_spells:
		if int(sp["id"]) == spell_id:
			spell_level = maxi(spell_level, int(sp["level"]))
	if spell_level <= 0:
		return {"cast": false, "spell": EBTypes.SpellId.NONE}

	_skip_arrival()
	_cast_left = CAST_SPAN if magic_drawing else 0.0
	magic_drawing = false
	magic_charge = 0.0
	_cancel_dodge()
	is_blocking = false
	_clear_stab()
	stats["spells_cast"] += 1

	# Even a defensive spell interrupts the current attack.
	if phase == EBTypes.CombatPhase.ENEMY_WINDUP or (phase == EBTypes.CombatPhase.ENEMY_ACTIVE and not move_resolved):
		move_resolved = true
		phase = EBTypes.CombatPhase.NEUTRAL
		phase_timer = 0.75

	if spell_id == EBTypes.SpellId.HEAL:
		var heal_amt := roundi((260.0 + player_magic_stat * 18.0) * spell_scale(player_magic_stat, spell_level))
		heal_amt = mini(player_max_hp - player_hp, heal_amt)
		player_hp += heal_amt
		_emit("spell_cast", {"spell": spell_id, "level": spell_level, "healed": heal_amt})
		return {"cast": true, "spell": spell_id, "healed": heal_amt}

	if spell_id == EBTypes.SpellId.SHIELD:
		var restore: int = int(round((6.0 + float(player_magic_stat) * 0.5) * float(spell_level)))
		restore = mini(player_shield_max - player_shield_hp, restore)
		player_shield_hp += restore
		_emit("spell_cast", {"spell": spell_id, "level": spell_level, "shield_restored": restore})
		return {"cast": true, "spell": spell_id, "shield_restored": restore}

	# Offensive elemental spells
	var el: int = EBTypes.spell_to_element(spell_id)
	var resists: Array = enemy.get("resistances", [])
	var resisted: bool = EBTypes.element_is_resisted(el, resists)
	var raw_power := spell_power(player_magic_stat, spell_level)
	if EBTypes.element_strong_against(el, int(enemy.get("element", EBTypes.Element.NONE))):
		raw_power *= Elements.ADVANTAGE

	var dmg: int = maxi(1, player_magic_stat) if resisted else int(round(raw_power))
	dmg = _damage_enemy(dmg, el, "spell")

	var result := {"spell": spell_id, "level": spell_level, "damage": dmg, "resisted": resisted}
	if spell_id == EBTypes.SpellId.DARK:
		# The last blow can heal, but neither overkill nor resisted chip damage can.
		var healed := 0 if resisted else mini(player_max_hp - player_hp, roundi(dmg * DARK_DRAIN_RATIO))
		player_hp += healed
		result.healed = healed
	elif not resisted and enemy_hp > 0:
		_apply_spell_status(el, raw_power)
	_emit("spell_cast", result)
	return result.merged({"cast": true})

## Secondary spell effects are not weapon enchantments.
func _apply_spell_status(el: int, power: float) -> void:
	if EBTypes.element_is_sustained(el):
		_schedule_dot(active_dots, el, maxi(1, roundi(power * 0.5 / DOT_TOTAL_TICKS)) * DOT_TOTAL_TICKS)
	match el:
		EBTypes.Element.FIRE:
			var burn := maxi(1, roundi(power * BURN_TICK_RATIO))
			_schedule_dot(active_dots, el, burn * BURN_TICKS, BURN_TICKS, BURN_INTERVAL)
		EBTypes.Element.ICE:
			_pending_chill = CHILL_MOVES
		EBTypes.Element.SHOCK:
			# A threshold crossed by the hit owns the cinematic. A longer
			# existing break keeps its combo and time instead of being replaced.
			if phase == EBTypes.CombatPhase.BREAK_WINDOW:
				phase_timer = maxf(phase_timer, BREAK_DURATIONS[EBTypes.BreakKind.SHOCK])
			elif phase in [EBTypes.CombatPhase.NEUTRAL, EBTypes.CombatPhase.ENEMY_RECOVERY]:
				_enter_break(EBTypes.BreakKind.SHOCK)

## The king offers the watch at two thirds. Accepting is a story
## branch; only breaking the crown grants a victory receipt.
func choose_god_king_offer(join_him: bool) -> void:
	if phase != EBTypes.CombatPhase.GOD_KING_CHOICE:
		return
	god_king_choice_done = true
	if join_him:
		stats["joined_god_king"] = true
		_finish_battle(EBTypes.CombatPhase.VICTORY)
		_emit("god_king_joined", {})
	else:
		phase = EBTypes.CombatPhase.PHASE_TRANSITION
		phase_timer = 0.75
		active_cutscene_style = "rally"
		_emit("god_king_refused", {})

func dodging_current_move() -> bool:
	var safe: int = int(current_move.get("dodge_safe", EBTypes.DodgeSide.EITHER))
	return dodge_side != EBTypes.DodgeSide.NONE and current_move.get("dodgeable", true) \
		and (safe == EBTypes.DodgeSide.EITHER or safe == dodge_side)

func _resolve_enemy_impact() -> void:
	move_resolved = true
	consecutive_parries = 0
	var kind: int = int(current_move.get("kind", EBTypes.AttackKind.SLASH))

	# 1) Dodge check
	if dodging_current_move():
		stats["dodges"] += 1
		consecutive_blocks = 0
		consecutive_dodges += 1
		_gain_rage(8.0)
		_emit("dodge_success", {"side": dodge_side, "consecutive": consecutive_dodges,
			"kind": kind, "dir": current_move.dir})
		return

	# 2) Shield Block check
	consecutive_dodges = 0
	if is_blocking and player_shield_hp > 0:
		if bool(current_move.get("blockable", true)):
			var shield_cost: int = maxi(1, int(ceil(float(enemy.get("level", 1)) / maxf(10.0, float(player_shield_stat) * 1.2))))
			player_shield_hp = maxi(0, player_shield_hp - shield_cost)
			stats["blocks"] += 1
			consecutive_blocks += 1
			_gain_rage(6.0)
			if player_shield_hp == 0:
				is_blocking = false
				stats["shield_broken"] = true
				_emit("shield_broken", {"dir": current_move.dir})
			else:
				_emit("block_success", {"shield_hp": player_shield_hp, "consecutive": consecutive_blocks,
					"dir": current_move.dir, "element": current_move.element})

			_receive_strike(true)
			return
		else:
			# Unblockable bash/kick cracks shield and deals full blow!
			player_shield_hp = maxi(0, player_shield_hp - 3)
			if player_shield_hp == 0:
				is_blocking = false
				stats["shield_broken"] = true
			_emit("shield_pierced", {"kind": kind, "shield_hp": player_shield_hp})

	# 3) Direct hit: shield investment still reduces damage.
	_chain_defended = false
	consecutive_blocks = 0
	_receive_strike(false)

func _receive_strike(guarded: bool, clash_lost := false) -> void:
	var hit := Elements.incoming(enemy, current_move, player_shield_stat, player_resistances, guarded, clash_lost)
	var el: int = hit.element
	var physical := mini(player_hp, hit.physical)
	var extra := mini(player_hp - physical, hit.instant)
	if el != EBTypes.Element.NONE:
		stats.elemental_blocked += hit.prevented
		if hit.sustained > 0 and physical < player_hp:
			_schedule_dot(incoming_dots, el, hit.sustained)
			if guarded:
				# Same one counter-charge as an immediate shield leak. A
				# direct blow already earns this on its physical component.
				_gain_rage(12.0)
		# The physical portion cannot heal an attacker with a drain weapon.
		var drained := mini(enemy_max_hp - enemy_hp, extra) if el == EBTypes.Element.DRAIN else 0
		enemy_hp += drained
		stats.enemy_stolen += drained
		if drained > 0:
			_emit("enemy_drained", {"amount": drained})
		_emit("enemy_element", {"element": el, "blocked": hit.blocked, "resisted": hit.resisted,
			"zone": EBTypes.HitZone.TORSO if clash_lost else Motion.attack_zone(current_move),
			"kind": current_move.get("kind", EBTypes.AttackKind.SLASH), "dir": current_move.get("dir", EBTypes.Dir8.DOWN),
			"prevented": hit.prevented, "physical": physical, "instant": extra, "sustained": hit.sustained,
			"healed": drained})
	var reason := "elemental_bleed" if guarded else ("clash_lost" if clash_lost else "direct_hit")
	_apply_damage_to_player(physical + extra, el, reason, physical)

func _apply_damage_to_player(dmg: int, el: int, reason: String, physical := 0) -> void:
	if dmg <= 0 or _clock_stopped():
		return
	# Lingering damage isn't another impact. It can't repeatedly stagger,
	# charge a super or prevent drawing a heal for the entire duration.
	if magic_drawing and reason != "dot":
		magic_drawing = false
		_emit("magic_draw_interrupted", {})

	dmg = mini(dmg, player_hp)
	if el == EBTypes.Element.NONE:
		physical = dmg
	player_hp -= dmg
	stats["damage_taken"] += dmg
	stats.elemental_taken += dmg - physical
	if reason != "dot":
		_gain_rage(12.0)

	_emit("player_damaged", {"damage": dmg, "element": el, "reason": reason, "hp": player_hp,
		"zone": Motion.attack_zone(current_move) if reason == "direct_hit" else EBTypes.HitZone.TORSO,
		"kind": current_move.get("kind", EBTypes.AttackKind.SLASH),
		"physical": physical, "element_damage": dmg - physical, "dir": current_move.get("dir", EBTypes.Dir8.DOWN)})
	if player_hp <= 0:
		_finish_battle(EBTypes.CombatPhase.DEFEAT)
		_emit("battle_defeat", {"enemy_id": enemy.get("id", "")})

func _apply_player_strike(quality: int, mult: float, combo_kind: int, label: String, source := "slash",
		dir := EBTypes.Dir8.DOWN, weak_point := 0, zone := EBTypes.HitZone.TORSO) -> int:
	var physical := mini(enemy_hp, maxi(1, roundi(player_attack * mult)))
	var power := player_element_power if quality == EBTypes.HitQuality.FULL else 0
	var hit := Elements.weapon(player_element, power, enemy, mult)
	var extra := mini(enemy_hp - physical, hit.instant)
	var healed := 0
	if hit.element == EBTypes.Element.DRAIN and not hit.resisted:
		healed = mini(player_max_hp - player_hp, extra)
		player_hp += healed
		stats.life_stolen += healed
	if hit.sustained > 0 and physical < enemy_hp:
		_schedule_dot(active_dots, hit.element, hit.sustained)

	_gain_rage(8.0 if quality == EBTypes.HitQuality.FULL else 3.0)
	var combined := _damage_enemy(physical + extra, hit.element, source, true, physical)
	_emit("player_strike", {
		"source": source,
		"dir": dir,
		"zone": zone,
		"weak_point": weak_point,
		"quality": quality,
		"damage": combined,
		"element": hit.element, "strong": hit.strong, "resisted": hit.resisted,
		"physical": physical, "instant": extra, "sustained": hit.sustained, "healed": healed,
		"combo": combo_kind,
		"label": label,
		"enemy_hp": enemy_hp,
	})
	return combined

## Carry exactly the unpaid integer amount. In particular a resisted
## three-point poison must not become ten points through minimum ticks.
static func _schedule_dot(effects: Array[Dictionary], el: int, amount: int,
		ticks := DOT_TOTAL_TICKS, interval := DOT_INTERVAL) -> void:
	for d in effects:
		if d.element == el:
			d.remaining += amount
			d.ticks_left = mini(ticks, d.remaining)
			# Don't postpone the next tick forever during fast counters.
			return
	effects.append({"element": el, "remaining": amount, "ticks_left": mini(ticks, amount),
		"interval": interval, "timer": interval})

func _step_dots(effects: Array[Dictionary], dt: float, on_player: bool) -> bool:
	var ticked := false
	for i in range(effects.size() - 1, -1, -1):
		var d := effects[i]
		d.timer -= dt
		if d.timer > TIME_EPS:
			continue
		d.timer += d.interval
		var amount := roundi(float(d.remaining) / d.ticks_left)
		d.remaining -= amount
		d.ticks_left -= 1
		ticked = true
		if on_player:
			_apply_damage_to_player(amount, d.element, "dot")
		else:
			_damage_enemy(amount, d.element, "dot", false)
		if _clock_stopped():
			return true # Lethal damage cleared both arrays.
		if d.ticks_left <= 0:
			effects.remove_at(i)
	return ticked

func _damage_enemy(dmg: int, el: int, source: String, check_stage: bool = true, physical := -1) -> int:
	if dmg <= 0 or _clock_stopped():
		return 0
	dmg = mini(enemy_hp, dmg)
	enemy_hp -= dmg
	stats["damage_dealt"] += dmg
	if physical < 0:
		physical = dmg if el == EBTypes.Element.NONE else 0
	stats.physical_dealt += physical
	stats.elemental_dealt += dmg - physical
	_emit("enemy_damaged", {"damage": dmg, "element": el, "source": source, "hp": enemy_hp})

	if enemy_hp <= 0:
		_finish_battle(EBTypes.CombatPhase.VICTORY)
		_emit("battle_victory", {
			"enemy_id": enemy.get("id", ""),
			"source": source,
			"rewards": compute_battle_rewards(),
		})
	elif check_stage:
		_check_enemy_stage()
	return dmg

func _check_enemy_stage() -> void:
	if not stage2_triggered and enemy_hp * 3 <= enemy_max_hp * 2:
		enemy_stage = 2
		stage2_triggered = true
	elif not stage3_triggered and enemy_hp * 3 <= enemy_max_hp:
		enemy_stage = 3
		stage3_triggered = true
	else:
		return

	_clear_actions()
	move_resolved = true
	var arch: int = int(enemy.get("archetype", EBTypes.EnemyArchetype.SWORD_SHIELD))
	phase = EBTypes.CombatPhase.PHASE_TRANSITION
	if bool(enemy.get("has_three_phases", false)):
		if enemy_stage == 2:
			phase = EBTypes.CombatPhase.GOD_KING_CHOICE
			phase_timer = 0.0
			_emit("god_king_offer", {})
			return
		god_king_arena_shifted = true
		active_cutscene_style = "god_king_arena"
		phase_timer = 1.65
		_emit("god_king_arena_shift", {})
	else:
		active_cutscene_style = EBEnemyCatalog.Motion.interlude(arch, enemy_stage)
		phase_timer = float(enemy.get("regroup_time", 1.45)) + (0.15 if enemy_stage == 3 else 0.0)
	_emit("mid_battle_cutscene", {"stage": enemy_stage, "style": active_cutscene_style, "archetype": arch, "duration": phase_timer})

## Raw encounter rewards. Progression applies bonuses and mastery caps.
func compute_battle_rewards() -> Dictionary:
	var base_xp: int = int(enemy.get("xp_reward", 200))
	var base_gold: int = int(enemy.get("gold_reward", 150))

	var shield_ratio: float = float(player_shield_hp) / float(maxi(1, player_shield_max))
	var shield_bonus: int = int(round(float(base_xp) * 0.12 * shield_ratio))
	var speed_bonus: int = int(round(float(base_xp) * (0.18 if battle_time <= 45.0 + TIME_EPS else (0.10 if battle_time <= 75.0 + TIME_EPS else 0.03))))
	var magic_bonus: int = int(round(float(base_xp) * 0.08)) if int(stats["spells_cast"]) > 0 else 0
	var combo_bonus: int = int(round(float(base_xp) * minf(0.25, float(int(stats["combos"]) + int(stats["supers_used"])) * 0.06)))

	return {
		"base_xp": base_xp,
		"shield_bonus_xp": shield_bonus,
		"speed_bonus_xp": speed_bonus,
		"magic_bonus_xp": magic_bonus,
		"combo_bonus_xp": combo_bonus,
		"bonus_xp_total": shield_bonus + speed_bonus + magic_bonus + combo_bonus,
		"base_gold": base_gold,
		"no_damage": int(stats["damage_taken"]) == 0,
		"kill_time": battle_time,
		"drop_item": String(enemy.get("drop_item", "")),
	}
