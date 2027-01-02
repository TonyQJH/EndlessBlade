extends RefCounted

## Pure-visual architectural landmarks that transform the castle's walkable
## zones into a cohesive Gothic Dark Citadel: distant suspended throne spire,
## mountain crags, moonlit moat river & stone approach bridge, drawbridge &
## twin octagonal gatehouse towers, colonnade courtyard, 3-arch abyssal bridge,
## carved visual stairs, circular domed elevator atrium, backlit stained-glass
## cathedral throne room, and subterranean obelisk / rebirth lab vaults.
## Adds zero physics colliders so navigation, camera rays and probes stay exact.
const M := preload("res://src/world/materials_lib.gd")

class Builder:
	var tools: Dictionary[Material, SurfaceTool] = {}

	func _st(mat: Material) -> SurfaceTool:
		if not tools.has(mat):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[mat] = st
		return tools[mat]

	func box(mat: Material, at: Vector3, sz: Vector3, rot := Vector3.ZERO) -> void:
		var m := BoxMesh.new()
		m.size = sz
		_st(mat).append_from(m, 0, Transform3D(Basis.from_euler(rot), at))

	func cyl(mat: Material, at: Vector3, r_top: float, r_bot: float, h: float, sides := 12, rot := Vector3.ZERO) -> void:
		var m := CylinderMesh.new()
		m.top_radius = r_top
		m.bottom_radius = r_bot
		m.height = h
		m.radial_segments = sides
		m.rings = 0
		_st(mat).append_from(m, 0, Transform3D(Basis.from_euler(rot), at))

	func ring(mat: Material, at: Vector3, r: float, wire: float, sides := 24, rot := Vector3.ZERO) -> void:
		var m := TorusMesh.new()
		m.inner_radius = maxf(0.01, r - wire)
		m.outer_radius = r
		m.rings = sides
		m.ring_segments = 6
		_st(mat).append_from(m, 0, Transform3D(Basis.from_euler(rot), at))

	## Pointed Gothic ogive stone arch meeting cleanly at a carved keystone peak.
	func pointed_arch(mat: Material, center: Vector3, half_w: float, rise: float, depth: float, thickness := 0.55, yaw := 0.0) -> void:
		var basis := Basis(Vector3.UP, yaw)
		for side: float in [-1.0, 1.0]:
			for step in 7:
				var a0 := float(step) / 7.0 * (PI * 0.5)
				var a1 := float(step + 1) / 7.0 * (PI * 0.5)
				var p0 := Vector3(side * half_w * pow(maxf(0.0, cos(a0)), 1.15), rise * sin(a0), 0)
				var p1 := Vector3(side * half_w * pow(maxf(0.0, cos(a1)), 1.15), rise * sin(a1), 0)
				var mid := (p0 + p1) * 0.5
				var span := p1 - p0
				var tilt := atan2(span.y, span.x)
				var seg := BoxMesh.new()
				seg.size = Vector3(span.length() + 0.18, thickness, depth)
				var xf := Transform3D(basis * Basis(Vector3.BACK, tilt), center + basis * mid)
				_st(mat).append_from(seg, 0, xf)
		var key := BoxMesh.new()
		key.size = Vector3(thickness * 1.15, thickness * 1.25, depth + 0.08)
		_st(mat).append_from(key, 0, Transform3D(basis, center + Vector3(0, rise, 0)))

	func commit(parent: Node3D, node_name: String) -> Node3D:
		var root := Node3D.new()
		root.name = node_name
		parent.add_child(root)
		for mat: Material in tools:
			var inst := MeshInstance3D.new()
			inst.mesh = tools[mat].commit()
			inst.material_override = mat
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(inst)
		return root

