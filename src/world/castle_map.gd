class_name EBCastleMap
extends Node3D

## Connected citadel rooms for third-person exploration and duels:
##  - Entry Gate (Ancient Tree, Chest, The Well shortcut)
##  - Statue Courtyard + Balcony 1 (guarded chest)
##  - Dungeon Cells under The Well (2 encounters + hidden chest -> Elevator Hall)
##  - The Long Bridge over abyssal mist (15-ft Giant Titan)
##  - Smooth Slope-Collider Stone Staircase + Balcony 2 (guarded chest)
##  - Elevator Hall + Underground White Obelisk Infinity Blade Altar (4 sealed doors)
##  - Golden Throne Room (Polished dark marble, The Dark Knight -> The God King!)

const Fit = preload("res://src/characters/gear_fit.gd")

var interactables: Array[EBInteractable] = []
var gates: Dictionary = {}        # {gate_id: Node3D}
var enemy_rigs: Dictionary = {}   # {interact_id: EBSkinnedRig}
var _torches: Array[Dictionary] = [] # [{light: OmniLight3D, pos: Vector3, base_e: float, phase: float}]
var _flicker_clock: float = 0.0

func build_castle(prog: EBProgression) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	interactables.clear()
	gates.clear()
	enemy_rigs.clear()
	_torches.clear()

	_setup_sky_and_moonlight()
	_build_zone_entry(prog)
	_build_zone_courtyard_and_balcony1(prog)
	_build_zone_dungeon_cells(prog)
	_build_zone_long_bridge(prog)
	_build_zone_staircase_and_balcony2(prog)
	_build_zone_elevator_and_altar(prog)
	_build_zone_throne_room(prog)

func _setup_sky_and_moonlight() -> void:
	var we := WorldEnvironment.new()
	we.environment = EBMaterialsLib.build_night_citadel_environment()
	add_child(we)

	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.68, 0.78, 1.0)
	moon.light_energy = 1.25
	moon.shadow_enabled = true
	moon.shadow_bias = 0.04
	moon.directional_shadow_max_distance = 75.0
	moon.rotation_degrees = Vector3(-46.0, 28.0, 0.0)
	add_child(moon)

# ==================== ZONE 0: ENTRY GATE ====================
func _build_zone_entry(prog: EBProgression) -> void:
	var floor_m := EBMaterialsLib.stone_floor()
	var wall_m := EBMaterialsLib.castle_wall()
	var pil_m := EBMaterialsLib.castle_pillar()

	_solid_box(Vector3(0, -0.5, -5.0), Vector3(16.0, 1.0, 18.0), floor_m)
	# Perimeter parapets & gothic walls
	_solid_box(Vector3(0, 1.5, 4.4), Vector3(16.8, 3.0, 1.0), wall_m)
	_solid_box(Vector3(-8.4, 3.0, -5.0), Vector3(1.0, 6.0, 18.8), wall_m)
	_solid_box(Vector3(8.4, 3.0, -5.0), Vector3(1.0, 6.0, 18.8), wall_m)
	# Front archway flanking gate
	_solid_box(Vector3(-5.5, 3.5, -14.0), Vector3(5.2, 7.0, 1.4), wall_m)
	_solid_box(Vector3(5.5, 3.5, -14.0), Vector3(5.2, 7.0, 1.4), wall_m)
	_solid_box(Vector3(0, 6.2, -14.0), Vector3(6.2, 1.8, 1.6), pil_m)
	_add_portcullis("gate_entry", Vector3(0, 0, -14.0), 5.6, 5.2, prog)

	# Entrance tree and chest
	_build_ancient_tree(Vector3(-5.6, 0, -3.6))
	_add_torch(Vector3(-3.6, 3.0, -13.1))
	_add_torch(Vector3(3.6, 3.0, -13.1))
	_add_torch(Vector3(-7.6, 2.8, -1.0))
	_add_torch(Vector3(7.6, 2.8, -1.0))

	# The Well (classic IB1 shortcut down to Dungeon Cells!)
	_build_well(Vector3(-6.0, 0, -11.2))
	_add_portal("portal_well", "🕳 跳下枯井（地牢暗道）", Vector3(-6.0, 0.2, -11.2), Vector3(-18.0, -4.9, -12.0), "dungeon_cells")

	_add_chest("chest_entry_tree", Vector3(-4.2, 0, -4.2), 220, prog)
	_add_gold_bag("gold_entry_1", Vector3(5.2, 0, -3.2), 85, prog)
	_add_potion("pot_entry_1", Vector3(5.6, 0, -9.2), prog)
	_add_enemy("enc_entry_guard", "iron_guard", Vector3(0, 0, -10.5), 0.0, "gate_entry", prog)

