extends RefCounted

## Guard targets in the fighter's own +Z frame. Each school returns to a
## different silhouette between cuts. The shared slash solver still owns
## the actual line of attack and the wrist at contact.
const Motion := preload("res://src/core/duel_motion.gd")
const Form := Motion.Form

var form: int
var sword_arm: Vector3
var sword_fore: Vector3
var guard_arm: Vector3
var guard_fore: Vector3
var edge: Vector3
var spine: Vector3
var hips: float
var turn: float
var lead: float

func _init(school: int) -> void:
	form = school
	match form:
		Form.HIGH:
			# Open the chest, elbow high, sword above the outside shoulder.
			sword_arm = Vector3(-0.91, 0.17, -0.23)
			sword_fore = Vector3(0.23, 0.95, 0.33)
			edge = Vector3(-0.71, 0.56, -0.34)
			guard_arm = Vector3(0.70, -0.75, 0.15)
			guard_fore = Vector3(0.04, -0.36, 0.84)
			spine = Vector3(-0.08, -0.24, 0.12)
			hips = -0.055
			turn = -0.25
			lead = 0.28
		Form.WALL:
			# Set the near foot behind the shield. Keep the point outside
			# the rim so the ensuing lift stays separate from a shield bash.
			sword_arm = Vector3(-0.80, -0.54, -0.33)
			sword_fore = Vector3(-0.12, 0.62, 0.77)
			edge = Vector3(-0.30, 0.94, 0.16)
			guard_arm = Vector3(0.08, -0.36, 0.94)
			guard_fore = Vector3(-0.36, 0.23, 0.94)
			spine = Vector3(0.28, -0.23, -0.06)
			hips = -0.16
			turn = -0.18
			lead = 0.50
		Form.FLICK:
			# A short cross-body draw: wrist leads, shield flares wide.
			sword_arm = Vector3(-0.05, -0.53, 0.89)
			sword_fore = Vector3(0.76, 0.26, 0.53)
			edge = Vector3(0.87, 0.12, 0.47)
			guard_arm = Vector3(0.79, -0.53, -0.60)
			guard_fore = Vector3(0.55, -0.47, 0.71)
			spine = Vector3(0.16, 0.53, 0.10)
			hips = -0.11
			turn = 0.23
			lead = -0.34
		Form.HOOK:
			# Sit over the rear leg with the blade just above the ground.
			sword_arm = Vector3(-0.70, -0.73, -0.26)
			sword_fore = Vector3(-0.51, -0.38, 0.76)
			edge = Vector3(-0.62, -0.30, 0.71)
			guard_arm = Vector3(0.75, -0.28, 0.67)
			guard_fore = Vector3(-0.27, 0.46, 0.86)
			spine = Vector3(0.48, -0.38, 0.27)
			hips = -0.32
			turn = -0.28
			lead = 0.54

func blend(pose: String, t: float, beat: int) -> float:
	match pose:
		"idle": return 0.78
		"ready": return 0.25 + 0.75 * smoothstep(0.05, 0.52, t)
		"windup":
			var hold := 0.39 if form == Form.WALL else (0.07 if form == Form.FLICK else 0.22)
			if beat != Motion.Beat.OPEN:
				hold *= 0.45
			return 1.0 - smoothstep(hold, hold + 0.36, t)
		"swing":
			# Only recover once the cutting edge has crossed the target.
			return 0.79 * smoothstep(0.61 if form == Form.FLICK else 0.69, 0.98, t)
	return 0.0