static func build(c: EBCastleMap, prog: EBProgression) -> void:
	var b := Builder.new()
	var wall := M.castle_wall()
	var pil := M.castle_pillar()
	var stone := M.stone_floor()
	var dunk := M.dungeon_wall()
	var wood := M.dark_wood()
	var iron := M.forged_iron()
	var gold := M.dark_gold()
	var slate := M.armor_metal(Color("#252d3c"))
	var crag := M.dungeon_wall().duplicate() as StandardMaterial3D
	crag.albedo_color = Color("#1b212d")
	var amber_glass := M.emissive_mat(Color("#e89a45"), 0.92)
	var moon_glass := M.emissive_mat(Color("#5496e8"), 0.85)
	var cyan_rune := M.emissive_mat(Color("#6ae4ff"), 2.1 if prog.castle_state.get("altar_unlocked", false) else 0.75)
	var bio_glow := M.emissive_mat(Color("#364546") if prog.names_restored else Color("#4cf5cb"),
		0.25 if prog.names_restored else 2.2)

	_horizon_and_river(c, b, wall, pil, crag, slate, gold, amber_glass)
	_entry_drawbridge_and_towers(c, b, wall, pil, wood, iron, gold, slate, amber_glass)
	_courtyard_colonnade(c, b, wall, pil, gold, iron, moon_glass)
	_bridge_arches_and_central_gate(c, b, wall, pil, iron, gold, slate, amber_glass)
	_carved_stairway_and_balcony2(b, stone, wall, pil, gold)
	_atrium_dome_and_shaft(c, b, wall, pil, iron, gold, cyan_rune)
	_throne_cathedral(c, b, wall, pil, gold, iron, amber_glass, moon_glass)
	_depths_and_rebirth_vault(c, b, dunk, iron, gold, cyan_rune, bio_glow, prog.names_restored)
	b.commit(c, "CitadelLandmarks")

static func _horizon_and_river(c: EBCastleMap, b: Builder, wall: Material, pil: Material,
		crag: Material, slate: Material, gold: Material, amber: Material) -> void:
	# 1. Moonlit moat river flowing beneath the approach bridge and outer gate.
	var river := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(130.0, 56.0)
	var water := StandardMaterial3D.new()
	water.albedo_color = Color("#0c1c30")
	water.metallic = 0.72
	water.roughness = 0.14
	water.emission_enabled = true
	water.emission = Color("#16395c")
	water.emission_energy_multiplier = 0.52
	river.mesh = plane
	river.material_override = water
	river.position = Vector3(0.0, -2.55, 6.0)
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.add_child(river)

	# Cobblestone approach road & 3-arch bridge extending south into the mist.
	b.box(pil, Vector3(0, -0.55, 16.5), Vector3(9.4, 1.1, 24.0))
	for side: float in [-1.0, 1.0]:
		b.box(wall, Vector3(side * 4.9, 0.55, 16.5), Vector3(0.75, 1.2, 24.0))
		for z: float in [8.0, 14.0, 20.0, 26.0]:
			b.box(pil, Vector3(side * 4.9, 1.35, z), Vector3(0.95, 0.55, 0.95))
	for z: float in [6.5, 14.5, 22.5]:
		b.box(pil, Vector3(0, -5.5, z), Vector3(9.8, 10.0, 2.2))

	# 2. Towering Citadel Main Keep & Suspended Throne Spire looming over the north horizon.
	# Placed safely behind z = -125 and above subterranean vaults (y >= 4) so nothing intrudes underground.
	b.box(wall, Vector3(0, 22.0, -134.0), Vector3(26.0, 36.0, 18.0))
	b.box(pil, Vector3(0, 44.0, -134.0), Vector3(18.0, 12.0, 14.0))
	b.cyl(slate, Vector3(0, 57.5, -134.0), 0.35, 10.5, 17.5, 8)
	b.cyl(gold, Vector3(0, 67.5, -134.0), 0.12, 0.55, 5.0, 8)
	for sx: float in [-4.4, 0.0, 4.4]:
		b.box(amber, Vector3(sx, 35.5, -124.8), Vector3(1.15, 6.2, 0.25))
		b.box(gold, Vector3(sx, 39.0, -124.75), Vector3(1.55, 0.4, 0.35))
	for side: float in [-1.0, 1.0]:
		var tx := side * 17.5
		b.cyl(wall, Vector3(tx, 23.0, -129.0), 4.6, 5.6, 36.0, 8)
		b.cyl(gold, Vector3(tx, 41.2, -129.0), 5.0, 4.7, 0.7, 8)
		b.cyl(slate, Vector3(tx, 48.5, -129.0), 0.25, 5.4, 14.5, 8)
		b.box(amber, Vector3(tx, 31.0, -124.2), Vector3(0.95, 4.8, 0.25))
		b.box(pil, Vector3(side * 13.5, 16.0, -126.5), Vector3(3.0, 22.0, 4.5), Vector3(0, 0, -side * 0.14))

	# 3. Jagged tapered Gothic mountain peaks flanking the citadel island (no boxy cubes!).
	var peaks := [
		[Vector3(-58, 6, -12), 2.4, 24.0, 52.0],
		[Vector3(-72, 16, -68), 3.2, 28.0, 72.0],
		[Vector3(-64, 22, -140), 3.8, 32.0, 86.0],
		[Vector3(58, 8, -18), 2.6, 25.0, 56.0],
		[Vector3(70, 18, -76), 3.4, 29.0, 76.0],
		[Vector3(64, 24, -144), 3.8, 32.0, 88.0],
		[Vector3(-26, 26, -196), 4.5, 36.0, 96.0],
		[Vector3(28, 28, -200), 4.8, 38.0, 102.0],
	]
	for pk in peaks:
		b.cyl(crag, pk[0], pk[1], pk[2], pk[3], 7)
	# Rocky foundation outcrop directly under the Entry Gate & Courtyard
	b.box(crag, Vector3(0, -11.5, -24.0), Vector3(26.0, 21.0, 24.0))
	b.box(crag, Vector3(0, -10.5, -5.0), Vector3(19.0, 19.0, 19.0))