# ==================== ZONE 1: STATUE COURTYARD + BALCONY 1 ====================
func _build_zone_courtyard_and_balcony1(prog: EBProgression) -> void:
	var floor_m := EBMaterialsLib.stone_floor()
	var wall_m := EBMaterialsLib.castle_wall()
	var pil_m := EBMaterialsLib.castle_pillar()

	_solid_box(Vector3(0, -0.5, -24.0), Vector3(20.0, 1.0, 20.0), floor_m)
	_solid_box(Vector3(-10.4, 3.5, -24.0), Vector3(1.0, 7.0, 20.8), wall_m)
	# Right wall with archway opening to Balcony 1 (z: -21..-27)
	_solid_box(Vector3(10.4, 3.5, -17.5), Vector3(1.0, 7.0, 7.0), wall_m)
	_solid_box(Vector3(10.4, 3.5, -30.5), Vector3(1.0, 7.0, 7.0), wall_m)
	_solid_box(Vector3(10.4, 6.2, -24.0), Vector3(1.2, 1.8, 6.6), pil_m)

	# North wall flanking Long Bridge entry
	_solid_box(Vector3(-6.8, 3.5, -34.0), Vector3(6.6, 7.0, 1.4), wall_m)
	_solid_box(Vector3(6.8, 3.5, -34.0), Vector3(6.6, 7.0, 1.4), wall_m)
	_solid_box(Vector3(0, 6.2, -34.0), Vector3(7.4, 1.8, 1.6), pil_m)
	_add_portcullis("gate_courtyard", Vector3(0, 0, -34.0), 6.8, 5.2, prog)

	# Centerpiece heroic petrified knight statue on carved stone plinth (real CC0 GLB!)
	_solid_box(Vector3(0, 0.6, -23.5), Vector3(2.8, 1.2, 2.8), pil_m)
	_spawn_prop("statue", Vector3(0, 1.2, -23.5), 1.55, 0.0)
	_spawn_prop("weapon_rack", Vector3(-8.8, 0.0, -18.5), 1.15, PI * 0.5)
	_spawn_prop("banner", Vector3(-9.7, 3.6, -24.0), 2.4, PI * 0.5)
	for px in [-6.8, 6.8]:
		for pz in [-18.5, -29.5]:
			_solid_box(Vector3(px, 3.2, pz), Vector3(1.2, 6.4, 1.2), pil_m)
	_add_torch(Vector3(-6.1, 3.2, -29.5))
	_add_torch(Vector3(6.1, 3.2, -29.5))

	# Balcony 1 (east wing treasure balcony!)
	_solid_box(Vector3(14.5, -0.5, -24.0), Vector3(9.0, 1.0, 9.0), floor_m)
	_solid_box(Vector3(19.2, 1.1, -24.0), Vector3(0.8, 2.2, 9.4), wall_m)
	_solid_box(Vector3(14.5, 1.1, -19.2), Vector3(9.4, 2.2, 0.8), wall_m)
	_solid_box(Vector3(14.5, 1.1, -28.8), Vector3(9.4, 2.2, 0.8), wall_m)
	_add_torch(Vector3(18.5, 2.4, -21.0))

	_add_gold_bag("gold_court_1", Vector3(-7.6, 0, -23.5), 140, prog)
	_add_chest("chest_court_side", Vector3(-8.2, 0, -31.0), 340, prog)
	_add_enemy("enc_balcony1", "horned_guardian", Vector3(14.8, 0, -24.0), -PI * 0.5, "", prog)
	_add_chest("chest_balcony1", Vector3(17.4, 0, -24.0), 520, prog)
	_add_enemy("enc_courtyard", "assassin", Vector3(0, 0, -31.2), 0.0, "gate_courtyard", prog)

