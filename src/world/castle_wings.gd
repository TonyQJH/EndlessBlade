extends RefCounted

## The original roads remain playable. The east walk crosses above the
## bridge; the west watercourse is a longer way out of the cells. Roster
## selection is independent of combat, loading order and character level.
const WATCHES := {
	"enc_bell_low": ["wick_keeper", "hedge_knight", "cavalier", "rogue_knight"],
	"enc_bell_high": ["bell_founder", "frost_paladin", "storm_paladin", "venom_paladin", "sun_champion"],
	"enc_sluice": ["sluice_diver", "wood_jester", "marrow_fiend", "shadow_reaver", "void_stalker"],
	"enc_ossuary": ["bone_fisher", "rookbane", "plated_sorok", "blood_sentinel"],
	"enc_cistern": ["tide_bearer", "executioner", "brute", "warden"],
	"enc_choir": ["mute_cantor", "stone_scribe", "plated_golem", "stone_titan", "knight_templar"],
}
const VAULTS := {
	"kuero": ["灰烬封室", -43.5, Color("#ff7548")],
	"gortoel": ["惊雷封室", -28.5, Color("#a79aff")],
	"ealoseum": ["长夜封室", -13.5, Color("#52d7cb")],
	"zero_mech": ["重生密室", 1.5, Color("#4cebc2")],
}
const ARENA := Vector3(0, 25, -146)
const M := preload("res://src/world/materials_lib.gd")

static func watch(key: String, p: EBProgression) -> String:
	var pool: Array = WATCHES[key]
	var offset := absi(p.bloodline) - 1 + p.ng_plus_level + int(p.is_negative_bloodline())
	return pool[offset % pool.size()]

static func _arch(c: EBCastleMap, center: Vector3, span: float, opening: float, height: float, stone: Material) -> void:
	c._flanks(center, opening * 0.5, span * 0.5, height, stone, 0.9)
	c._gate_surround(center, opening, 4.9)
	if height > 5.0:
		c._solid_box(center + Vector3.UP * (5.0 + (height - 5.0) * 0.5), Vector3(opening, height - 5.0, 0.88), stone)

static func _seal(c: EBCastleMap, pos: Vector3, width: float, energy: Color) -> void:
	var edge := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = width * 0.88
	ring.outer_radius = width
	ring.rings = 32
	ring.ring_segments = 8
	edge.mesh = ring
	edge.rotation.x = PI * 0.5
	edge.position = pos
	edge.material_override = M.emissive_mat(energy, 1.85)
	c.add_child(edge)
	_ornament(c, pos, Vector3(width, width, 0.08), M.dark_gold(), PI * 0.25)
	_ornament(c, pos + Vector3.BACK * 0.07, Vector3(width * 0.19, width * 1.08, 0.06), edge.material_override)

static func _ornament(c: EBCastleMap, pos: Vector3, size: Vector3, material: Material, angle := 0.0) -> void:
	var part := MeshInstance3D.new()
	var block := BoxMesh.new()
	block.size = size
	part.mesh = block
	part.position = pos
	part.rotation.z = angle
	part.material_override = material
	c.add_child(part)