static func _entry_drawbridge_and_towers(c: EBCastleMap, b: Builder, wall: Material, pil: Material,
		wood: Material, iron: Material, gold: Material, slate: Material, amber: Material) -> void:
	# Flush timber drawbridge leading into the Outer Gate (zero physics obstacle)
	for i in 12:
		var z := -12.9 + i * 0.54
		b.box(wood, Vector3(0, 0.012, z), Vector3(5.2, 0.024, 0.48))
	for sx: float in [-2.45, 0.0, 2.45]:
		b.box(iron, Vector3(sx, 0.022, -9.9), Vector3(0.18, 0.022, 6.5))
	# Heavy diagonal drawbridge chains rising to the gatehouse winch slots
	for side: float in [-1.0, 1.0]:
		b.cyl(iron, Vector3(side * 2.55, 2.9, -10.4), 0.085, 0.085, 8.6, 8, Vector3(0.76, 0, 0))
		b.ring(gold, Vector3(side * 2.55, 0.08, -7.2), 0.22, 0.045, 16)
	# Twin towering octagonal Gatehouse Watchtowers framing the Outer Gate
	for side: float in [-1.0, 1.0]:
		var tx := side * 9.2
		var tz := -14.2
		b.cyl(wall, Vector3(tx, 7.5, tz), 2.85, 3.25, 18.0, 8)
		b.cyl(pil, Vector3(tx, 16.6, tz), 3.25, 2.95, 1.3, 8)
		b.cyl(gold, Vector3(tx, 15.9, tz), 3.05, 3.05, 0.22, 8)
		b.cyl(slate, Vector3(tx, 21.4, tz), 0.18, 3.35, 8.6, 8)
		b.box(amber, Vector3(tx, 11.2, tz + 2.85), Vector3(0.55, 2.4, 0.18))
		b.box(amber, Vector3(tx, 6.4, tz + 3.05), Vector3(0.45, 1.9, 0.18))
	# Gatehouse central machicolation crest & battlements above gate_entry
	b.box(pil, Vector3(0, 8.3, -14.1), Vector3(13.6, 2.6, 2.1))
	for i in range(-4, 5):
		b.box(pil, Vector3(i * 1.45, 10.1, -13.5), Vector3(0.85, 1.1, 0.85))
	b.pointed_arch(pil, Vector3(0, 3.6, -13.25), 2.95, 2.55, 0.65, 0.48)
	# Crenelated parapet merlons along the opened Entry Gate sides
	for i in range(-3, 4):
		b.box(pil, Vector3(i * 2.2, 1.72, 4.4), Vector3(0.95, 0.72, 0.95))
	for z: float in [-11.0, -7.5, -4.0, -0.5, 3.0]:
		for side: float in [-1.0, 1.0]:
			b.box(pil, Vector3(side * 8.4, 1.72, z), Vector3(0.95, 0.72, 0.95))
	# Dedicated carved stone piers backing the two entry-side torches
	for side: float in [-1.0, 1.0]:
		b.box(pil, Vector3(side * 8.35, 1.85, -1.0), Vector3(1.15, 3.7, 1.15))
		b.box(gold, Vector3(side * 8.35, 3.75, -1.0), Vector3(1.30, 0.16, 1.30))
	# Hanging Tree extra stone curb & moonlit well iron rim glow
	b.ring(pil, Vector3(-6.0, 0.85, -11.2), 1.22, 0.16, 20)
	c._add_firelight(Vector3(-6.0, 0.45, -11.2), Color("#58b8ff"), 2.2, 5.2)

