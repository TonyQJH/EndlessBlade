class_name EBRuneRecognizer
extends RefCounted

## Orientation-preserving $1 Unistroke Recognizer for the eight spell guides:
##   Fire:   O  (circle)
##   Ice:    ┐  (horizontal right, then vertical down)
##   Shock:  ⚡  (lightning bolt: down-left, right, down-left)
##   Poison: X_ (hourglass / X connected across bottom)
##   Heal:   U  (down, right, up)
##   Shield: ∩  (up, right, down — inverted U)
##   Light:  A  (up-right peak, down-right, left crossbar)
##   Dark:   V  (down-right, up-right)
##
## Uses bounded ±18 deg angular search instead of full 360 deg rotation so U (Heal)
## never collides with ∩ (Shield) and V (Dark) never collides with A (Light).

const NUM_POINTS: int = 64
const SQUARE_SIZE: float = 250.0
const HALF_DIAG: float = 0.5 * sqrt(SQUARE_SIZE * SQUARE_SIZE * 2.0)
const ANGLE_RANGE_RAD: float = deg_to_rad(18.0)
const ANGLE_PRECISION_RAD: float = deg_to_rad(2.0)
const PHI: float = 0.6180339887498949
const MIN_ACCEPT_SCORE: float = 0.62

var _templates: Array[Dictionary] = []

func _init() -> void:
	_build_templates()

func _build_templates() -> void:
	_templates.clear()

	# 1. FIRE: O (both directions; the starting point is aligned at recognition)
	var circle_cw: PackedVector2Array = PackedVector2Array()
	var circle_ccw: PackedVector2Array = PackedVector2Array()
	for i in range(33):
		var t: float = float(i) / 32.0 * TAU
		circle_cw.append(Vector2(sin(t), -cos(t)))
		circle_ccw.append(Vector2(-sin(t), -cos(t)))
	_add_template(EBTypes.SpellId.FIRE, circle_cw)
	_add_template(EBTypes.SpellId.FIRE, circle_ccw)

	# 2. ICE: ┐ (right then down, plus reversed)
	_add_template_bidirectional(EBTypes.SpellId.ICE, PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.3),
	]))
	# Also accept slightly slanted top/stem
	_add_template_bidirectional(EBTypes.SpellId.ICE, PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(1.0, 0.05), Vector2(0.85, 1.3),
	]))

	# 3. SHOCK: ⚡ (down-left, right, down-left)
	_add_template_bidirectional(EBTypes.SpellId.SHOCK, PackedVector2Array([
		Vector2(0.75, 0.0), Vector2(0.15, 0.55), Vector2(0.85, 0.55), Vector2(0.2, 1.25),
	]))
	_add_template_bidirectional(EBTypes.SpellId.SHOCK, PackedVector2Array([
		Vector2(0.65, 0.0), Vector2(0.1, 0.5), Vector2(0.9, 0.45), Vector2(0.25, 1.2),
	]))

	# 4. POISON: X connected at bottom (top-left -> bottom-right -> bottom-left -> top-right)
	_add_template_bidirectional(EBTypes.SpellId.POISON, PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), Vector2(1.0, 0.0),
	]))
	_add_template_bidirectional(EBTypes.SpellId.POISON, PackedVector2Array([
		Vector2(1.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(0.0, 0.0),
	]))

	# 5. HEAL: U (down, bottom curve/flat, up)
	_add_template_bidirectional(EBTypes.SpellId.HEAL, PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(0.0, 0.85), Vector2(0.25, 1.0),
		Vector2(0.75, 1.0), Vector2(1.0, 0.85), Vector2(1.0, 0.0),
	]))
	_add_template_bidirectional(EBTypes.SpellId.HEAL, PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0),
	]))

	# 6. SHIELD: ∩ (inverted U: up, top curve/flat, down)
	_add_template_bidirectional(EBTypes.SpellId.SHIELD, PackedVector2Array([
		Vector2(0.0, 1.0), Vector2(0.0, 0.15), Vector2(0.25, 0.0),
		Vector2(0.75, 0.0), Vector2(1.0, 0.15), Vector2(1.0, 1.0),
	]))
	_add_template_bidirectional(EBTypes.SpellId.SHIELD, PackedVector2Array([
		Vector2(0.0, 1.0), Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0),
	]))

	# 7. LIGHT: A (bottom-left -> top peak -> bottom-right -> inward crossbar)
	_add_template_bidirectional(EBTypes.SpellId.LIGHT, PackedVector2Array([
		Vector2(0.0, 1.0), Vector2(0.5, 0.0), Vector2(1.0, 1.0), Vector2(0.2, 0.65), Vector2(0.85, 0.65),
	]))
	_add_template_bidirectional(EBTypes.SpellId.LIGHT, PackedVector2Array([
		Vector2(0.0, 1.0), Vector2(0.5, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 0.65),
	]))

	# 8. DARK: V (top-left -> bottom vertex -> top-right)
	_add_template_bidirectional(EBTypes.SpellId.DARK, PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(0.5, 1.0), Vector2(1.0, 0.0),
	]))