static func _bell(c: EBCastleMap, rim: Vector3, scale: float) -> void:
	# Cast ribs, lip and hanging hammer. The ornament is overhead and
	# must not create an invisible floor in camera or checkpoint probes.
	var gold := M.dark_gold()
	var iron := M.forged_iron()
	for band in [
		[1.01, 1.06, 0.12, 0.0, gold], [0.74, 1.02, 0.42, 0.26, iron],
		[0.54, 0.75, 1.02, 0.97, iron], [0.64, 0.67, 0.09, 1.0, gold],
		[0.36, 0.55, 0.23, 1.59, gold], [0.11, 0.11, 2.0, 2.70, iron],
		[0.13, 0.13, 0.65, -0.26, gold], [0.23, 0.20, 0.30, -0.58, iron],
	]:
		var node := MeshInstance3D.new()
		var shape := CylinderMesh.new()
		shape.top_radius = band[0] * scale
		shape.bottom_radius = band[1] * scale
		shape.height = band[2] * scale
		shape.radial_segments = 24
		node.mesh = shape
		node.position = rim + Vector3.UP * (band[3] * scale)
		node.material_override = band[4]
		c.add_child(node)
	_ornament(c, rim + Vector3.UP * 3.6 * scale, Vector3(4.1, 0.28, 0.42) * scale, M.dark_wood())
	# Half of the old sluice chain is now the bell pull. Alternate the
	# links in one mesh so they read in silhouette from either staircase.
	var chain := SurfaceTool.new()
	chain.begin(Mesh.PRIMITIVE_TRIANGLES)
	var link := TorusMesh.new()
	link.inner_radius = 0.082
	link.outer_radius = 0.14
	link.rings = 16
	link.ring_segments = 8
	for i in 7:
		var frame := Basis(Vector3.UP, PI * (0.13 + 0.5 * (i % 2))) * Basis(Vector3.RIGHT, PI * 0.5)
		frame = frame.scaled(Vector3(1.0, 1.54, 1.0))
		chain.append_from(link, 0, Transform3D(frame, Vector3.DOWN * (0.285 * i)))
	var pull := MeshInstance3D.new()
	pull.mesh = chain.commit()
	pull.position = rim
	pull.scale = Vector3.ONE * scale
	pull.material_override = iron
	c.add_child(pull)

static func _runner(c: EBCastleMap, center: Vector3, length: float, color: Color) -> void:
	var carpet := M.cloth_banner(color)
	_ornament(c, center + Vector3.UP * 0.006, Vector3(3.52, 0.012, length), carpet)
	for side: float in [-1.0, 1.0]:
		_ornament(c, center + Vector3(1.58 * side, 0.015, 0), Vector3(0.038, 0.008, length), M.dark_gold())
		_ornament(c, center + Vector3(1.66 * side, 0.015, 0), Vector3(0.014, 0.008, length), M.dark_gold())

static func _shrine(c: EBCastleMap, center: Vector3, color: Color) -> void:
	for side: float in [-1.0, 1.0]:
		var point := center + Vector3(3.4 * side, 0.0, 0)
		_ornament(c, point + Vector3.UP * 3.45, Vector3(0.85, 6.9, 1.05), M.castle_pillar())
		for h in [0.54, 4.7, 6.62]:
			_ornament(c, point + Vector3.UP * h, Vector3(1.06, 0.19, 1.21), M.dark_gold())
		var pane := c._spawn_prop("gothic_window", point + Vector3(-0.94 * side, 1.60, 0.18), 1.98)
		c.Fit.finish(pane, color.lightened(0.32), color, 1.0)
		c._add_firelight(point + Vector3(0, 2.8, 1.64), color, 2.5, 6.8)
	_ornament(c, center + Vector3.UP * 6.68, Vector3(7.88, 0.58, 1.08), M.dark_wood())
	_ornament(c, center + Vector3.UP * 6.3, Vector3(7.78, 0.11, 0.98), M.dark_gold())

