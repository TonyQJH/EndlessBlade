class_name EBGestureDetector
extends RefCounted

## Eight-direction swipe classification, axis-based parry and combo tracking.

const DEFAULT_MIN_SWIPE_PX: float = 48.0
const PARRY_ANGLE_TOLERANCE_DEG: float = 35.0

static func classify_swipe(start_pos: Vector2, end_pos: Vector2, min_len: float = DEFAULT_MIN_SWIPE_PX) -> Dictionary:
	var delta: Vector2 = end_pos - start_pos
	var length: float = delta.length()
	# Vector2 is single precision: diagonal swipes can round just below the limit.
	if not is_finite(length) or length <= 0.0 or (length < min_len and not is_equal_approx(length, min_len)):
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
## within ±tolerance_deg succeeds.
static func is_parry_aligned(swipe_angle: float, attack_angle: float, tolerance_deg: float = PARRY_ANGLE_TOLERANCE_DEG) -> bool:
	if not is_finite(swipe_angle) or not is_finite(attack_angle):
		return false
	var diff: float = absf(wrapf(swipe_angle - attack_angle, -PI, PI))
	var axial_diff: float = minf(diff, absf(PI - diff))
	var limit := deg_to_rad(tolerance_deg)
	return axial_diff <= limit or is_equal_approx(axial_diff, limit)

## Stateful combo chain detector for a single break window.
## Works starting from ANY direction (left, right, up, down, diagonals).
class ComboTracker:
	extends RefCounted

	var history: Array[int] = []
	# The final direction must be readable too. This snapshot is for the HUD
	# only; the recognizer starts the next chain with an empty history.
	var completed: Array[int] = []

	func reset() -> void:
		history.clear()
		completed.clear()

	func _finish(length: int, kind: int, multiplier: float, label: String) -> Dictionary:
		completed = history.slice(-length)
		history.clear()
		return {"combo": kind, "multiplier": multiplier, "label": label}

	## Push a valid Dir8 slash during a Break window.
	## Returns {combo: EBTypes.ComboKind, multiplier: float, label: String}.
	func push_slash(dir: int) -> Dictionary:
		if dir < EBTypes.Dir8.RIGHT or dir > EBTypes.Dir8.UP_RIGHT:
			return {"combo": EBTypes.ComboKind.NONE, "multiplier": 1.0, "label": ""}
		completed.clear()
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
				return _finish(5, EBTypes.ComboKind.ULTRA, 3.0, "五连击")

		# Check Mega Hit (4-hit): [A, A, -A, -A] -> 250%
		if n >= 4:
			var a4: int = history[n - 4]
			var b4: int = history[n - 3]
			var c4: int = history[n - 2]
			var d4: int = history[n - 1]
			if a4 == b4 and EBTypes.is_opposite(a4, c4) and c4 == d4:
				return _finish(4, EBTypes.ComboKind.MEGA, 2.5, "四连击")

		# Check Huge Hit (3-hit): [A, -A, A] -> 200%
		# Note: we do NOT clear history immediately if user might be starting an Ultra Hit?
		# Wait: Ultra Hit is [A, -A, B_orth, -B_orth, X] — its 3rd swipe is ORTHOGONAL, NOT A!
		# So [A, -A, A] can NEVER be a prefix of Ultra Hit or Mega Hit! Safe to trigger & clear!
		if n >= 3:
			var a3: int = history[n - 3]
			var b3: int = history[n - 2]
			var c3: int = history[n - 1]
			if EBTypes.is_opposite(a3, b3) and c3 == a3:
				return _finish(3, EBTypes.ComboKind.HUGE, 2.0, "三连击")

		return {"combo": EBTypes.ComboKind.NONE, "multiplier": 1.0, "label": ""}
