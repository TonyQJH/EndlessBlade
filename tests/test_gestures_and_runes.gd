class_name TestGesturesAndRunes
extends RefCounted

static func _test_edges(t: RefCounted) -> void:
	for dir in range(EBTypes.Dir8.RIGHT, EBTypes.Dir8.UP_RIGHT + 1):
		var angle := EBTypes.dir_to_angle(dir)
		var axis := Vector2.from_angle(angle)
		var swipe := EBGestureDetector.classify_swipe(Vector2.ZERO, axis * 48.0)
		t.expect(swipe.valid and swipe.dir == dir and not EBGestureDetector.classify_swipe(Vector2.ZERO, axis * 47.99).valid,
			"48px swipe threshold in direction %d" % dir)
		for sign_value in [-1.0, 1.0]:
			var edge := Vector2.from_angle(angle + PI + sign_value * deg_to_rad(35.0)).angle()
			var outside := Vector2.from_angle(angle + PI + sign_value * deg_to_rad(35.01)).angle()
			t.expect(EBGestureDetector.is_parry_aligned(edge, angle) and not EBGestureDetector.is_parry_aligned(outside, angle),
				"Opposite-axis parry includes the 35 degree edge, direction %d" % dir)
		var combo := EBGestureDetector.ComboTracker.new()
		var orth := EBTypes.angle_to_dir8(angle + PI / 2.0)
		for d in [dir, EBTypes.opposite_dir(dir), orth, EBTypes.opposite_dir(orth)]:
			combo.push_slash(d)
		t.expect(combo.push_slash(dir).combo == EBTypes.ComboKind.ULTRA and combo.history.is_empty(),
			"Rotated combo finishes and clears history, direction %d" % dir)

static func _test_rune_input(t: RefCounted, rec: EBRuneRecognizer) -> void:
	var ids: Array[int] = []
	for id in range(EBTypes.SpellId.FIRE, EBTypes.SpellId.DARK + 1):
		ids.append(id)
	for id in ids:
		var guide := rec.guide_stroke(id)
		var others := ids.duplicate()
		others.erase(id)
		t.expect(rec.recognize(guide, ids).spell == id and not rec.recognize(guide, others).matched,
			"Guide %d cannot spend charge on a different equipped spell" % id)
	for start in [0.0, PI / 2.0, PI, -PI / 2.0]:
		var loop := PackedVector2Array()
		for i in range(33):
			loop.append(Vector2(240, 250) + Vector2.from_angle(start - TAU * i / 32.0) * 95.0)
		t.expect(rec.recognize(loop, ids).spell == EBTypes.SpellId.FIRE, "Closed circle can start at angle %s" % start)
	for end in [Vector2(0, 200), Vector2(140, 140), Vector2(-140, 140), Vector2(200, 0)]:
		t.expect(not rec.recognize(_poly([Vector2.ZERO, end]), ids).matched, "Straight swipe is not a rune: %s" % end)