static func belfry(c: EBCastleMap, p: EBProgression) -> void:
	# The walk spans the north opening in the first balcony and the
	# south opening in the second. A real ramp bridges their 2.25 m rise.
	var stone := M.stone_floor()
	var wall := M.castle_wall()
	c._floor("bell_walk", Vector3(14.5, -0.50, -34.25), Vector3(9, 1, 11.5), stone)
	c._ramp("bell_stairs", Vector3(13, 0, -40), 5.0, 2.25, 12.0, stone)
	c._floor("bell_stairs", Vector3(13, 1.75, -50.35), Vector3(12, 1, 10.7), stone)
	_runner(c, Vector3(13, 0, -34.25), 10.8, Color("#451c19"))
	_runner(c, Vector3(12, 2.25, -50.35), 9.65, Color("#451c19"))
	for section in [[-28.5, 14.25, 0.0, "gate_gallery"], [-39.4, 13.0, 0.0, "gate_chime"],
			[-55.7, 10.3, 2.25, "gate_belfry"]]:
		var gate := Vector3(section[1], section[2], section[0])
		var width := 4.6
		var half := width * 0.5
		for rim in [10.0 if gate.z == -28.5 else 7.0, 19.0]:
			var inner := gate.x + signf(rim - gate.x) * half
			c._solid_box(Vector3((inner + rim) * 0.5, gate.y + 1.2, gate.z),
				Vector3(absf(inner - rim), 2.4, 0.84), wall)
		c._add_portcullis(section[3], gate, width, 4.6, p)
		for side: float in [-1.0, 1.0]:
			var base := gate + Vector3.RIGHT * side * 2.97
			_ornament(c, base + Vector3.UP * 3.04, Vector3(0.88, 6.08, 1.38), M.castle_pillar())
			c._spawn_prop("banner", base + Vector3(0, 3.30, 0.73), 1.65, 0, Color("#bf8644"))
			c._add_torch(base + Vector3(0.48 * side, 2.32, 0.89))
		_ornament(c, gate + Vector3.UP * 5.72, Vector3(7.27, 0.68, 1.57), M.castle_pillar())
		_ornament(c, gate + Vector3.UP * 5.28, Vector3(7.19, 0.12, 1.39), M.dark_gold())
		_seal(c, gate + Vector3(0, 5.55, 1.03), 0.54, Color("#fbc35b"))
	for x: float in [6.7, 19.3]:
		var posts: Array[Vector3] = []
		for row in 2:
			var y := row * 2.25
			var z := -34.0 if not row else -50.35
			var edge := 9.73 if not row and x < 13.0 else x
			c._solid_box(Vector3(edge, y + 0.76, z), Vector3(0.72, 1.52, 12 if not row else 10.9), wall)
			for side in [-1, 1]:
				posts.append(Vector3(edge, y + 1.52, z + side * 3.8))
			c._add_torch(Vector3(edge + (0.46 if x < 13 else -0.46), y + 2.08, z), PI * 0.5 if x < 13 else -PI * 0.5)
		c._parapet_posts(posts, 0.8)
		c._solid_box(Vector3(x, 1.86, -42.5), Vector3(0.72, 1.62, 5.8), wall, Vector3(atan2(2.25, 5.0), 0, 0))
		var post := Vector3(x, 4.52, -41)
		_bell(c, post, 0.89)
		_ornament(c, post + Vector3(0, -0.36, -1.4), Vector3(0.74, 7.8, 0.74), M.dark_wood())
		_ornament(c, post + Vector3(0, 3.17, -0.65), Vector3(0.72, 0.41, 2.75), M.dark_wood())
		_ornament(c, post + Vector3(0, 3.34, 0), Vector3(3.58, 0.12, 0.46), M.dark_gold())
		c._add_firelight(post + Vector3(0, -0.5, 0.84), Color("#ffc36b"), 2.4, 5.8)
	c._spawn_prop("magic_lantern", Vector3(17.72, 2.28, -48.0), 2.35)
	c._add_firelight(Vector3(17.60, 3.1, -47.8), Color("#97cfff"), 1.9, 4.5)
	c._add_enemy("enc_bell_low", watch("enc_bell_low", p), "东廊下层", Vector3(13, 0, -34), 0, "gate_chime", p)
	c._add_enemy("enc_bell_high", watch("enc_bell_high", p), "东廊钟楼", Vector3(12, 2.25, -50), 0, "gate_belfry", p)
	c._add_chest("chest_bell", Vector3(17.1, 2.25, -53.2), 1600, p)
	c._add_gold_bag("gold_bell", Vector3(11.4, 0, -36.7), 310, p)

