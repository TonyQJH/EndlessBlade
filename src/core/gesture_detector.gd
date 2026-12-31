class_name EBGestureDetector
extends RefCounted

## 8-direction swipe recognizer, coaxial bidirectional parry check (±35 deg),
## and generalized Infinity Blade I Huge (200%) / Mega (250%) / Ultra (300%) combo tracker.

const DEFAULT_MIN_SWIPE_PX: float = 48.0
const PARRY_ANGLE_TOLERANCE_DEG: float = 35.0

static func classify_swipe(start_pos: Vector2, end_pos: Vector2, min_len: float = DEFAULT_MIN_SWIPE_PX) -> Dictionary:
	var delta: Vector2 = end_pos - start_pos
	var length: float = delta.length()
	if length < min_len:
		return {
			"valid": false,
			"dir": EBTypes.Dir8.NONE,
			"angle": 0.0,
			"length": length,
		}
	var angle: float = delta.angle()
	return {
		"valid": true,
		"dir": EBTypes.angle_to_dir8(angle),
		"angle": angle,
		"length": length,
	}

## Coaxial bidirectional parry matching: swiping along OR against the blade axis
## within ±tolerance_deg succeeds (authentic IB1 feel).
static func is_parry_aligned(swipe_angle: float, attack_angle: float, tolerance_deg: float = PARRY_ANGLE_TOLERANCE_DEG) -> bool:
	var diff: float = absf(wrapf(swipe_angle - attack_angle, -PI, PI))
	var axial_diff: float = minf(diff, absf(PI - diff))
	return axial_diff <= deg_to_rad(tolerance_deg)

## Stateful combo chain detector for a single break window.
## Works starting from ANY direction (left, right, up, down, diagonals).
class ComboTracker:
	extends RefCounted

	var history: Array[int] = []

	func reset() -> void:
		history.clear()

	## Push a valid Dir8 slash during a Break window.
	## Returns {combo: EBTypes.ComboKind, multiplier: float, label: String}.
	func push_slash(dir: int) -> Dictionary:
		if dir == EBTypes.Dir8.NONE:
			return {"combo": EBTypes.ComboKind.NONE, "multiplier": 1.0, "label": ""}
		history.append(dir)
		if history.size() > 8:
			history.pop_front()

		var n: int = history.size()
		# Check Ultra Hit (5-hit): [A, -A, B_orth, -B_orth, any] -> 300%
		if n >= 5:
			var a: int = history[n - 5]
			var b: int = history[n - 4]
			var c: int = history[n - 3]
			var d: int = history[n - 2]
			if EBTypes.is_opposite(a, b) and EBTypes.is_orthogonal(a, c) and EBTypes.is_opposite(c, d):
				history.clear()
				return {"combo": EBTypes.ComboKind.ULTRA, "multiplier": 3.0, "label": "ULTRA HIT!"}

		# Check Mega Hit (4-hit): [A, A, -A, -A] -> 250%
		if n >= 4:
			var a4: int = history[n - 4]
			var b4: int = history[n - 3]
			var c4: int = history[n - 2]
			var d4: int = history[n - 1]
			if a4 == b4 and EBTypes.is_opposite(a4, c4) and c4 == d4:
				history.clear()
				return {"combo": EBTypes.ComboKind.MEGA, "multiplier": 2.5, "label": "MEGA HIT!"}

		# Check Huge Hit (3-hit): [A, -A, A] -> 200%
		# Note: we do NOT clear history immediately if user might be starting an Ultra Hit?
		# Wait: Ultra Hit is [A, -A, B_orth, -B_orth, X] — its 3rd swipe is ORTHOGONAL, NOT A!
		# So [A, -A, A] can NEVER be a prefix of Ultra Hit or Mega Hit! Safe to trigger & clear!
		if n >= 3:
			var a3: int = history[n - 3]
			var b3: int = history[n - 2]
			var c3: int = history[n - 1]
			if EBTypes.is_opposite(a3, b3) and c3 == a3:
				history.clear()
				return {"combo": EBTypes.ComboKind.HUGE, "multiplier": 2.0, "label": "HUGE HIT!"}

		return {"combo": EBTypes.ComboKind.NONE, "multiplier": 1.0, "label": ""}