static func run(t: RefCounted) -> void:
	# 1. 8-direction swipe & tap rejection
	var tap: Dictionary = EBGestureDetector.classify_swipe(Vector2(100, 100), Vector2(112, 105))
	t.expect(not bool(tap["valid"]), "Short tap should not count as slash")

	var sw_r: Dictionary = EBGestureDetector.classify_swipe(Vector2(100, 100), Vector2(220, 105))
	t.expect(bool(sw_r["valid"]) and int(sw_r["dir"]) == EBTypes.Dir8.RIGHT, "Right swipe")
	var sw_l: Dictionary = EBGestureDetector.classify_swipe(Vector2(220, 100), Vector2(100, 100))
	t.expect(int(sw_l["dir"]) == EBTypes.Dir8.LEFT, "Left swipe")
	var sw_d: Dictionary = EBGestureDetector.classify_swipe(Vector2(100, 100), Vector2(100, 240))
	t.expect(int(sw_d["dir"]) == EBTypes.Dir8.DOWN, "Down swipe")
	var sw_u: Dictionary = EBGestureDetector.classify_swipe(Vector2(100, 240), Vector2(100, 100))
	t.expect(int(sw_u["dir"]) == EBTypes.Dir8.UP, "Up swipe")

	# 2. Coaxial bidirectional parry (±35 deg)
	t.expect(EBGestureDetector.is_parry_aligned(0.0, 0.0), "Exact same angle parries")
	t.expect(EBGestureDetector.is_parry_aligned(PI, 0.0), "Exact opposite coaxial angle parries")
	t.expect(EBGestureDetector.is_parry_aligned(deg_to_rad(30.0), 0.0), "+30 deg within tolerance")
	t.expect(EBGestureDetector.is_parry_aligned(deg_to_rad(150.0), 0.0), "150 deg coaxial within tolerance")
	t.expect(not EBGestureDetector.is_parry_aligned(deg_to_rad(55.0), 0.0), "55 deg outside tolerance")

	# 3. Generalized Huge (200%) / Mega (250%) / Ultra (300%) combos from multiple start directions
	var combo := EBGestureDetector.ComboTracker.new()
	combo.push_slash(EBTypes.Dir8.DOWN)
	combo.push_slash(EBTypes.Dir8.UP)
	var huge: Dictionary = combo.push_slash(EBTypes.Dir8.DOWN)
	t.expect(int(huge["combo"]) == EBTypes.ComboKind.HUGE and is_equal_approx(float(huge["multiplier"]), 2.0), "Down-Up-Down Huge Hit 200%")

	combo.reset()
	combo.push_slash(EBTypes.Dir8.LEFT)
	combo.push_slash(EBTypes.Dir8.LEFT)
	combo.push_slash(EBTypes.Dir8.RIGHT)
	var mega: Dictionary = combo.push_slash(EBTypes.Dir8.RIGHT)
	t.expect(int(mega["combo"]) == EBTypes.ComboKind.MEGA and is_equal_approx(float(mega["multiplier"]), 2.5), "L-L-R-R Mega Hit 250%")

	combo.reset()
	combo.push_slash(EBTypes.Dir8.UP)
	combo.push_slash(EBTypes.Dir8.DOWN)
	combo.push_slash(EBTypes.Dir8.LEFT)
	combo.push_slash(EBTypes.Dir8.RIGHT)
	var ultra: Dictionary = combo.push_slash(EBTypes.Dir8.LEFT)
	t.expect(int(ultra["combo"]) == EBTypes.ComboKind.ULTRA and is_equal_approx(float(ultra["multiplier"]), 3.0), "U-D-L-R-L Ultra Hit 300%")

	# 4. All 8 official IB1 magic rune symbols (with realistic human hand scaling & slight slant!)
	var rec := EBRuneRecognizer.new()

	var fire_pts := PackedVector2Array()
	for i in range(25):
		var a: float = float(i) / 24.0 * TAU
		fire_pts.append(Vector2(400.0 + sin(a) * 90.0, 300.0 - cos(a) * 95.0))
	var r_fire: Dictionary = rec.recognize(fire_pts)
	t.expect(bool(r_fire["matched"]) and int(r_fire["spell"]) == EBTypes.SpellId.FIRE, "Fire O rune")

	var ice_pts := _poly([Vector2(200, 180), Vector2(360, 185), Vector2(355, 390)])
	var r_ice: Dictionary = rec.recognize(ice_pts)
	t.expect(bool(r_ice["matched"]) and int(r_ice["spell"]) == EBTypes.SpellId.ICE, "Ice ┐ rune")

	var shock_pts := _poly([Vector2(360, 150), Vector2(240, 270), Vector2(370, 265), Vector2(250, 420)])
	var r_shock: Dictionary = rec.recognize(shock_pts)
	t.expect(bool(r_shock["matched"]) and int(r_shock["spell"]) == EBTypes.SpellId.SHOCK, "Shock ⚡ rune")

	var poison_pts := _poly([Vector2(220, 160), Vector2(380, 340), Vector2(220, 340), Vector2(380, 160)])
	var r_poison: Dictionary = rec.recognize(poison_pts)
	t.expect(bool(r_poison["matched"]) and int(r_poison["spell"]) == EBTypes.SpellId.POISON, "Poison X_ rune")

	var heal_pts := _poly([Vector2(220, 180), Vector2(225, 340), Vector2(300, 360), Vector2(375, 340), Vector2(380, 180)])
	var r_heal: Dictionary = rec.recognize(heal_pts)
	t.expect(bool(r_heal["matched"]) and int(r_heal["spell"]) == EBTypes.SpellId.HEAL, "Heal U rune (must not confuse with Shield)")

	var shield_pts := _poly([Vector2(220, 360), Vector2(225, 200), Vector2(300, 180), Vector2(375, 200), Vector2(380, 360)])
	var r_shield: Dictionary = rec.recognize(shield_pts)
	t.expect(bool(r_shield["matched"]) and int(r_shield["spell"]) == EBTypes.SpellId.SHIELD, "Shield ∩ rune (must not confuse with Heal)")

	var light_pts := _poly([Vector2(220, 360), Vector2(300, 160), Vector2(380, 360), Vector2(250, 290), Vector2(355, 290)])
	var r_light: Dictionary = rec.recognize(light_pts)
	t.expect(bool(r_light["matched"]) and int(r_light["spell"]) == EBTypes.SpellId.LIGHT, "Light A rune (must not confuse with Dark V)")

	var dark_pts := _poly([Vector2(220, 180), Vector2(300, 370), Vector2(385, 180)])
	var r_dark: Dictionary = rec.recognize(dark_pts)
	t.expect(bool(r_dark["matched"]) and int(r_dark["spell"]) == EBTypes.SpellId.DARK, "Dark V rune (must not confuse with Light A)")

	_test_edges(t)
	_test_rune_input(t, rec)
	print("PASS: TestGesturesAndRunes (8 directions, parry boundaries, combos and rune recognition)")

static func _poly(corners: Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(corners.size() - 1):
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[i + 1]
		for k in range(8):
			pts.append(a.lerp(b, float(k) / 8.0))
	pts.append(corners[corners.size() - 1])
	return pts