static func cistern(c: EBCastleMap, p: EBProgression) -> void:
	var wall := M.dungeon_wall()
	var y := -5.0
	c._floor("cistern", Vector3(-31, y - 0.5, -35.5), Vector3(16, 1, 47), M.stone_floor())
	c._solid_box(Vector3(-39.4, -1.6, -35.5), Vector3(1, 6.8, 48), wall)
	for z: float in [-11.7, -59.3]:
		c._solid_box(Vector3(-31, -1.6, z), Vector3(16.8, 6.8, 1), wall)
	c._solid_box(Vector3(-22.6, -1.6, -47.0), Vector3(1, 6.8, 24), wall)
	# Fluted galleries with narrow channels of reflected blue light.
	var water := M.emissive_mat(Color("#16456b"), 0.60)
	for x: float in [-38.1, -24.1]:
		_ornament(c, Vector3(x, y + 0.006, -36), Vector3(0.67, 0.01, 44), water)
		for z: float in [-15, -27, -33, -42, -48, -57]:
			c._solid_box(Vector3(x, -1.35, z), Vector3(1, 7.3, 1), M.castle_pillar())
			c._spawn_prop("magic_lantern", Vector3(x, -2.8, z + 0.62), 2.5, 0)
			c._add_firelight(Vector3(x, -2.36, z + 0.76), Color("#6bbbef"), 2.0, 8.0)
		for z: float in [-19.5, -31.1, -43.5, -54.5]:
			var sign_x := -1.0 if x < -31 else 1.0
			if sign_x > 0 and z > -25:
				continue
			c._spawn_prop("banner", Vector3(x + sign_x * 0.63, y + 2.66, z), 2.08,
				-sign_x * PI / 2, Color("#5d97ad"))
	for z: float in [-15, -27, -33, -42, -48, -57]:
		_ornament(c, Vector3(-31, 2.02, z), Vector3(14, 0.36, 0.58), M.dark_wood())
		for s: float in [-1.0, 1.0]:
			_ornament(c, Vector3(-31 + s * 5.82, 1.17, z), Vector3(3.1, 0.34, 0.51), M.dark_wood(), -s * 0.72)
	_ornament(c, Vector3(-31, 2.44, -35.5), Vector3(16, 0.46, 47), wall)
	# The roof is opaque. Keep each opponent readable across the dark
	# waterline without turning the entire chamber into a lit courtyard.
	for z: float in [-21, -37, -51]:
		var glow := Vector3(-29.25, -1.46, z + 1.50)
		c._spawn_prop("magic_lantern", glow + Vector3.UP * 1.84, 2.56, PI * 0.25)
		_ornament(c, glow + Vector3.UP * 2.81, Vector3(0.065, 1.6, 0.065), M.forged_iron())
		c._add_firelight(glow, Color("#9bdff7"), 5.7, 8.6)
		c._add_firelight(Vector3(-33.5, -2.45, z - 1.9), Color("#ffb874"), 3.5, 6.6)
		c._add_torch(Vector3(-38.32, -2.40, z), PI * 0.5)
	for row in 2:
		var pos := Vector3(-31, y, -29.5 - 15 * row)
		c._flanks(pos, 2.8, 8.1, 5.6, wall)
		c._add_portcullis("gate_sluice" if row == 0 else "gate_crypt", pos, 5.6, 4.85, p)
		_seal(c, pos + Vector3(0, 5.45, 1.0), 0.57, Color("#77dcef"))
		# The upstream survey continues through both gates. Chalk is
		# painted on the masonry and doesn't add an interaction target.
		var chalk := M.emissive_mat(Color("#db9b63"), 0.56)
		var mark := pos + Vector3(-4.42, 1.38, 0.51)
		_ornament(c, mark, Vector3(1.68, 0.036, 0.016), chalk, 0.024)
		_ornament(c, mark + Vector3.UP * 0.39, Vector3(0.052, 0.67, 0.016), chalk, -0.06)
		for sign_x: float in [-1, 1]:
			_ornament(c, mark + Vector3(sign_x * 0.14 + 0.02, 0.59, 0.005),
				Vector3(0.052, 0.44, 0.018), chalk, sign_x * 0.74)
	for spec in [["enc_sluice", "西渠水闸", -21, "gate_sluice"], ["enc_ossuary", "白骨回廊", -37, "gate_crypt"],
			["enc_cistern", "蓄水厅", -51, ""]]:
		c._add_enemy(spec[0], watch(spec[0], p), spec[1], Vector3(-31, y, spec[2]),
			PI * 0.5 if spec[0] == "enc_sluice" else 0.0, spec[3], p)
	c._add_potion("pot_cistern", Vector3(-35, y, -33), p)
	c._add_chest("chest_cistern", Vector3(-35, y, -56), 2400, p)
	c._add_portal("portal_waterlift", "水闸升梯 · 前往大厅", Vector3(-30, y + 0.2, -57),
		Vector3(5.7, 4.6, -70.5), "elevator_room")
	c._add_portal("portal_waterlift_back", "水闸升梯 · 返回西渠", Vector3(6.6, 4.7, -74.6),
		Vector3(-28.3, y + 0.1, -53.5), "cistern")
	# Retrace the other wing in the same cycle, even after choosing
	# the well first. This is the service exit, not a climb up the well.
	c._add_portal("portal_postern", "旧矿道 · 返回城门", Vector3(-35.7, y + 0.20, -15.6),
		Vector3(-3.1, 0.1, -7.4), "entry_gate")
	c._gate_surround(Vector3(-35.7, y, -12.2), 3.9, 4.1)
	_seal(c, Vector3(-35.7, -2.55, -12.32), 0.70, Color("#efbf72"))
	c._add_portal("portal_return", "王座升降梯 · 返回大厅", Vector3(-5.5, 12.2, -89),
		Vector3(3.4, 4.6, -80.5), "elevator_room")
	c._spawn_prop("weapon_rack", Vector3(-38.15, y, -18.4), 1.3, PI * 0.5)
	for where: Vector3 in [Vector3(-30, y, -57), Vector3(6.6, 4.5, -74.6), Vector3(-5.5, 12, -89)]:
		_landing(c, where)