func _add_template(spell_id: int, pts: PackedVector2Array) -> void:
	_templates.append({
		"spell": spell_id,
		"points": _normalize(pts),
	})

func _add_template_bidirectional(spell_id: int, pts: PackedVector2Array) -> void:
	_add_template(spell_id, pts)
	var rev: PackedVector2Array = PackedVector2Array()
	for i in range(pts.size() - 1, -1, -1):
		rev.append(pts[i])
	_add_template(spell_id, rev)

## Draw an accepted stroke instead of approximating it with a font glyph.
func guide_stroke(spell_id: int) -> PackedVector2Array:
	for template in _templates:
		if template.spell == spell_id:
			return template.points.duplicate()
	return PackedVector2Array()

## Recognize a hand-drawn stroke. If allowed_spells is non-empty, only match
## spells unlocked by the player's currently equipped ring.
func recognize(raw_points: PackedVector2Array, allowed_spells: Array[int] = []) -> Dictionary:
	var length := _path_length(raw_points)
	# Every rune turns a corner or curves. A nearly straight slash is neither.
	if raw_points.size() < 4 or not is_finite(length) or length < 36.0 or raw_points[0].distance_to(raw_points[-1]) >= length * 0.95:
		return {"matched": false, "spell": EBTypes.SpellId.NONE, "score": 0.0}

	var candidate: PackedVector2Array = _normalize(raw_points)
	# Only a circle has no preferred starting angle. Keep all open glyphs upright.
	var circle := _rotate_by(candidate, -PI * 0.5 - candidate[0].angle())
	var best_dist: float = INF
	var best_spell: int = EBTypes.SpellId.NONE

	# Identify the stroke before checking equipment. Otherwise a clear but
	# unequipped rune can spend the charge on its nearest available neighbour.
	for tpl in _templates:
		var spell: int = tpl["spell"]
		var d: float = _distance_at_best_angle(circle if spell == EBTypes.SpellId.FIRE else candidate, tpl["points"])
		if d < best_dist:
			best_dist = d
			best_spell = spell

	if best_spell == EBTypes.SpellId.NONE or (not allowed_spells.is_empty() and not allowed_spells.has(best_spell)):
		return {"matched": false, "spell": EBTypes.SpellId.NONE, "score": 0.0}

	var score: float = clampf(1.0 - best_dist / HALF_DIAG, 0.0, 1.0)
	var threshold: float = MIN_ACCEPT_SCORE if allowed_spells.is_empty() else (MIN_ACCEPT_SCORE - 0.06)
	return {
		"matched": score >= threshold,
		"spell": best_spell if score >= threshold else EBTypes.SpellId.NONE,
		"score": score,
	}