# ==================== ZONE 1B: DUNGEON CELLS (UNDER THE WELL) ====================
func _build_zone_dungeon_cells(prog: EBProgression) -> void:
	var floor_m := EBMaterialsLib.stone_floor()
	var wall_m := EBMaterialsLib.dungeon_wall()
	var y: float = -5.0

	_solid_box(Vector3(-18.0, y - 0.5, -22.0), Vector3(10.0, 1.0, 26.0), floor_m)
	_solid_box(Vector3(-23.4, y + 2.8, -22.0), Vector3(1.0, 5.6, 26.8), wall_m)
	_solid_box(Vector3(-12.6, y + 2.8, -22.0), Vector3(1.0, 5.6, 26.8), wall_m)
	_solid_box(Vector3(-18.0, y + 2.8, -8.8), Vector3(10.8, 5.6, 1.0), wall_m)
	_solid_box(Vector3(-18.0, y + 2.8, -35.2), Vector3(10.8, 5.6, 1.0), wall_m)
	# Vaulted dungeon ceiling
	_solid_box(Vector3(-18.0, y + 5.6, -22.0), Vector3(11.6, 0.8, 26.8), wall_m)
	_add_torch(Vector3(-22.5, y + 2.6, -15.0))
	_add_torch(Vector3(-13.5, y + 2.6, -25.0))

	_add_gold_bag("gold_dungeon_1", Vector3(-21.2, y, -14.0), 210, prog)
	_add_enemy("enc_dungeon_1", "iron_golem", Vector3(-18.0, y, -18.5), 0.0, "", prog)
	_add_enemy("enc_dungeon_2", "skeleton_knight", Vector3(-18.0, y, -28.0), 0.0, "", prog)
	_add_chest("chest_dungeon_cell", Vector3(-21.4, y, -31.0), 680, prog)
	_add_portal("portal_dungeon_up", "🚪 地牢石梯（直通升降梯大厅）", Vector3(-18.0, y + 0.2, -33.2), Vector3(-6.2, 4.6, -71.0), "elevator_room")

# ==================== ZONE 2: THE LONG BRIDGE ====================
func _build_zone_long_bridge(prog: EBProgression) -> void:
	var floor_m := EBMaterialsLib.stone_floor()
	var wall_m := EBMaterialsLib.castle_wall()

	_solid_box(Vector3(0, -0.5, -43.0), Vector3(7.6, 1.0, 18.0), floor_m)
	# Low gothic stone parapets overlooking abyssal night mist
	_solid_box(Vector3(-4.1, 0.9, -43.0), Vector3(0.7, 1.8, 18.0), wall_m)
	_solid_box(Vector3(4.1, 0.9, -43.0), Vector3(0.7, 1.8, 18.0), wall_m)
	for bz in [-37.0, -43.0, -49.0]:
		_add_torch(Vector3(-3.6, 2.2, bz))
		_add_torch(Vector3(3.6, 2.2, bz))
	_add_portcullis("gate_bridge", Vector3(0, 0, -51.8), 7.2, 5.2, prog)

	_add_gold_bag("gold_bridge_1", Vector3(-2.6, 0, -39.0), 190, prog)
	_add_potion("pot_bridge_1", Vector3(2.7, 0, -48.5), prog)
	_add_enemy("enc_bridge_titan", "feral_troll", Vector3(0, 0, -45.0), 0.0, "gate_bridge", prog)

# ==================== ZONE 3: SMOOTH SLOPE STAIRCASE + BALCONY 2 ====================
func _build_zone_staircase_and_balcony2(prog: EBProgression) -> void:
	var floor_m := EBMaterialsLib.stone_floor()
	var wall_m := EBMaterialsLib.castle_wall()

	# Smooth sloped ramp from (z=-52, y=0) to (z=-68, y=+4.5) so CharacterBody3D never snags!
	var ramp_len: float = sqrt(16.0 * 16.0 + 4.5 * 4.5)
	var pitch_rad: float = atan2(4.5, 16.0)
	_solid_box(Vector3(0, 2.25 - 0.5, -60.0), Vector3(8.8, 1.0, ramp_len + 0.6), floor_m, Vector3(pitch_rad, 0, 0))
	_solid_box(Vector3(-4.8, 4.2, -60.0), Vector3(0.9, 8.4, 16.8), wall_m)
	# East wall with opening to Balcony 2 (z: -57..-63)
	_solid_box(Vector3(4.8, 4.2, -54.5), Vector3(0.9, 8.4, 5.2), wall_m)
	_solid_box(Vector3(4.8, 4.2, -65.5), Vector3(0.9, 8.4, 5.2), wall_m)

	# Balcony 2 (high overlook guarded by Inferno Paladin!)
	var b2_y: float = 2.25
	_solid_box(Vector3(9.6, b2_y - 0.5, -60.0), Vector3(9.4, 1.0, 8.6), floor_m)
	_solid_box(Vector3(14.5, b2_y + 1.0, -60.0), Vector3(0.8, 2.0, 9.0), wall_m)
	_solid_box(Vector3(9.6, b2_y + 1.0, -55.4), Vector3(9.4, 2.0, 0.8), wall_m)
	_solid_box(Vector3(9.6, b2_y + 1.0, -64.6), Vector3(9.4, 2.0, 0.8), wall_m)
	_add_torch(Vector3(13.6, b2_y + 2.2, -60.0))

	_add_enemy("enc_balcony2", "inferno_paladin", Vector3(9.6, b2_y, -60.0), -PI * 0.5, "", prog)
	_add_chest("chest_balcony2", Vector3(12.6, b2_y, -60.0), 950, prog)
	_add_gold_bag("gold_stairs_1", Vector3(-3.2, 2.25, -60.0), 260, prog)