static func _landing(c: EBCastleMap, pos: Vector3) -> void:
	for r: float in [1.35, 1.52]:
		var rim := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = r - 0.055
		ring.outer_radius = r
		ring.rings = 32
		ring.ring_segments = 6
		rim.mesh = ring
		rim.position = pos + Vector3.UP * 0.008
		rim.material_override = M.dark_gold()
		c.add_child(rim)

static func depths(c: EBCastleMap, p: EBProgression) -> void:
	# Four chambers run beneath the palace. Stand at the altar and see
	# their lights before deciding which seal to break.
	var wall := M.dungeon_wall()
	var y := -5.0
	_arch(c, Vector3(-21, y, -82.4), 16.8, 6, 6.4, wall)
	c._floor("choir", Vector3(-21, y - 0.5, -90), Vector3(60, 1, 16), M.throne_marble())
	_runner(c, Vector3(-21, y, -89.9), 15.65, Color("#172741"))
	for z: float in [-96.7, -95.95, -84.3, -85.05]:
		_ornament(c, Vector3(-21, y + 0.017, z), Vector3(59.8, 0.012, 0.050), M.dark_gold())
	c._add_firelight(Vector3(-21, 0.2, -88.1), Color("#83adc9"), 3.3, 10.5)
	for x: float in [-40.2, -1.8]:
		c._solid_box(Vector3(x, -1.6, -82.4), Vector3(22, 6.8, 1), wall)
	for x: float in [-51.3, 9.3]:
		c._solid_box(Vector3(x, -1.6, -90), Vector3(1, 6.8, 16), wall)
	c._add_enemy("enc_choir", watch("enc_choir", p), "无名者前庭", Vector3(-21, y, -90.5), 0, "", p)
	c._add_chest("chest_choir", Vector3(-22.2, y, -96.2), 3100, p)
	for id: String in VAULTS:
		var info: Array = VAULTS[id]
		var x: float = info[1]
		var color: Color = info[2]
		var mouth := Vector3(x, y, -98)
		c._floor("vault_" + id, Vector3(x, y - 0.5, -107.25), Vector3(15, 1, 18.5), M.throne_marble())
		c._flanks(mouth, 2.7, 7.5, 6.4, wall, 1.1)
		c._add_portcullis("seal_" + id, mouth, 5.4, 4.9, p)
		_seal(c, mouth + Vector3(0, 5.52, 1.06), 0.68, color)
		_runner(c, mouth + Vector3.FORWARD * 8.42, 16.76, color.darkened(0.78))
		_ornament(c, mouth + Vector3.UP * 6.36, Vector3(14.94, 0.33, 1.54), M.castle_pillar())
		_ornament(c, mouth + Vector3.UP * 6.14, Vector3(14.94, 0.072, 1.38), M.dark_gold())
		_shrine(c, Vector3(x, y, -115.75), color)
		c._solid_box(Vector3(x - 7.5, -1.45, -107.3), Vector3(0.72, 7.1, 18.6), wall)
		c._solid_box(Vector3(x, -1.45, -116.65), Vector3(15.1, 7.1, 0.82), wall)
		for side: float in [-1.0, 1.0]:
			c._spawn_prop("banner", mouth + Vector3(4.33 * side, 2.72, 0.72), 2.2, 0, color)
			c._add_firelight(Vector3(x + 3.45 * side, -2.55, -96.8), color, 2.4, 8)
			c._add_torch(Vector3(x + 3.5 * side, -2.1, -99.0), PI)
			var plinth := Vector3(x + 5.5 * side, y, -113.8)
			c._solid_box(plinth + Vector3.UP * 0.5, Vector3(1.5, 1, 1.5), M.castle_pillar())
			c._spawn_prop("statue", plinth + Vector3.UP, 1.35, -side * 0.44, color.lightened(0.5))
			c._add_torch(plinth + Vector3(-0.92 * side, 1.9, 0.96))
			for z in [-103.6, -110.1]:
				var base := Vector3(x + 6.74 * side, y, z)
				_ornament(c, base + Vector3.UP * 3.28, Vector3(0.76, 6.56, 1.3), M.castle_pillar())
				for h in [0.44, 4.0]:
					_ornament(c, base + Vector3.UP * h, Vector3(0.89, 0.19, 1.47), M.dark_gold())
				c._spawn_prop("banner", base + Vector3.LEFT * side * 0.45 + Vector3.UP * 2.65, 2.54, -PI * side / 2, color)
		c._add_firelight(Vector3(x, -0.9, -109.8), color, 3.8, 12)
		if id == "zero_mech":
			_rebirth_pods(c, Vector3(x, y, -108.5), p.names_restored)
		else:
			_bell(c, Vector3(x, y + 3.0, -114.76), 1.0)
		c._add_enemy("enc_deep_" + id, id, info[0], Vector3(x, y, -107.0), 0.0, "", p)
	c._solid_box(Vector3(9, -1.45, -107.3), Vector3(0.72, 7.1, 18.6), wall)