static func _normalize(pts: PackedVector2Array) -> PackedVector2Array:
	var resampled: PackedVector2Array = _resample(pts, NUM_POINTS)
	var scaled: PackedVector2Array = _scale_uniform_to_square(resampled, SQUARE_SIZE)
	return _translate_to_origin(scaled)

static func _path_length(pts: PackedVector2Array) -> float:
	var total: float = 0.0
	for i in range(1, pts.size()):
		total += pts[i - 1].distance_to(pts[i])
	return total

static func _resample(raw: PackedVector2Array, n: int) -> PackedVector2Array:
	var pts: PackedVector2Array = raw.duplicate()
	var interval: float = _path_length(pts) / float(n - 1)
	if interval <= 0.0001:
		var flat: PackedVector2Array = PackedVector2Array()
		for _i in range(n):
			flat.append(pts[0])
		return flat

	var d_acc: float = 0.0
	var out: PackedVector2Array = PackedVector2Array([pts[0]])
	var i: int = 1
	while i < pts.size() and out.size() < n:
		var seg: float = pts[i - 1].distance_to(pts[i])
		if d_acc + seg >= interval:
			var t: float = (interval - d_acc) / maxf(seg, 0.00001)
			var q: Vector2 = pts[i - 1].lerp(pts[i], t)
			out.append(q)
			pts.insert(i, q)
			d_acc = 0.0
		else:
			d_acc += seg
		i += 1
	while out.size() < n:
		out.append(pts[pts.size() - 1])
	return out

## Preserve aspect ratio (uniform scale) so thin vertical/horizontal shapes keep identity.
static func _scale_uniform_to_square(pts: PackedVector2Array, size: float) -> PackedVector2Array:
	var min_x: float = INF
	var max_x: float = -INF
	var min_y: float = INF
	var max_y: float = -INF
	for p in pts:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	var span: float = maxf(maxf(max_x - min_x, max_y - min_y), 0.0001)
	var scale: float = size / span
	var out: PackedVector2Array = PackedVector2Array()
	for p in pts:
		out.append(Vector2((p.x - min_x) * scale, (p.y - min_y) * scale))
	return out

static func _translate_to_origin(pts: PackedVector2Array) -> PackedVector2Array:
	var c: Vector2 = Vector2.ZERO
	for p in pts:
		c += p
	c /= float(pts.size())
	var out: PackedVector2Array = PackedVector2Array()
	for p in pts:
		out.append(p - c)
	return out

static func _rotate_by(pts: PackedVector2Array, rad: float) -> PackedVector2Array:
	var cos_a: float = cos(rad)
	var sin_a: float = sin(rad)
	var out: PackedVector2Array = PackedVector2Array()
	for p in pts:
		out.append(Vector2(p.x * cos_a - p.y * sin_a, p.x * sin_a + p.y * cos_a))
	return out

static func _path_distance(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var d: float = 0.0
	var count: int = mini(a.size(), b.size())
	for i in range(count):
		d += a[i].distance_to(b[i])
	return d / float(maxi(count, 1))

static func _distance_at_best_angle(pts: PackedVector2Array, tpl: PackedVector2Array) -> float:
	var a: float = -ANGLE_RANGE_RAD
	var b: float = ANGLE_RANGE_RAD
	var x1: float = PHI * a + (1.0 - PHI) * b
	var f1: float = _path_distance(_rotate_by(pts, x1), tpl)
	var x2: float = (1.0 - PHI) * a + PHI * b
	var f2: float = _path_distance(_rotate_by(pts, x2), tpl)
	while absf(b - a) > ANGLE_PRECISION_RAD:
		if f1 < f2:
			b = x2
			x2 = x1
			f2 = f1
			x1 = PHI * a + (1.0 - PHI) * b
			f1 = _path_distance(_rotate_by(pts, x1), tpl)
		else:
			a = x1
			x1 = x2
			f1 = f2
			x2 = (1.0 - PHI) * a + PHI * b
			f2 = _path_distance(_rotate_by(pts, x2), tpl)
	return minf(f1, f2)