# ==================== ZONE 4: ELEVATOR HALL + UNDERGROUND ALTAR ====================
func _build_zone_elevator_and_altar(prog: EBProgression) -> void:
	var floor_m := EBMaterialsLib.stone_floor()
	var wall_m := EBMaterialsLib.castle_wall()
	var y: float = 4.5

	_solid_box(Vector3(0, y - 0.5, -76.0), Vector3(18.0, 1.0, 16.0), floor_m)
	_solid_box(Vector3(-9.4, y + 3.5, -76.0), Vector3(1.0, 7.0, 16.8), wall_m)
	_solid_box(Vector3(9.4, y + 3.5, -76.0), Vector3(1.0, 7.0, 16.8), wall_m)
	_solid_box(Vector3(0, y + 3.5, -84.4), Vector3(18.8, 7.0, 1.0), wall_m)
	_add_torch(Vector3(-8.4, y + 3.0, -72.0))
	_add_torch(Vector3(8.4, y + 3.0, -72.0))
	_add_torch(Vector3(-3.8, y + 3.0, -83.4))
	_add_torch(Vector3(3.8, y + 3.0, -83.4))

	# Circular Lift Platform to Golden Throne Room
	var lift := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.6
	cm.bottom_radius = 2.8
	cm.height = 0.28
	lift.mesh = cm
	lift.material_override = EBMaterialsLib.dark_gold()
	lift.position = Vector3(0, y + 0.14, -81.2)
	add_child(lift)

	_add_enemy("enc_elevator_golem", "iron_golem", Vector3(0, y, -74.5), 0.0, "gate_elevator", prog)
	_add_portcullis("gate_elevator", Vector3(0, y, -78.2), 6.4, 5.2, prog)
	_add_chest("chest_elevator", Vector3(6.8, y, -80.5), 1200, prog)
	_add_portal("portal_elevator_up", "🛗 乘升降梯前往黄金王座厅", Vector3(0, y + 0.3, -81.2), Vector3(0, 12.1, -89.0), "throne_room")
	_add_portal("portal_to_altar", "🗡 下楼前往无尽之剑封印祭坛", Vector3(-6.8, y + 0.2, -80.5), Vector3(-21.0, -4.9, -68.0), "altar_room")

	# Underground White Obelisk Infinity Blade Altar (4 sealed Deathless doors!)
	var ay: float = -5.0
	_solid_box(Vector3(-21.0, ay - 0.5, -74.0), Vector3(16.0, 1.0, 16.0), EBMaterialsLib.throne_marble())
	_solid_box(Vector3(-29.4, ay + 3.2, -74.0), Vector3(1.0, 6.4, 16.8), EBMaterialsLib.dungeon_wall())
	_solid_box(Vector3(-12.6, ay + 3.2, -74.0), Vector3(1.0, 6.4, 16.8), EBMaterialsLib.dungeon_wall())
	_solid_box(Vector3(-21.0, ay + 3.2, -65.6), Vector3(16.8, 6.4, 1.0), EBMaterialsLib.dungeon_wall())
	_solid_box(Vector3(-21.0, ay + 3.2, -82.4), Vector3(16.8, 6.4, 1.0), EBMaterialsLib.dungeon_wall())

	# Iconic White Obelisk + Real CC0 Cursed Altar Pedestal in center!
	_spawn_prop("altar", Vector3(-21.0, ay, -74.0), 1.45, 0.0)
	_solid_box(Vector3(-21.0, ay + 1.8, -74.0), Vector3(0.65, 2.0, 0.65), EBMaterialsLib.altar_marble())
	_add_torch(Vector3(-26.5, ay + 2.8, -74.0))
	_add_torch(Vector3(-15.5, ay + 2.8, -74.0))
	_add_altar_interactable(Vector3(-21.0, ay + 0.2, -74.0))
	_add_portal("portal_altar_up", "🚪 返回升降梯大厅", Vector3(-21.0, ay + 0.2, -67.5), Vector3(-5.0, y + 0.1, -79.5), "elevator_room")