static func _courtyard_colonnade(c: EBCastleMap, b: Builder, wall: Material, pil: Material,
		gold: Material, iron: Material, moon: Material) -> void:
	# Three-tiered octagonal monument dais + 4 glowing corner braziers around the Statue!
	b.cyl(pil, Vector3(0, 0.16, -23.5), 3.15, 3.45, 0.32, 8)
	b.cyl(pil, Vector3(0, 0.44, -23.5), 2.55, 2.80, 0.28, 8)
	b.ring(gold, Vector3(0, 1.22, -23.5), 1.95, 0.08, 24)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var at := Vector3(sx * 2.25, 0.0, -23.5 + sz * 2.25)
			b.cyl(iron, at + Vector3(0, 0.62, 0), 0.22, 0.30, 1.24, 10)
			b.cyl(gold, at + Vector3(0, 1.28, 0), 0.38, 0.20, 0.22, 12)
			b.cyl(moon, at + Vector3(0, 1.44, 0), 0.16, 0.26, 0.20, 10)
	c._add_firelight(Vector3(0, 2.4, -23.5), Color("#8ecaff"), 2.6, 8.5)
	# Grand Gothic colonnade arches & soaring overhead ribs framing the open sky
	for pz: float in [-18.5, -24.0, -29.5]:
		for sx: float in [-1.0, 1.0]:
			b.cyl(pil, Vector3(sx * 9.5, 4.2, pz), 0.55, 0.62, 8.4, 10)
			b.cyl(gold, Vector3(sx * 9.5, 7.6, pz), 0.72, 0.60, 0.35, 10)
		b.pointed_arch(pil, Vector3(0, 7.6, pz), 9.4, 4.2, 0.75, 0.55)
	b.pointed_arch(pil, Vector3(0, 3.8, -33.2), 3.45, 2.5, 0.7, 0.5)
	# Cantilevered stone corbel support underneath East Balcony 1
	b.box(wall, Vector3(14.5, -5.5, -24.0), Vector3(8.0, 10.0, 8.0))
	b.pointed_arch(pil, Vector3(14.5, -1.8, -19.2), 3.6, 1.4, 1.1, 0.55)