## Seven dormant cloning pods lining the Rebirth Chamber. Placed along the
## back and outer walls so the combat lane stays clear; dim after true ending.
static func _rebirth_pods(c: EBCastleMap, center: Vector3, darkened: bool) -> void:
	var bank := Node3D.new()
	bank.name = "RebirthPods"
	c.add_child(bank)
	var iron := M.forged_iron()
	var gold := M.dark_gold()
	var fluid := StandardMaterial3D.new()
	fluid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fluid.albedo_color = Color("#11282888") if darkened else Color("#36f0b958")
	fluid.emission_enabled = not darkened
	fluid.emission = Color("#34f0bc")
	fluid.emission_energy_multiplier = 1.65
	fluid.roughness = 0.14
	fluid.metallic = 0.12
	var core_mat := M.emissive_mat(Color("#243336") if darkened else Color("#4cf5cb"), 0.25 if darkened else 2.2)
	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Color("#705c38")
	hull_mat.metallic = 0.85
	hull_mat.roughness = 0.34
	var spots := [
		Vector3(-3.8, 0.0, -6.1), Vector3(0.0, 0.0, -6.5), Vector3(3.8, 0.0, -6.1),
		Vector3(-5.3, 0.0, -2.5), Vector3(5.3, 0.0, -2.5),
		Vector3(-5.3, 0.0, 2.5), Vector3(5.3, 0.0, 2.5),
	]
	for idx in spots.size():
		var at: Vector3 = center + spots[idx]
		var pod := Node3D.new()
		pod.position = at
		bank.add_child(pod)
		# Heavy base & upper collar
		for y_cap: float in [0.22, 3.62]:
			var cap := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.72
			cyl.bottom_radius = 0.78 if y_cap < 1.0 else 0.72
			cyl.height = 0.44
			cyl.radial_segments = 16
			cap.mesh = cyl
			cap.position.y = y_cap
			cap.material_override = iron
			pod.add_child(cap)
			var ring := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.69
			torus.outer_radius = 0.76
			torus.rings = 20
			torus.ring_segments = 6
			ring.mesh = torus
			ring.position.y = y_cap + (0.20 if y_cap < 1.0 else -0.20)
			ring.material_override = gold
			pod.add_child(ring)
		# Glowing bio-stasis glass cylinder
		var tube := MeshInstance3D.new()
		var glass := CylinderMesh.new()
		glass.top_radius = 0.61
		glass.bottom_radius = 0.61
		glass.height = 3.05
		glass.radial_segments = 18
		tube.mesh = glass
		tube.position.y = 1.92
		tube.material_override = fluid
		tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pod.add_child(tube)
		# Dormant golden silhouette suspended inside the stasis fluid
		var body := MeshInstance3D.new()
		var torso := CapsuleMesh.new()
		torso.radius = 0.24
		torso.height = 1.56
		body.mesh = torso
		body.position.y = 1.88
		body.material_override = hull_mat
		pod.add_child(body)
		var crown := MeshInstance3D.new()
		var head := SphereMesh.new()
		head.radius = 0.165
		crown.mesh = head
		crown.position.y = 2.80
		crown.material_override = gold
		pod.add_child(crown)
		# Vertical energy conduit bar + floor trace back to center
		_ornament(c, at + Vector3(0, 4.9, 0), Vector3(0.24, 2.2, 0.24), iron)
		var trace := at.direction_to(center)
		var dist := at.distance_to(center)
		var strip := MeshInstance3D.new()
		var line := BoxMesh.new()
		line.size = Vector3(0.09, 0.016, maxf(0.5, dist - 1.2))
		strip.mesh = line
		strip.position = at.lerp(center, 0.5) + Vector3.UP * 0.014
		strip.rotation.y = atan2(trace.x, trace.z)
		strip.material_override = core_mat
		bank.add_child(strip)
	if not darkened:
		c._add_firelight(center + Vector3(0, 2.2, -4.6), Color("#46f2c4"), 3.6, 13.0)
	# Central power spine behind the throne-replica pod
	var spine := MeshInstance3D.new()
	var spine_box := BoxMesh.new()
	spine_box.size = Vector3(0.32, 4.8, 0.32)
	spine.mesh = spine_box
	spine.position = center + Vector3(0, 2.4, -7.25)
	spine.material_override = core_mat
	bank.add_child(spine)

