extends RefCounted

## One read of the lethal action, shared by the two bodies and the camera.
## This is a presentation clock. It never submits a second attack or rolls
## a reward. Screen +Y points down; convert at each actor's local frame.
enum Style { SWEEP, HEAVE, RISE, DROP, THRUST, CAST, FADE }
const SETTLE := 0.20
const Role := preload("res://src/combat/duel_performance.gd")

var style := Style.FADE
var opponent: Role
var victim: EBSkinnedRig
var axis := Vector2.ZERO
var load: float
var mass: float
var force: float
var lead: float
var duration: float
var retreat := 0.0

func _init(source: String, stroke: Vector2, weapon: float, combo: int, weight: float, contact: float,
		role: Role = null) -> void:
	opponent = role
	load = weapon
	mass = weight
	lead = contact
	duration = contact + role.closing + SETTLE if role else 1.55 + 0.52 * mass
	force = 0.0
	match source:
		"slash":
			axis = stroke.normalized()
			force = minf(1.0, 0.70 + 0.21 * load + 0.10 * combo)
			if absf(axis.y) > 0.54:
				style = Style.DROP if axis.y > 0 else Style.RISE
			else:
				style = Style.HEAVE if load >= 0.60 else Style.SWEEP
		"stab":
			style = Style.THRUST
			axis = Vector2.UP
			force = 0.84
		"spell":
			style = Style.CAST
			force = 0.48
	# A status pulse has no striking hand. Don't inherit the last swipe.

func phase(elapsed: float) -> float:
	return clampf((elapsed - lead) / maxf(0.05, duration - lead - SETTLE), 0.0, 1.0)

func physical() -> bool:
	return style != Style.CAST and style != Style.FADE

func answer_time(t: float) -> float:
	return (t - opponent.answer_hit) * opponent.closing

func lock_weight(t: float) -> float:
	var dt := answer_time(t)
	return smoothstep(-0.26, -0.095, dt) * (1.0 - smoothstep(0.055, 0.23, dt))

func answer_zone() -> int:
	match opponent.reply:
		Role.Reply.LOW: return EBTypes.HitZone.LEFT_LEG
		Role.Reply.HOOK: return EBTypes.HitZone.RIGHT_ARM
		Role.Reply.SIDE, Role.Reply.REVERSE: return EBTypes.HitZone.RIBS
		Role.Reply.HIGH, Role.Reply.PLUNGE: return EBTypes.HitZone.LEFT_ARM
	return EBTypes.HitZone.TORSO

func target() -> Vector3:
	if not opponent or not physical() or not is_instance_valid(victim):
		return Vector3.INF
	if opponent.reply == Role.Reply.BIND:
		return victim.clash_contact()
	return victim.hit_joint(answer_zone())

func fall(t: float) -> float:
	var start := opponent.fall_start() if opponent else 0.23 + 0.15 * mass
	match style:
		Style.HEAVE, Style.RISE: start -= 0.017
		Style.DROP, Style.FADE: start += 0.019
	if opponent:
		start = maxf(start, opponent.answer_hit + 0.036)
	# Once the last support gives way gravity, not the length of the
	# cinematic, determines how fast the chest reaches the stone.
	return pow(smoothstep(start, floor_beat() + 0.008, t), 1.32)

func floor_beat() -> float:
	return opponent.floor_beat() if opponent else 0.85