static func _bridge_arches_and_central_gate(c: EBCastleMap, b: Builder, wall: Material, pil: Material,
		iron: Material, gold: Material, slate: Material, amber: Material) -> void:
	# Three towering abyssal stone piers & pointed arches holding up the Long Bridge!
	for z: float in [-35.5, -43.0, -50.5]:
		b.box(wall, Vector3(0, -11.5, z), Vector3(8.2, 21.0, 2.4))
		b.box(pil, Vector3(0, -1.2, z), Vector3(9.0, 1.1, 3.0))
	for z: float in [-39.25, -46.75]:
		b.pointed_arch(pil, Vector3(0, -4.6, z), 3.2, 3.6, 7.6, 0.85, PI * 0.5)
	# Tall wrought-iron torch standards flanking the bridge span
	for z: float in [-37.0, -43.0, -49.0]:
		for side: float in [-1.0, 1.0]:
			b.cyl(iron, Vector3(side * 4.05, 2.75, z), 0.10, 0.14, 1.9, 8)
			b.cyl(gold, Vector3(side * 4.05, 3.72, z), 0.30, 0.15, 0.22, 10)
			b.cyl(amber, Vector3(side * 4.05, 3.92, z), 0.12, 0.20, 0.25, 8)
	# Monumental Central Gatehouse at north end of the Long Bridge (z = -51.8)
	for side: float in [-1.0, 1.0]:
		b.cyl(wall, Vector3(side * 5.2, 6.2, -52.1), 1.95, 2.30, 14.0, 8)
		b.cyl(slate, Vector3(side * 5.2, 15.6, -52.1), 0.15, 2.35, 5.4, 8)
	b.box(pil, Vector3(0, 7.4, -52.0), Vector3(9.8, 2.8, 1.8))
	b.pointed_arch(pil, Vector3(0, 3.6, -51.2), 3.7, 2.8, 0.75, 0.52)
	b.ring(gold, Vector3(0, 7.3, -51.05), 0.95, 0.12, 24, Vector3(PI * 0.5, 0, 0))
	c._add_firelight(Vector3(0, 5.2, -50.6), Color("#ffbe72"), 2.4, 8.0)

static func _carved_stairway_and_balcony2(b: Builder, stone: Material, wall: Material,
		pil: Material, gold: Material) -> void:
	# Flush visual stone stair steps laid over the two smooth walkable ramps (no collision!)
	for ramp_z: float in [-52.0, -63.0]:
		var base_y := 0.0 if ramp_z > -58.0 else 2.25
		for step in 10:
			var frac := (float(step) + 0.5) / 10.0
			var y := base_y + frac * 2.25 - 0.075
			var z := ramp_z - frac * 5.0
			b.box(stone, Vector3(0, y, z), Vector3(8.55, 0.16, 0.54))
			b.box(gold, Vector3(0, y + 0.082, z + 0.25), Vector3(8.50, 0.018, 0.04))
	# Four Gothic rib-vault arches spanning overhead along the Central Stairway
	for i in 4:
		var z := -54.0 - i * 4.2
		var y := 5.2 + i * 1.1
		b.pointed_arch(pil, Vector3(0, y, z), 4.6, 2.6, 0.65, 0.45)
	# Cantilevered stone foundation under Balcony 2
	b.box(wall, Vector3(9.6, -3.5, -60.0), Vector3(8.6, 11.0, 8.0))