# ==================== ZONE 5: THE GOLDEN THRONE ROOM ====================
func _build_zone_throne_room(prog: EBProgression) -> void:
	var marb := EBMaterialsLib.throne_marble()
	var wall_m := EBMaterialsLib.castle_wall()
	var gold_m := EBMaterialsLib.dark_gold()
	var banner_m := EBMaterialsLib.cloth_banner(Color(0.46, 0.06, 0.10))
	var y: float = 12.0

	_solid_box(Vector3(0, y - 0.5, -103.0), Vector3(22.0, 1.0, 34.0), marb)
	# Grand crimson carpet runner down the center!
	_solid_box(Vector3(0, y + 0.015, -101.0), Vector3(4.2, 0.03, 28.0), banner_m)
	# Perimeter grand walls
	_solid_box(Vector3(-11.4, y + 5.0, -103.0), Vector3(1.0, 10.0, 34.8), wall_m)
	_solid_box(Vector3(11.4, y + 5.0, -103.0), Vector3(1.0, 10.0, 34.8), wall_m)
	_solid_box(Vector3(0, y + 5.0, -85.6), Vector3(22.8, 10.0, 1.0), wall_m)
	_solid_box(Vector3(0, y + 5.0, -120.4), Vector3(22.8, 10.0, 1.0), wall_m)

	# Towering golden-trimmed pillars + crimson royal banners
	for pz in [-92.0, -99.0, -106.0, -113.0]:
		for sx in [-8.2, 8.2]:
			_solid_box(Vector3(sx, y + 4.5, pz), Vector3(1.5, 9.0, 1.5), wall_m)
			_solid_box(Vector3(sx, y + 0.6, pz), Vector3(1.9, 1.2, 1.9), gold_m)
			_solid_box(Vector3(sx * 0.9, y + 5.2, pz), Vector3(0.08, 4.4, 1.2), banner_m)
		_add_torch(Vector3(-7.2, y + 3.4, pz))
		_add_torch(Vector3(7.2, y + 3.4, pz))

	# Raised Golden Throne Dais
	_solid_box(Vector3(0, y + 0.3, -114.5), Vector3(10.0, 0.6, 8.0), marb)
	# Smooth step slope up to throne dais
	_solid_box(Vector3(0, y + 0.12, -109.6), Vector3(6.4, 0.35, 2.2), gold_m, Vector3(0.24, 0, 0))
	# Sculpted Imperial Golden Throne on Dais (real CC0 GLB + royal lion banners!)
	_spawn_prop("throne", Vector3(0, y + 0.6, -116.5), 2.15, 0.0, Color(1.0, 0.84, 0.42))
	_spawn_prop("banner", Vector3(-4.2, y + 3.6, -119.5), 2.6, 0.0)
	_spawn_prop("banner", Vector3(4.2, y + 3.6, -119.5), 2.6, 0.0)
	_add_torch(Vector3(-3.8, y + 2.4, -115.5))
	_add_torch(Vector3(3.8, y + 2.4, -115.5))

	_add_enemy("enc_dark_knight", "the_dark_knight", Vector3(0, y, -97.5), 0.0, "gate_throne_inner", prog)
	_add_portcullis("gate_throne_inner", Vector3(0, y, -101.8), 7.6, 6.0, prog)
	_add_chest("chest_throne", Vector3(6.4, y, -104.5), 2500, prog)
	_add_potion("pot_throne", Vector3(-6.4, y, -104.5), prog)
	_add_enemy("enc_god_king", "the_god_king", Vector3(0, y + 0.6, -113.2), 0.0, "", prog)