static func rooftop(c: EBCastleMap) -> void:
	# A separate walkable set for the last third of the throne duel.
	var center := ARENA + Vector3.BACK
	c._floor("bell_court", center - Vector3.UP * 0.50, Vector3(20, 1, 20), M.throne_marble())
	_landing(c, center)
	for i in 4:
		var dir := Vector3.BACK.rotated(Vector3.UP, i * PI * 0.5)
		var rim := center + dir * 9.72
		c._solid_box(rim + Vector3.UP * 0.52, Vector3(20, 1.04, 0.62), M.castle_wall(), Vector3.UP * i * PI * 0.5)
		for side: float in [-1.0, 1.0]:
			var base := rim + dir.cross(Vector3.UP) * side * 5.9
			c._solid_box(base + Vector3.UP * 5.27, Vector3(1.25, 10.54, 1.25), M.castle_pillar())
			for h in [1.45, 5.0, 9.54]:
				_ornament(c, base + Vector3.UP * h, Vector3(1.43, 0.26, 1.43), M.dark_gold())
			c._spawn_prop("banner", base - dir * 0.71 + Vector3.UP * 4.7, 2.45, PI * 0.5 * i + PI)
			c._add_torch(base - dir * 0.85 + Vector3.UP * 2.4, i * PI * 0.5 + PI)
		var beam := Vector3(12.6, 0.78, 0.87) if i % 2 == 0 else Vector3(0.87, 0.78, 12.6)
		_ornament(c, rim + Vector3.UP * 10.25, beam, M.dark_wood())
		_bell(c, rim + Vector3.UP * 3.95, 1.78)
		c._add_firelight(rim - dir + Vector3.UP * 2.8, Color("#ffb269"), 4.2, 12)