static func _atrium_dome_and_shaft(c: EBCastleMap, b: Builder, wall: Material, pil: Material,
		iron: Material, gold: Material, cyan: Material) -> void:
	# Grand 12-sided Gothic Cylindrical Atrium rising above the Elevator Hall!
	# Skip the south doorway arc (sin > 0.72) so the stairway entrance stays wide open.
	var center := Vector3(0, 4.5, -76.0)
	var radius := 10.6
	for i in 12:
		var ang := float(i) * TAU / 12.0
		if sin(ang) > 0.72:
			continue
		var pos := center + Vector3(cos(ang) * radius, 8.5, sin(ang) * radius)
		b.cyl(pil, pos, 0.62, 0.72, 17.0, 10)
		b.cyl(gold, pos + Vector3(0, 4.2, 0), 0.80, 0.70, 0.35, 10)
	b.ring(pil, center + Vector3(0, 16.5, 0), radius, 0.65, 36)
	b.ring(gold, center + Vector3(0, 15.8, 0), radius - 0.3, 0.16, 36)
	# Soaring vertical royal elevator hoist chains & overhead brass gear crown above the lift!
	var lift := Vector3(0, 4.5, -81.2)
	b.ring(gold, lift + Vector3(0, 0.04, 0), 2.75, 0.10, 32)
	for i in 4:
		var ang := float(i) * PI * 0.5 + PI * 0.25
		var cx := lift.x + cos(ang) * 2.45
		var cz := lift.z + sin(ang) * 2.45
		b.cyl(iron, Vector3(cx, lift.y + 8.5, cz), 0.08, 0.08, 17.0, 8)
		b.cyl(gold, Vector3(cx, lift.y + 12.5, cz), 0.20, 0.20, 0.45, 10)
	b.ring(gold, lift + Vector3(0, 14.5, 0), 2.85, 0.22, 32)
	b.ring(iron, lift + Vector3(0, 15.2, 0), 2.15, 0.16, 28)
	c._add_firelight(lift + Vector3(0, 8.8, 0), Color("#92ccff"), 3.2, 16.0)
	# Ancient rune arch framing the west descent to the Underground Altar
	b.pointed_arch(pil, Vector3(-6.8, 7.2, -80.5), 1.9, 1.9, 0.75, 0.42, PI * 0.5)
	b.ring(cyan, Vector3(-6.8, 8.6, -80.5), 0.48, 0.07, 20, Vector3(0, 0, PI * 0.5))

static func _throne_cathedral(c: EBCastleMap, b: Builder, wall: Material, pil: Material,
		gold: Material, iron: Material, amber: Material, moon: Material) -> void:
	# Transform the Throne Room into a soaring suspended Gothic Cathedral!
	var y := 12.0
	# 6 backlit tall Gothic stained-glass lancet windows along the east & west walls
	for wz: float in [-94.0, -103.0, -112.0]:
		for side: float in [-1.0, 1.0]:
			var wx := side * 10.65
			b.box(pil, Vector3(wx, y + 4.8, wz), Vector3(0.45, 6.8, 3.2))
			b.box(moon if wz > -106.0 else amber, Vector3(wx - side * 0.14, y + 4.8, wz), Vector3(0.16, 5.9, 2.3))
			# Window mullions
			b.box(iron, Vector3(wx - side * 0.22, y + 4.8, wz), Vector3(0.10, 6.0, 0.14))
			for h: float in [3.2, 5.0, 6.6]:
				b.box(iron, Vector3(wx - side * 0.22, y + h, wz), Vector3(0.10, 0.12, 2.4))
			c._add_firelight(Vector3(wx - side * 1.4, y + 4.6, wz),
				Color("#84beff") if wz > -106.0 else Color("#ffc278"), 2.4, 11.0)
	# Real sculpted Gothic stained-glass cathedral windows flanking the royal banners behind the Throne!
	for sx: float in [-7.6, 7.6]:
		var pane := c._spawn_prop("gothic_window", Vector3(sx, y + 3.2, -119.55), 2.85)
		c.Fit.finish(pane, Color("#ffcf87"), Color("#f2a44b"), 0.85)
		c._add_firelight(Vector3(sx, y + 5.2, -118.2), Color("#ffc87c"), 2.4, 11.0)
	# Sculpted Gilded Twin-Wing Sunburst Reredos Screen directly behind the Golden Throne
	b.box(gold, Vector3(0, y + 4.2, -118.8), Vector3(4.6, 7.2, 0.45))
	b.ring(gold, Vector3(0, y + 6.4, -118.4), 2.1, 0.14, 32, Vector3(PI * 0.5, 0, 0))
	for i in 7:
		var ang := (float(i) - 3.0) * 0.36
		b.box(gold, Vector3(sin(ang) * 2.4, y + 6.4 + cos(ang) * 2.4, -118.5),
			Vector3(0.18, 2.4, 0.14), Vector3(0, 0, -ang))
	# Overhead gilded cathedral vault ribs + two massive iron-and-gold chandeliers!
	for az: float in [-92.0, -99.0, -106.0, -113.0]:
		b.pointed_arch(pil, Vector3(0, y + 8.8, az), 10.6, 4.4, 0.95, 0.62)
		b.pointed_arch(gold, Vector3(0, y + 8.6, az), 10.2, 4.1, 0.25, 0.16)
	b.box(wall, Vector3(0, y + 13.6, -103.0), Vector3(22.6, 0.7, 34.8))
	for cz: float in [-95.5, -107.0]:
		b.cyl(iron, Vector3(0, y + 11.4, cz), 0.10, 0.10, 4.4, 8)
		b.ring(gold, Vector3(0, y + 9.2, cz), 2.65, 0.14, 32)
		b.ring(iron, Vector3(0, y + 9.2, cz), 1.65, 0.10, 24)
		for k in 8:
			var a := float(k) * TAU / 8.0
			b.cyl(amber, Vector3(cos(a) * 2.65, y + 9.52, cz + sin(a) * 2.65), 0.08, 0.10, 0.36, 8)
		c._add_firelight(Vector3(0, y + 8.4, cz), Color("#ffc77c"), 3.2, 16.0)