# ==================== HELPERS ====================
func _solid_box(pos: Vector3, sz: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation = rot
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = sz
	col.shape = shape
	body.add_child(col)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)
	add_child(body)
	return body

func _add_portcullis(gate_id: String, pos: Vector3, width: float, height: float, prog: EBProgression) -> void:
	var defeated: Array = prog.castle_state.get("defeated_rooms", [])
	var gate_root := StaticBody3D.new()
	gate_root.position = pos
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, height, 0.5)
	col.shape = shape
	col.position = Vector3(0, height * 0.5, 0)
	gate_root.add_child(col)

	var iron := EBMaterialsLib.forged_iron()
	var bars: int = maxi(4, int(width / 0.85))
	for i in range(bars):
		var x: float = -width * 0.45 + float(i) * (width * 0.9 / float(bars - 1))
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.07
		cm.bottom_radius = 0.07
		cm.height = height
		mi.mesh = cm
		mi.material_override = iron
		mi.position = Vector3(x, height * 0.5, 0)
		gate_root.add_child(mi)
	# Crossbars
	for hy in [height * 0.25, height * 0.65]:
		var cb := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(width, 0.16, 0.16)
		cb.mesh = bm
		cb.material_override = iron
		cb.position = Vector3(0, hy, 0)
		gate_root.add_child(cb)

	add_child(gate_root)
	gates[gate_id] = gate_root
	if defeated.has(gate_id):
		open_gate(gate_id, true)