static func _depths_and_rebirth_vault(c: EBCastleMap, b: Builder, dunk: Material, iron: Material,
		gold: Material, cyan: Material, bio: Material, darkened: bool) -> void:
	# 1. Ancient geometric rune circle inlaid around the White Obelisk Altar!
	var altar := Vector3(-21.0, -5.0, -74.0)
	b.ring(cyan, altar + Vector3(0, 0.025, 0), 2.65, 0.06, 40)
	b.ring(gold, altar + Vector3(0, 0.025, 0), 3.35, 0.05, 44)
	b.ring(cyan, altar + Vector3(0, 0.025, 0), 4.10, 0.04, 48)
	# Overhead subterranean vault ribs in Altar Room
	for az: float in [-69.0, -74.0, -79.0]:
		b.pointed_arch(dunk, Vector3(-21.0, -0.4, az), 8.2, 3.0, 0.85, 0.55)
	c._add_firelight(altar + Vector3(0, 2.8, 0), Color("#7adfff"), 2.4, 11.0)

	# 2. Ancient-tech vaulted steel ceiling ribs, solid cap & overhead power bus in the Rebirth Chamber!
	var chamber := Vector3(1.5, -5.0, -108.5)
	b.box(dunk, chamber + Vector3(0, 7.4, 0), Vector3(15.6, 0.8, 19.0))
	for cz: float in [-101.0, -105.5, -110.0, -114.5]:
		b.pointed_arch(iron, Vector3(chamber.x, -0.2, cz), 7.2, 3.4, 0.65, 0.42)
		b.pointed_arch(bio, Vector3(chamber.x, -0.32, cz), 6.9, 3.2, 0.14, 0.09)
	# Suspended holographic diagnostic halo above the Rebirth Chamber combat floor
	b.ring(iron, chamber + Vector3(0, 4.9, 0.2), 3.2, 0.14, 36)
	b.ring(bio, chamber + Vector3(0, 4.78, 0.2), 3.0, 0.06, 36)
	if not darkened:
		c._add_firelight(chamber + Vector3(0, 4.4, 0.2), Color("#4cf5cb"), 2.6, 13.0)