func open_gate(gate_id: String, instant: bool = false) -> void:
	if not gates.has(gate_id):
		return
	var g: Node3D = gates[gate_id]
	if instant:
		g.position.y += 5.4
		g.visible = false
		var col := g.get_child(0) as CollisionShape3D
		if col != null:
			col.disabled = true
		return
	var col := g.get_child(0) as CollisionShape3D
	if col != null:
		col.disabled = true
	var tw := create_tween()
	tw.tween_property(g, "position:y", g.position.y + 5.4, 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

static var _tree_mesh: ArrayMesh

func _build_ancient_tree(pos: Vector3) -> void:
	var tree := MeshInstance3D.new()
	if not _tree_mesh:
		# Sweep the grain along the curved trunk, roots and forks. All branches
		# share one surface, including when a save slot rebuilds the castle.
		var bark := EBMaterialsLib.dark_wood().duplicate() as StandardMaterial3D
		bark.uv1_triplanar = false
		bark.uv1_scale = Vector3.ONE
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_material(bark)
		var next := _limb(tool, 0, [Vector3(0, -0.15, 0), Vector3(0, 0.44, 0), Vector3(-0.16, 1.32, 0.05),
			Vector3(0.12, 2.19, -0.11), Vector3(0.06, 2.98, 0.06), Vector3(-0.4, 4.08, 0.16),
			Vector3(-0.27, 5.1, 0.11), Vector3(-0.7, 5.85, 0)], [1.03, 0.7, 0.57, 0.54, 0.44, 0.31, 0.16, 0.01])
		for i in 7:
			var a := i * 2.4 + 0.4
			var out := Vector3(cos(a), 0, sin(a))
			var bend := Vector3.UP.cross(out) * 0.28
			next = _limb(tool, next, [Vector3.UP * 0.95, out * 0.7 + Vector3.UP * 0.3,
				out * 1.1 + bend, out * 1.66 - Vector3.UP * 0.10], [0.37, 0.28, 0.16, 0.01])
			var base := Vector3(0, 2.38 + i * 0.26, 0)
			var fork := base + out * 1.24 + Vector3.UP * 0.96
			next = _limb(tool, next, [base, base + out * 0.64 + Vector3.UP * 0.73 + bend, fork,
				fork + out * 0.7 + Vector3.UP * 0.83, fork + out * 1.2 + Vector3.UP * 1.09 - bend],
				[0.26, 0.20, 0.13, 0.07, 0.008])
			next = _limb(tool, next, [fork, fork + Vector3.UP * 0.8 - bend, fork + Vector3.UP * 1.4 + out * 0.4],
				[0.10, 0.055, 0.008])
		tool.generate_normals()
		tool.generate_tangents()
		_tree_mesh = tool.commit()
	tree.mesh = _tree_mesh
	tree.position = pos
	add_child(tree)
	_prop_collision(tree, Vector3(1.1, 2.4, 1.1))

func _limb(tool: SurfaceTool, start: int, path: Array, radii: Array) -> int:
	const SIDES := 16
	var x := Vector3.FORWARD
	var along := 0.0
	for k in path.size():
		var axis: Vector3 = (path[mini(k + 1, path.size()-1)] - path[maxi(0, k-1)]).normalized()
		x = x.slide(axis).normalized()
		var z := x.cross(axis)
		if k > 0:
			along += path[k].distance_to(path[k-1])
		for i in SIDES + 1:
			var a := TAU * i / SIDES + k * 0.14
			var radius: float = radii[k] * (1.0 + 0.14 * cos(5 * a - k * 0.4) + 0.07 * sin(7 * a))
			tool.set_uv(Vector2(along * 0.3, i / float(SIDES)))
			tool.add_vertex(path[k] + (x * cos(a) + z * sin(a)) * radius)
			if k > 0 and i > 0:
				var b := start + k * (SIDES + 1) + i
				var c := b - SIDES - 1
				for idx in [c-1, c, b-1, c, b, b-1]:
					tool.add_index(idx)
	return start + path.size() * (SIDES + 1)

static var _prop_cache: Dictionary = {}

func _spawn_prop(key: String, pos: Vector3, sc: float = 1.0, yaw: float = 0.0, tint: Color = Color.WHITE) -> Node3D:
	var path: String = EBAssetRegistry.PROPS.get(key, "")
	if path.is_empty() or not ResourceLoader.exists(path):
		push_error("Missing castle prop: " + key)
		return null
	var ps: PackedScene = _prop_cache.get(path, null)
	if ps == null:
		ps = load(path) as PackedScene
		_prop_cache[path] = ps
	if ps == null:
		push_error("Could not load " + path)
		return null
	var inst := ps.instantiate() as Node3D
	inst.position = pos
	inst.rotation.y = yaw
	inst.scale = Vector3.ONE * sc
	if tint != Color.WHITE:
		_tint_prop(inst, tint)
	add_child(inst)
	# Replacing blockouts with art must not make the player able to stand
	# inside the throne, the well, or the rack. Pickups remain walkable.
	match key:
		"well": _prop_collision(inst, Vector3(1.65, 0.98, 1.65))
		"throne": _prop_collision(inst, Vector3(0.90, 1.05, 0.83))
		"altar": _prop_collision(inst, Vector3(1.04, 0.9, 0.96))
		"weapon_rack": _prop_collision(inst, Vector3(1.38, 1.5, 0.55))
	return inst

func _prop_collision(inst: Node3D, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = inst.position
	body.rotation = inst.rotation
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size * inst.scale
	collision.shape = shape
	collision.position.y = shape.size.y * 0.5
	body.add_child(collision)
	add_child(body)

func _tint_prop(n: Node, tint: Color) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh:
			for i in range(mi.mesh.get_surface_count()):
				var m := Fit.instance_material(mi, i)
				if m:
					m.albedo_color = tint
	for c in n.get_children():
		_tint_prop(c, tint)

func _build_well(pos: Vector3) -> void:
	_spawn_prop("well", pos, 1.05, 0.3)

func _add_torch(pos: Vector3) -> void:
	_spawn_prop("wall_torch", pos + Vector3(0, -0.15, 0), 0.38, 0.0)

	var flame := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.14
	fm.height = 0.30
	flame.mesh = fm
	flame.material_override = EBMaterialsLib.emissive_mat(Color(1.0, 0.56, 0.18), 4.2)
	flame.position = pos + Vector3(0, 0.28, 0)
	add_child(flame)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.25)
	light.light_energy = 2.6
	light.omni_range = 11.5
	light.shadow_enabled = false
	light.position = pos + Vector3(0, 0.42, 0)
	add_child(light)
	_torches.append({"light": light, "pos": pos, "base_e": 2.6, "phase": randf() * TAU})

func _add_enemy(id: String, enemy_id: String, pos: Vector3, yaw: float, unlocks_gate: String, prog: EBProgression) -> void:
	var defeated: Array = prog.castle_state.get("defeated_rooms", [])
	var def: Dictionary = EBEnemyCatalog.build_enemy(enemy_id, prog.bloodline, prog.god_king_kills, prog.level)
	var rig := EBSkinnedRig.new()
	rig.apply_enemy_style(def)
	rig.position = pos
	rig.rotation.y = yaw
	add_child(rig)
	enemy_rigs[id] = rig

	var it := EBInteractable.new()
	it.interact_id = id
	it.kind = EBInteractable.Kind.ENEMY
	it.label_zh = "⚔️ 决斗 · %s Lv.%d" % [def["name_zh"], def["level"]]
	it.interact_radius = 4.2
	it.guide_radius = 22.0
	it.marker_offset = Vector3(0, rig.rig_height * 0.72, 0)
	it.position = pos
	it.visual_node = rig
	it.payload = {"enemy_id": enemy_id, "enemy_def": def, "unlocks_gate": unlocks_gate}
	if defeated.has(id):
		it.mark_consumed()
		if not unlocks_gate.is_empty():
			open_gate(unlocks_gate, true)
	add_child(it)
	interactables.append(it)

func _add_chest(id: String, pos: Vector3, base_gold: int, prog: EBProgression) -> void:
	var opened: Array = prog.castle_state.get("opened_chests", [])
	var prop := _spawn_prop("chest", pos, 1.55, 0.4)

	var it := EBInteractable.new()
	it.interact_id = id
	it.kind = EBInteractable.Kind.CHEST
	it.label_zh = "📦 开启宝箱"
	it.interact_radius = 3.0
	it.marker_offset = Vector3(0, 0.95, 0)
	it.position = pos
	it.visual_node = prop
	it.payload = {"gold": base_gold}
	if opened.has(id):
		it.mark_consumed()
	add_child(it)
	interactables.append(it)

func _add_gold_bag(id: String, pos: Vector3, amount: int, prog: EBProgression) -> void:
	var picked: Array = prog.castle_state.get("picked_loot", [])
	var prop := _spawn_prop("gold_pile", pos, 5.5, randf() * TAU)

	var it := EBInteractable.new()
	it.interact_id = id
	it.kind = EBInteractable.Kind.GOLD_BAG
	it.label_zh = "💰 拾取金币"
	it.interact_radius = 2.8
	it.marker_offset = Vector3(0, 0.72, 0)
	it.position = pos
	it.visual_node = prop
	it.payload = {"gold": amount}
	if picked.has(id):
		it.mark_consumed()
	add_child(it)
	interactables.append(it)

func _add_potion(id: String, pos: Vector3, prog: EBProgression) -> void:
	var picked: Array = prog.castle_state.get("picked_loot", [])
	var prop := _spawn_prop("potion", pos, 2.2, 0.0, Color(1.0, 0.35, 0.40))

	var it := EBInteractable.new()
	it.interact_id = id
	it.kind = EBInteractable.Kind.POTION
	it.label_zh = "🧪 拾取生命药水"
	it.interact_radius = 2.8
	it.marker_offset = Vector3(0, 0.72, 0)
	it.position = pos
	it.visual_node = prop
	it.payload = {"potions": 1}
	if picked.has(id):
		it.mark_consumed()
	add_child(it)
	interactables.append(it)

func _add_portal(id: String, label: String, pos: Vector3, dest: Vector3, dest_room: String) -> void:
	var it := EBInteractable.new()
	it.interact_id = id
	it.kind = EBInteractable.Kind.PORTAL
	it.label_zh = label
	it.interact_radius = 3.2
	it.marker_offset = Vector3(0, 1.15, 0)
	it.position = pos
	it.payload = {"dest": dest, "room": dest_room}
	add_child(it)
	interactables.append(it)

func _add_altar_interactable(pos: Vector3) -> void:
	var it := EBInteractable.new()
	it.interact_id = "altar_endless_blade"
	it.kind = EBInteractable.Kind.ALTAR
	it.label_zh = "🗡 插入永劫之刃（解锁三神王地牢）"
	it.interact_radius = 3.5
	it.marker_offset = Vector3(0, 2.3, 0)
	it.position = pos
	add_child(it)
	interactables.append(it)

## Zone-culled torch flickering (only active lights within 26m -> rock-solid 60fps on Android!).
func step_torches(dt: float, player_pos: Vector3) -> void:
	_flicker_clock += dt
	for t in _torches:
		var light: OmniLight3D = t["light"]
		var dist_sq: float = player_pos.distance_squared_to(t["pos"])
		if dist_sq > 26.0 * 26.0:
			light.visible = false
		else:
			light.visible = true
			light.light_energy = float(t["base_e"]) + sin(_flicker_clock * 7.5 + float(t["phase"])) * 0.35
