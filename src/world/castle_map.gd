class_name EBCastleMap
extends Node3D

## Bridge, upper walk, cells and watercourse meet in the elevator hall.

const Fit = preload("res://src/characters/gear_fit.gd")
const Dressing = preload("res://src/world/castle_dressing.gd")
const Wings := preload("res://src/world/castle_wings.gd")
const Landmarks := preload("res://src/world/citadel_landmarks.gd")
const Relics := preload("res://src/world/ash_relics.gd")

const CHECKPOINTS := {
	"entry_gate": Vector3(0, 0.1, 1.8),
	"courtyard": Vector3(0, 0.1, -17.5),
	"balcony1": Vector3(11.6, 0.1, -24.0),
	"dungeon_cells": Vector3(-18.0, -4.9, -12.0),
	"long_bridge": Vector3(0, 0.1, -37.0),
	"staircase": Vector3(0, 2.35, -60.0),
	"balcony2": Vector3(6.4, 2.35, -60.0),
	"elevator_room": Vector3(-6.2, 4.6, -71.0),
	"altar_room": Vector3(-21.0, -4.9, -70.9),
	"throne_room": Vector3(0, 12.1, -89.0),
	"bell_walk": Vector3(14, 0.1, -30.2),
	"bell_stairs": Vector3(12.5, 2.35, -46),
	"cistern": Vector3(-26.0, -4.9, -21.0),
	"choir": Vector3(-21, -4.9, -84.3),
}

var interactables: Array[EBInteractable] = []
var gates: Dictionary = {}        # {gate_id: Node3D}
var enemy_rigs: Dictionary = {}   # {interact_id: EBSkinnedRig}
var keepsake: Relics
var _cleared: Dictionary = {}     # Defeated encounters and opened gates for this build only.
var _torches: Array[Dictionary] = [] # [{light: OmniLight3D, pos: Vector3, base_e: float, phase: float}]
var _flicker_clock: float = 0.0
var _profile: EBProgression
var _level := 0

func build_castle(prog: EBProgression) -> void:
	_profile = prog
	_level = prog.level
	for c in get_children():
		remove_child(c)
		c.queue_free()
	interactables.clear()
	gates.clear()
	enemy_rigs.clear()
	keepsake = null
	_cleared.clear()
	_torches.clear()

	_setup_sky_and_moonlight()
	_build_zone_entry(prog)
	_build_zone_courtyard_and_balcony1(prog)
	_build_zone_dungeon_cells(prog)
	_build_zone_long_bridge(prog)
	_build_zone_staircase_and_balcony2(prog)
	_build_zone_elevator_and_altar(prog)
	_build_zone_throne_room(prog)
	Wings.belfry(self, prog)
	Wings.cistern(self, prog)
	Wings.depths(self, prog)
	Wings.rooftop(self)
	Landmarks.build(self, prog)
	sync_locks()

## A level gained in camp or at the last victory should affect every
## upcoming fight immediately. Never reroll a resistance or a watch.
func refresh_vitality() -> void:
	if not _profile or _level == _profile.level:
		return
	_level = _profile.level
	for point in interactables:
		if point.kind == EBInteractable.Kind.ENEMY and not point.consumed:
			EBEnemyCatalog.match_vitality(point.payload.enemy_def, _level)

func _dungeon_clear() -> bool:
	return _cleared.has("enc_dungeon_1") and _cleared.has("enc_dungeon_2")

## A saved room is a request, not proof that the route to it was cleared.
func checkpoint_position(room: String = "entry_gate") -> Vector3:
	var entry := _cleared.has("gate_entry")
	var court := _cleared.has("gate_courtyard")
	var bridge := _cleared.has("gate_bridge")
	var well := _dungeon_clear()
	var bell := entry and _cleared.has("gate_gallery") and _cleared.has("gate_chime")
	var hall := (entry and court and bridge) or well or (bell and _cleared.has("gate_belfry")) \
		or _cleared.has("enc_cistern")
	if room.begins_with("vault_"):
		var key := room.trim_prefix("vault_")
		if Wings.VAULTS.has(key) and hall and _cleared.has("gate_elevator") and _cleared.has("seal_" + key):
			return Vector3(Wings.VAULTS[key][1], -4.9, -101)
		return CHECKPOINTS.entry_gate
	var reachable := false
	match room:
		"entry_gate", "dungeon_cells", "cistern":
			reachable = true
		"bell_walk":
			reachable = entry and _cleared.has("gate_gallery")
		"bell_stairs":
			reachable = bell
		"courtyard", "balcony1":
			reachable = entry or (hall and bridge and court)
		"long_bridge":
			reachable = (entry and court) or (hall and bridge)
		"staircase", "balcony2", "elevator_room":
			reachable = hall # The stairs are accessible in reverse from the well exit.
		"altar_room", "throne_room", "choir":
			reachable = hall and _cleared.has("gate_elevator")
	return CHECKPOINTS[room] if reachable else CHECKPOINTS.entry_gate

## Tag the actual walkable surfaces, including slopes. Never accept the top of
## a wall, scenery, a closed gate or a floor several metres above/below us.
func room_at(pos: Vector3) -> String:
	if not pos.is_finite() or not is_inside_tree():
		return ""
	var ray := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.25, pos + Vector3.DOWN * 0.5, EBInteractable.WORLD_MASK)
	ray.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y < 0.65:
		return ""
	return hit.collider.get_meta(&"room", "")

func sync_locks() -> void:
	# Some saves only record the guard. Wait until *all* gates exist before
	# restoring them, and don't restart a gate already rising after a duel.
	for it in interactables:
		if it.kind == EBInteractable.Kind.ENEMY and it.consumed:
			_cleared[it.interact_id] = true
			open_gate(it.payload["unlocks_gate"], true)

	if _profile and _profile.castle_state.altar_unlocked:
		for key: String in Wings.VAULTS:
			if key != "zero_mech" or _profile.all_deathless_defeated():
				open_gate("seal_" + key, true)
	for it in interactables:
		var reason := ""
		match it.interact_id:
			"portal_postern":
				if not _cleared.has("enc_sluice"):
					reason = "击败水闸守卫，打开返城矿道"
			"chest_bell":
				if not _cleared.has("enc_bell_high"):
					reason = "先击败钟楼守卫"
			"chest_cistern", "portal_waterlift", "portal_waterlift_back":
				if not _cleared.has("enc_cistern"):
					reason = "从井底西渠开启水闸"
			"chest_choir":
				if not _cleared.has("enc_choir"):
					reason = "先击败前庭守卫"
			"altar_endless_blade":
				it.label_zh = "查看封印" if _profile.castle_state.altar_unlocked else "调查封印祭坛"
			"chest_balcony1":
				if not _cleared.has("enc_balcony1"):
					reason = "先击败庭院阳台守卫"
			"chest_balcony2":
				if not _cleared.has("enc_balcony2"):
					reason = "先击败石梯阳台守卫"
			"chest_dungeon_cell", "portal_dungeon_up":
				if not _dungeon_clear():
					reason = "先击败两名地牢守卫"
			"portal_elevator_up", "portal_to_altar", "chest_elevator":
				if not _cleared.has("gate_elevator"):
					reason = "先击败大厅守卫"
			"chest_throne", "pot_throne", "enc_god_king":
				if not _cleared.has("gate_throne_inner"):
					reason = "先击败王座厅守卫"
			_:
				if not it.interact_id.begins_with("enc_deep_"):
					continue
				if not _cleared.has("seal_" + str(it.payload.enemy_id)):
					reason = "先解除三道封印" if _profile.castle_state.altar_unlocked else "在祭坛唤醒永劫之刃"
		it.locked = not it.consumed and not reason.is_empty()
		if it.locked:
			it.payload["locked_reason"] = reason
		else:
			it.payload.erase("locked_reason")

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

	_floor("entry_gate", Vector3(0, -0.5, -5.0), Vector3(16.0, 1.0, 18.0), floor_m)
	# Open-air crenelated parapets overlooking the moonlit river & mountain cliffs
	_solid_box(Vector3(0, 0.72, 4.4), Vector3(16.8, 1.44, 1.0), wall_m)
	_solid_box(Vector3(-8.4, 0.72, -5.0), Vector3(1.0, 1.44, 18.8), wall_m)
	_solid_box(Vector3(8.4, 0.72, -5.0), Vector3(1.0, 1.44, 18.8), wall_m)
	# The courtyard is wider than the entry; close its two rear corners too.
	_flanks(Vector3(0, 0, -14.0), 2.8, 10.4, 7.0, wall_m, 1.4)
	_solid_box(Vector3(0, 6.2, -14.0), Vector3(6.2, 1.8, 1.6), pil_m)
	_add_portcullis("gate_entry", Vector3(0, 0, -14.0), 5.6, 5.2, prog)

	# Recess the back of each frame into the gatehouse. A little moonlight
	# through the coloured panes separates them from the orange torch pools.
	for x in [-5.6, 5.6]:
		var window := _spawn_prop("gothic_window", Vector3(x, 2.4, -13.12), 1.85)
		Fit.finish(window, Color(0.58, 0.73, 0.92), Color(0.37, 0.65, 1.0), 0.65)

	# Entrance tree and chest
	_build_ancient_tree(Vector3(-5.6, 0, -3.6))
	# Ancestral bloodline tablet rebuilt from the slot; no new loot or collision.
	if prog.bloodline > 1 and (prog.gatekeeper_known or prog.god_king_kills > 0 or prog.return_seen):
		keepsake = Relics.new()
		add_child(keepsake)
		keepsake.build("memorial", prog.slot_name, prog.bloodline)
		keepsake.wind(0.0)
	_add_torch(Vector3(-3.6, 3.0, -13.1))
	_add_torch(Vector3(3.6, 3.0, -13.1))
	_add_torch(Vector3(-7.6, 2.8, -1.0), PI / 2)
	_add_torch(Vector3(7.6, 2.8, -1.0), -PI / 2)

	# The well is available before the first duel.
	_build_well(Vector3(-6.0, 0, -11.2))
	_add_portal("portal_well", "下井前往地牢 · 单程", Vector3(-6.0, 0.2, -11.2), CHECKPOINTS.dungeon_cells, "dungeon_cells")

	_add_chest("chest_entry_tree", Vector3(-4.2, 0, -4.2), 220, prog)
	_add_gold_bag("gold_entry_1", Vector3(5.2, 0, -3.2), 85, prog)
	_add_potion("pot_entry_1", Vector3(5.6, 0, -9.2), prog)
	_add_enemy("enc_entry_guard", "iron_guard", "城门", Vector3(0, 0, -10.5), 0.0, "gate_entry", prog)

# ==================== ZONE 1: STATUE COURTYARD + BALCONY 1 ====================
func _build_zone_courtyard_and_balcony1(prog: EBProgression) -> void:
	var floor_m := EBMaterialsLib.stone_floor()
	var wall_m := EBMaterialsLib.castle_wall()
	var pil_m := EBMaterialsLib.castle_pillar()

	_floor("courtyard", Vector3(0, -0.5, -24.0), Vector3(20.0, 1.0, 20.0), floor_m)
	_solid_box(Vector3(-10.4, 3.5, -24.0), Vector3(1.0, 7.0, 20.8), wall_m)
	# Right wall with archway opening to Balcony 1 (z: -21..-27)
	_solid_box(Vector3(10.4, 3.5, -17.5), Vector3(1.0, 7.0, 7.0), wall_m)
	_solid_box(Vector3(10.4, 3.5, -30.5), Vector3(1.0, 7.0, 7.0), wall_m)
	_solid_box(Vector3(10.4, 6.2, -24.0), Vector3(1.2, 1.8, 6.6), pil_m)

	# North wall flanking Long Bridge entry
	_flanks(Vector3(0, 0, -34.0), 3.4, 10.4, 7.0, wall_m, 1.4)
	_solid_box(Vector3(0, 6.2, -34.0), Vector3(7.4, 1.8, 1.6), pil_m)
	_add_portcullis("gate_courtyard", Vector3(0, 0, -34.0), 6.8, 5.2, prog)

	# Centerpiece heroic petrified knight statue on carved stone plinth (real CC0 GLB!)
	_solid_box(Vector3(0, 0.6, -23.5), Vector3(2.8, 1.2, 2.8), pil_m)
	_spawn_prop("statue", Vector3(0, 1.2, -23.5), 1.55, 0.0)
	_spawn_prop("weapon_rack", Vector3(-8.8, 0.0, -18.5), 1.15, PI * 0.5)
	_spawn_prop("banner", Vector3(-9.7, 3.6, -24.0), 2.4, PI * 0.5)
	for x in [-5.8, 5.8]:
		_spawn_prop("banner", Vector3(x, 2.15, -33.23), 2.8, 0.0, Color(0.68, 0.74, 0.85))
	for px in [-6.8, 6.8]:
		for pz in [-18.5, -29.5]:
			_solid_box(Vector3(px, 3.2, pz), Vector3(1.2, 6.4, 1.2), pil_m)
	_add_torch(Vector3(-6.1, 3.2, -29.5), PI / 2)
	_add_torch(Vector3(6.1, 3.2, -29.5), -PI / 2)

	# Balcony 1 (east wing treasure balcony!)
	_floor("balcony1", Vector3(14.5, -0.5, -24.0), Vector3(9.0, 1.0, 9.0), floor_m)
	_solid_box(Vector3(19.2, 1.1, -24.0), Vector3(0.8, 2.2, 9.4), wall_m)
	_solid_box(Vector3(14.5, 1.1, -19.2), Vector3(9.4, 2.2, 0.8), wall_m)
	var posts: Array[Vector3] = []
	for i in 5:
		posts.append(Vector3(19.2, 2.2, -21.0 - i * 1.6))
		posts.append(Vector3(11.1 + i * 1.8, 2.2, -19.2))
	_parapet_posts(posts, 0.8)
	_add_torch(Vector3(18.5, 2.4, -21.0), -PI / 2)

	_add_gold_bag("gold_court_1", Vector3(-7.6, 0, -23.5), 140, prog)
	_add_chest("chest_court_side", Vector3(-8.2, 0, -31.0), 340, prog)
	_add_enemy("enc_balcony1", "horned_guardian", "庭院阳台", Vector3(14.8, 0, -24.0), -PI * 0.5, "gate_gallery", prog)
	_add_chest("chest_balcony1", Vector3(17.4, 0, -24.0), 520, prog)
	_add_enemy("enc_courtyard", "assassin", "雕像庭院", Vector3(0, 0, -31.2), 0.0, "gate_courtyard", prog)

# ==================== ZONE 1B: DUNGEON CELLS (UNDER THE WELL) ====================
func _build_zone_dungeon_cells(prog: EBProgression) -> void:
	var floor_m := EBMaterialsLib.stone_floor()
	var wall_m := EBMaterialsLib.dungeon_wall()
	var y: float = -5.0

	_floor("dungeon_cells", Vector3(-18.0, y - 0.5, -22.0), Vector3(10.0, 1.0, 26.0), floor_m)
	_solid_box(Vector3(-23.4, y + 2.8, -13.3), Vector3(1.0, 5.6, 9.4), wall_m)
	_solid_box(Vector3(-23.4, y + 2.8, -29.7), Vector3(1.0, 5.6, 11.4), wall_m)
	_solid_box(Vector3(-23.4, y + 4.9, -21), Vector3(1.0, 1.4, 6.0), wall_m)
	_solid_box(Vector3(-12.6, y + 2.8, -22.0), Vector3(1.0, 5.6, 26.8), wall_m)
	_solid_box(Vector3(-18.0, y + 2.8, -8.8), Vector3(10.8, 5.6, 1.0), wall_m)
	_solid_box(Vector3(-18.0, y + 2.8, -35.2), Vector3(10.8, 5.6, 1.0), wall_m)
	# Vaulted dungeon ceiling
	_solid_box(Vector3(-18.0, y + 5.6, -22.0), Vector3(11.6, 0.8, 26.8), wall_m)
	_add_torch(Vector3(-22.5, y + 2.6, -15.0), PI / 2)
	_add_torch(Vector3(-13.5, y + 2.6, -25.0), -PI / 2)

	# The sling ends inside the ceiling at 5.2 m. Each lantern rests on
	# the cage deck, well above the route along either wall.
	# Keep the full 4 m spring-arm sweep through the west opening clear.
	# The hanging cages have no collision; the eye cannot dodge their bars.
	for anchor: Vector2 in [Vector2(-21.9, -16.4), Vector2(-21.9, -29.0), Vector2(-14.1, -33.1)]:
		var base := Vector3(anchor.x, y + 2.4, anchor.y)
		var yaw := 0.86 if anchor.x < -18.0 else -0.86
		Dressing.suspend(_spawn_prop("prison_cage", base, 1.0, yaw))
		_spawn_prop("magic_lantern", base + Vector3.UP * 0.115, 3.05, yaw)
		_add_firelight(base + Vector3.UP * 0.67, Color(0.29, 0.64, 1.0), 2.3, 6.8)

	_add_gold_bag("gold_dungeon_1", Vector3(-21.2, y, -14.0), 210, prog)
	_add_enemy("enc_dungeon_1", "iron_golem", "井底地牢", Vector3(-18.0, y, -18.5), 0.0, "", prog)
	_add_enemy("enc_dungeon_2", "skeleton_knight", "地牢深处", Vector3(-18.0, y, -28.0), 0.0, "", prog)
	_add_chest("chest_dungeon_cell", Vector3(-21.4, y, -31.0), 680, prog)
	_add_portal("portal_dungeon_up", "前往升降梯大厅 · 单程", Vector3(-18.0, y + 0.2, -33.2), CHECKPOINTS.elevator_room, "elevator_room")

# ==================== ZONE 2: THE LONG BRIDGE ====================
func _build_zone_long_bridge(prog: EBProgression) -> void:
	var floor_m := EBMaterialsLib.stone_floor()
	var wall_m := EBMaterialsLib.castle_wall()

	_floor("long_bridge", Vector3(0, -0.5, -43.0), Vector3(7.6, 1.0, 18.0), floor_m)
	# Low gothic stone parapets overlooking abyssal night mist
	_solid_box(Vector3(-4.1, 0.9, -43.0), Vector3(0.7, 1.8, 18.0), wall_m)
	_solid_box(Vector3(4.1, 0.9, -43.0), Vector3(0.7, 1.8, 18.0), wall_m)
	var posts: Array[Vector3] = []
	for bz in [-37.0, -43.0, -49.0]:
		posts.append(Vector3(-4.07, 1.8, bz))
		posts.append(Vector3(4.07, 1.8, bz))
		_add_torch(Vector3(-3.6, 2.2, bz), PI / 2)
		_add_torch(Vector3(3.6, 2.2, bz), -PI / 2)
	_parapet_posts(posts, 0.55)
	for side in [-1.0, 1.0]:
		var perch := Vector3(side * 4.76, 2.61, -46.0)
		var yaw: float = -side * 0.52
		Dressing.watch_pier(self, perch)
		# The rock under the talons is 0.30 m forward of the GLB pivot.
		var foot := perch - Vector3.BACK.rotated(Vector3.UP, yaw) * 0.39
		_spawn_prop("bridge_griffin", foot, 1.3, yaw, Color(0.70, 0.81, 0.92))
	_add_portcullis("gate_bridge", Vector3(0, 0, -51.8), 7.6, 5.2, prog)

	_add_gold_bag("gold_bridge_1", Vector3(-2.6, 0, -39.0), 190, prog)
	_add_potion("pot_bridge_1", Vector3(2.7, 0, -48.5), prog)
	_add_enemy("enc_bridge_titan", "feral_troll", "长桥", Vector3(0, 0, -45.0), 0.0, "gate_bridge", prog)

# ==================== ZONE 3: SMOOTH SLOPE STAIRCASE + BALCONY 2 ====================
func _build_zone_staircase_and_balcony2(prog: EBProgression) -> void:
	var floor_m := EBMaterialsLib.stone_floor()
	var wall_m := EBMaterialsLib.castle_wall()

	# A level landing covers the entire opening and reaches the balcony at x=4.9.
	var b2_y := 2.25
	_ramp("staircase", Vector3(0, 0, -52.0), 5.0, b2_y, 8.8, floor_m)
	_floor("staircase", Vector3(0.25, b2_y - 0.5, -60.0), Vector3(9.3, 1.0, 6.0), floor_m)
	_ramp("staircase", Vector3(0, b2_y, -63.0), 5.0, b2_y, 8.8, floor_m)
	_solid_box(Vector3(-4.8, 4.2, -60.0), Vector3(0.9, 8.4, 16.8), wall_m)
	# East wall with opening to Balcony 2 (z: -57..-63)
	_solid_box(Vector3(4.8, 4.2, -54.5), Vector3(0.9, 8.4, 5.2), wall_m)
	_solid_box(Vector3(4.8, 4.2, -65.5), Vector3(0.9, 8.4, 5.2), wall_m)

	# Balcony 2 (high overlook guarded by Inferno Paladin!)
	_floor("balcony2", Vector3(9.6, b2_y - 0.5, -60.0), Vector3(9.4, 1.0, 8.6), floor_m)
	_solid_box(Vector3(14.5, b2_y + 1.0, -60.0), Vector3(0.8, 2.0, 9.0), wall_m)
	_solid_box(Vector3(6.0, b2_y + 1.0, -55.4), Vector3(2.2, 2.0, 0.8), wall_m)
	_solid_box(Vector3(9.6, b2_y + 1.0, -64.6), Vector3(9.4, 2.0, 0.8), wall_m)
	for x in [5.75, 10.0, 14.55]:
		for z in [-55.0, -65.0]:
			if z == -55.0 and x == 10.0:
				continue
			Dressing.watch_pier(self, Vector3(x, b2_y + 2.65, z))
	Dressing.watch_pier(self, Vector3(14.8, b2_y + 2.4, -60.0))
	_add_torch(Vector3(13.85, b2_y + 2.3, -60.0), -PI / 2)

	_add_enemy("enc_balcony2", "inferno_paladin", "石梯阳台", Vector3(9.6, b2_y, -60.0), -PI * 0.5, "", prog)
	_add_chest("chest_balcony2", Vector3(12.6, b2_y, -60.0), 950, prog)
	_add_gold_bag("gold_stairs_1", Vector3(-3.2, 2.25, -60.0), 260, prog)

# ==================== ZONE 4: ELEVATOR HALL + UNDERGROUND ALTAR ====================
func _build_zone_elevator_and_altar(prog: EBProgression) -> void:
	var floor_m := EBMaterialsLib.stone_floor()
	var wall_m := EBMaterialsLib.castle_wall()
	var y: float = 4.5

	_floor("elevator_room", Vector3(0, y - 0.5, -76.0), Vector3(18.0, 1.0, 16.0), floor_m)
	_flanks(Vector3(0, y, -68.0), 4.35, 9.4, 7.0, wall_m)
	_solid_box(Vector3(-9.4, y + 3.5, -76.0), Vector3(1.0, 7.0, 16.8), wall_m)
	_solid_box(Vector3(9.4, y + 3.5, -76.0), Vector3(1.0, 7.0, 16.8), wall_m)
	_solid_box(Vector3(0, y + 3.5, -84.4), Vector3(18.8, 7.0, 1.0), wall_m)
	_add_torch(Vector3(-8.4, y + 3.0, -72.0), PI / 2)
	_add_torch(Vector3(8.4, y + 3.0, -72.0), -PI / 2)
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
	lift.position = Vector3(0, y - 0.13, -81.2) # Flush with the walkable floor.
	add_child(lift)

	# Keep the persistent encounter key, but give the lift its own shield
	# and hammer pattern instead of repeating the first dungeon opponent.
	_add_enemy("enc_elevator_golem", "iron_warden", "升降厅", Vector3(0, y, -74.5), 0.0, "gate_elevator", prog)
	_flanks(Vector3(0, y, -78.2), 3.2, 9.4, 7.0, wall_m)
	_solid_box(Vector3(0, y + 6.1, -78.2), Vector3(6.4, 1.8, 1.0), EBMaterialsLib.castle_pillar())
	for x in [-7.35, 7.35]:
		Dressing.hoist(self, Vector3(x, y, -77.62))
	_add_portcullis("gate_elevator", Vector3(0, y, -78.2), 6.4, 5.2, prog)
	_add_chest("chest_elevator", Vector3(6.8, y, -80.5), 1200, prog)
	_add_portal("portal_elevator_up", "升至王座厅", Vector3(0, y + 0.3, -81.2), CHECKPOINTS.throne_room, "throne_room")
	_add_portal("portal_to_altar", "前往封印祭坛", Vector3(-6.8, y + 0.2, -80.5), CHECKPOINTS.altar_room, "altar_room")

	# Underground altar
	var ay: float = -5.0
	_floor("altar_room", Vector3(-21.0, ay - 0.5, -74.0), Vector3(16.0, 1.0, 16.0), EBMaterialsLib.throne_marble())
	_solid_box(Vector3(-29.4, ay + 3.2, -74.0), Vector3(1.0, 6.4, 16.8), EBMaterialsLib.dungeon_wall())
	_solid_box(Vector3(-12.6, ay + 3.2, -74.0), Vector3(1.0, 6.4, 16.8), EBMaterialsLib.dungeon_wall())
	_solid_box(Vector3(-21.0, ay + 3.2, -65.6), Vector3(16.8, 6.4, 1.0), EBMaterialsLib.dungeon_wall())

	# Iconic White Obelisk + Real CC0 Cursed Altar Pedestal in center!
	_spawn_prop("altar", Vector3(-21.0, ay, -74.0), 1.45, 0.0)
	var obelisk := _solid_box(Vector3(-21.0, ay + 1.8, -74.0), Vector3(0.65, 2.0, 0.65), EBMaterialsLib.altar_marble())
	obelisk.set_meta(&"interact_id", "altar_endless_blade")
	# Vertical sword slot and recessed floor conduits linking the obelisk to the vaults.
	var lit: bool = prog.castle_state.get("altar_unlocked", false)
	var rune_mat := EBMaterialsLib.emissive_mat(Color("#7de8ff") if lit else Color("#345063"), 2.1 if lit else 0.45)
	var slot_mesh := MeshInstance3D.new()
	var slot_box := BoxMesh.new()
	slot_box.size = Vector3(0.085, 1.08, 0.06)
	slot_mesh.mesh = slot_box
	slot_mesh.position = Vector3(-21.0, ay + 1.78, -73.66)
	slot_mesh.material_override = rune_mat
	add_child(slot_mesh)
	for branch in [Vector3(-1.35, 0, -4.8), Vector3(0.0, 0, -5.0), Vector3(1.35, 0, -4.8)]:
		var line := MeshInstance3D.new()
		var bar := BoxMesh.new()
		bar.size = Vector3(0.11, 0.018, branch.length())
		line.mesh = bar
		line.position = Vector3(-21.0, ay + 0.016, -74.0) + branch * 0.5
		line.rotation.y = atan2(branch.x, branch.z)
		line.material_override = rune_mat
		add_child(line)
	_add_torch(Vector3(-28.5, ay + 2.8, -74.0), PI / 2)
	_add_torch(Vector3(-13.5, ay + 2.8, -74.0), -PI / 2)
	_add_altar_interactable(Vector3(-21.0, ay + 0.2, -74.0))
	_add_portal("portal_altar_up", "返回升降梯大厅", Vector3(-21.0, ay + 0.2, -67.5), Vector3(-3.4, y + 0.1, -80.5), "elevator_room")

# ==================== ZONE 5: THE GOLDEN THRONE ROOM ====================
func _build_zone_throne_room(prog: EBProgression) -> void:
	var marb := EBMaterialsLib.throne_marble()
	var wall_m := EBMaterialsLib.castle_wall()
	var gold_m := EBMaterialsLib.dark_gold()
	var banner_m := EBMaterialsLib.cloth_banner(Color(0.46, 0.06, 0.10))
	var y: float = 12.0

	_floor("throne_room", Vector3(0, y - 0.5, -103.0), Vector3(22.0, 1.0, 34.0), marb)
	# Grand crimson carpet runner down the center!
	_floor("throne_room", Vector3(0, y + 0.015, -101.0), Vector3(4.2, 0.03, 28.0), banner_m)
	# Perimeter grand walls
	_solid_box(Vector3(-11.4, y + 5.0, -103.0), Vector3(1.0, 10.0, 34.8), wall_m)
	_solid_box(Vector3(11.4, y + 5.0, -103.0), Vector3(1.0, 10.0, 34.8), wall_m)
	_solid_box(Vector3(0, y + 5.0, -85.6), Vector3(22.8, 10.0, 1.0), wall_m)
	_solid_box(Vector3(0, y + 5.0, -120.4), Vector3(22.8, 10.0, 1.0), wall_m)

	# Towering golden-trimmed pillars + crimson royal banners
	for pz in [-92.0, -99.0, -106.0, -113.0]:
		for sx in [-8.2, 8.2]:
			_solid_box(Vector3(sx, y + 4.5, pz), Vector3(1.5, 9.0, 1.5), wall_m)
			_solid_box(Vector3(sx, y + 0.6, pz), Vector3(1.9, 1.2, 1.9), marb)
			Dressing.pier_bands(self, Vector3(sx, y, pz))
			_spawn_prop("banner", Vector3(sx * 0.89, y + 4.2, pz), 2.0, -signf(sx) * PI / 2)
		_add_torch(Vector3(-7.2, y + 3.4, pz), PI / 2)
		_add_torch(Vector3(7.2, y + 3.4, pz), -PI / 2)

	# Raised Golden Throne Dais
	_floor("throne_room", Vector3(0, y + 0.3, -114.5), Vector3(10.0, 0.6, 8.0), marb)
	_ramp("throne_room", Vector3(0, y + 0.03, -108.5), 2.0, 0.57, 6.4, gold_m)
	# Sculpted Imperial Golden Throne on Dais (real CC0 GLB + royal lion banners!)
	_spawn_prop("throne", Vector3(0, y + 0.6, -116.5), 2.15, 0.0, Color(1.0, 0.84, 0.42))
	_spawn_prop("banner", Vector3(-4.2, y + 3.6, -119.5), 2.6, 0.0)
	_spawn_prop("banner", Vector3(4.2, y + 3.6, -119.5), 2.6, 0.0)
	_add_torch(Vector3(-3.8, y + 2.4, -119.45))
	_add_torch(Vector3(3.8, y + 2.4, -119.45))

	_add_enemy("enc_dark_knight", "the_dark_knight", "王座外场", Vector3(0, y, -97.5), 0.0, "gate_throne_inner", prog)
	_flanks(Vector3(0, y, -101.8), 3.8, 11.4, 10.0, wall_m)
	_solid_box(Vector3(0, y + 8.0, -101.8), Vector3(7.6, 4.0, 1.0), gold_m)
	_add_portcullis("gate_throne_inner", Vector3(0, y, -101.8), 7.6, 6.0, prog)
	_add_chest("chest_throne", Vector3(6.4, y, -104.5), 2500, prog)
	_add_potion("pot_throne", Vector3(-6.4, y, -104.5), prog)
	_add_enemy("enc_god_king", "the_god_king", "王座内殿", Vector3(0, y + 0.6, -113.2), 0.0, "", prog)

# ==================== HELPERS ====================
func _floor(room: String, pos: Vector3, sz: Vector3, mat: Material, rot := Vector3.ZERO) -> void:
	_solid_box(pos, sz, mat, rot).set_meta(&"room", room)

# Place the top face, not the centre of the tilted box, exactly between landings.
func _ramp(room: String, start: Vector3, run: float, rise: float, width: float, mat: Material) -> void:
	var pitch := atan2(rise, run)
	var span := Vector3(0, rise, -run)
	var center := start + span * 0.5 - Vector3.UP.rotated(Vector3.RIGHT, pitch) * 0.5
	_floor(room, center, Vector3(width, 1.0, span.length()), mat, Vector3(pitch, 0, 0))

func _flanks(base: Vector3, half_opening: float, edge: float, height: float, mat: Material, depth := 1.0) -> void:
	for side in [-1, 1]:
		var pos := base + Vector3(side * (edge + half_opening) * 0.5, height * 0.5, 0)
		_solid_box(pos, Vector3(edge - half_opening, height, depth), mat)

func _solid_box(pos: Vector3, sz: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer |= EBInteractable.WORLD_MASK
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
	_gate_surround(pos, width, height)
	var defeated: Array = prog.castle_state.get("defeated_rooms", [])
	var gate_root := StaticBody3D.new()
	gate_root.collision_layer |= EBInteractable.WORLD_MASK
	gate_root.position = pos
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, height, 0.5)
	col.shape = shape
	col.position = Vector3(0, height * 0.5, 0)
	gate_root.add_child(col)

	Dressing.portcullis(gate_root, width, height, gate_id == "gate_throne_inner")
	add_child(gate_root)
	gates[gate_id] = gate_root
	if not gate_id.begins_with("seal_") and defeated.has(gate_id):
		open_gate(gate_id, true)

# One stone surface per doorway. The iron gate can move independently.
func _gate_surround(pos: Vector3, width: float, height: float) -> void:
	var stones := SurfaceTool.new()
	stones.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := width * 0.5 + 0.24
	var rise := width * 0.24
	var spring := height - rise
	var radius := (half * half + rise * rise) / (2.0 * rise)
	var angle := asin(half / radius)
	var step := angle * 2.0 / 17.0
	for i in range(-8, 9):
		var a := i * step
		var key := i == 0
		var center := Vector3(radius * sin(a), height - radius + radius * cos(a), 0.0)
		_ashlar(stones, center, Vector3(radius * step, 0.82 if key else 0.56, 2.0 if key else 1.82), -a)
	for sign_x in [-1, 1]:
		var x: float = sign_x * half
		for i in 8:
			_ashlar(stones, Vector3(x, spring * (i + 0.5) / 8, 0),
				Vector3(0.49, spring / 8.0 - 0.014, 1.76 + 0.04 * (i % 2)))
		for y in [0.16, spring]:
			_ashlar(stones, Vector3(x, y, 0), Vector3(0.68, 0.32, 1.96))
	var arch := MeshInstance3D.new()
	arch.mesh = stones.commit()
	arch.material_override = EBMaterialsLib.castle_pillar()
	arch.position = pos
	add_child(arch)

func _ashlar(stones: SurfaceTool, center: Vector3, size: Vector3, angle := 0.0) -> void:
	var block := BoxMesh.new()
	block.size = size
	stones.append_from(block, 0, Transform3D(Basis(Vector3.BACK, angle), center))

func _parapet_posts(bases: Array[Vector3], width: float) -> void:
	var stones := SurfaceTool.new()
	stones.begin(Mesh.PRIMITIVE_TRIANGLES)
	for base in bases:
		_ashlar(stones, base + Vector3.UP * width * 0.44, Vector3(0.98, 0.88, 0.98) * width)
		_ashlar(stones, base + Vector3.UP * width * 0.97, Vector3(1.1, 0.18, 1.1) * width)
	var battlement := MeshInstance3D.new()
	battlement.mesh = stones.commit()
	battlement.material_override = EBMaterialsLib.castle_pillar()
	add_child(battlement)

func open_gate(gate_id: String, instant: bool = false) -> void:
	if not gates.has(gate_id) or _cleared.has(gate_id):
		return
	_cleared[gate_id] = true
	var g: Node3D = gates[gate_id]
	var col := g.get_child(0) as CollisionShape3D
	col.disabled = true
	if instant:
		g.position.y += 5.4
		g.visible = false
		return
	var tw := g.create_tween()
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
	if key in ["gothic_window", "magic_lantern", "prison_cage"]:
		for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 32.0
	add_child(inst)
	# Replacing blockouts with art must not make the player able to stand
	# inside the throne, the well, or the rack. Pickups remain walkable.
	match key:
		"well": _prop_collision(inst, Vector3(1.65, 0.98, 1.65), "portal_well")
		"throne": _prop_collision(inst, Vector3(0.90, 1.05, 0.83))
		"altar": _prop_collision(inst, Vector3(1.04, 0.9, 0.96), "altar_endless_blade")
		"weapon_rack": _prop_collision(inst, Vector3(1.38, 1.5, 0.55))
	return inst

func _prop_collision(inst: Node3D, size: Vector3, interact_id := "") -> void:
	var body := StaticBody3D.new()
	body.collision_layer |= EBInteractable.WORLD_MASK
	if not interact_id.is_empty():
		body.set_meta(&"interact_id", interact_id)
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

static var _flame_mesh: QuadMesh

func _add_torch(pos: Vector3, yaw := 0.0) -> void:
	var mount := _spawn_prop("wall_torch", pos + Vector3(0, -0.15, 0), 0.38, yaw)
	# The brazier is offset from the model's centre, especially obvious
	# on a side wall. Anchor the flame and the light to the lip together.
	var lip := mount.transform * Vector3(0.009, 0.91, 0.47)
	if not _flame_mesh:
		var fire := ShaderMaterial.new()
		fire.shader = preload("res://src/world/torch_flame.gdshader")
		_flame_mesh = QuadMesh.new()
		_flame_mesh.size = Vector2(0.54, 0.52)
		_flame_mesh.material = fire
	var flame := MeshInstance3D.new()
	flame.mesh = _flame_mesh
	flame.position = lip + Vector3.UP * 0.22
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame)
	_add_firelight(lip + Vector3.UP * 0.16, Color(1.0, 0.62, 0.25), 2.6, 11.5)

func _add_firelight(pos: Vector3, color: Color, energy: float, radius: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = radius
	light.shadow_enabled = false
	light.position = pos
	add_child(light)
	_torches.append({"light": light, "pos": pos, "base_e": energy, "phase": randf() * TAU})

## A fresh, detached view of this run. The codex must not keep references to
## live actors or roll a second version of an already placed opponent.
func encounter_snapshot() -> Dictionary:
	refresh_vitality()
	var result := {}
	for point in interactables:
		if point.kind == EBInteractable.Kind.ENEMY:
			result[point.payload.enemy_id] = {
				"enemy": point.payload.enemy_def.duplicate(true), "location": point.payload.location,
				"defeated": point.consumed, "locked": point.locked,
			}
	return result

func _add_enemy(id: String, enemy_id: String, location: String, pos: Vector3, yaw: float, unlocks_gate: String, prog: EBProgression) -> void:
	var defeated: Array = prog.castle_state.get("defeated_rooms", [])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([id, prog.bloodline, prog.ng_plus_level, prog.god_king_kills])
	var def: Dictionary = EBEnemyCatalog.build_enemy(enemy_id, prog.bloodline, prog.god_king_kills, prog.level, rng)
	var rig := EBSkinnedRig.new()
	rig.apply_enemy_style(def)
	rig.position = pos
	rig.rotation.y = yaw
	add_child(rig)
	enemy_rigs[id] = rig

	var it := EBInteractable.new()
	it.interact_id = id
	it.kind = EBInteractable.Kind.ENEMY
	it.label_zh = "决斗 · %s Lv.%d" % [def["name_zh"], def["level"]]
	it.interact_radius = 4.2
	it.guide_radius = 22.0
	it.marker_offset = Vector3(0, rig.rig_height * 0.72, 0)
	it.position = pos
	it.visual_node = rig
	it.payload = {"enemy_id": enemy_id, "enemy_def": def, "location": location, "unlocks_gate": unlocks_gate}
	if defeated.has(id):
		it.mark_consumed()
	add_child(it)
	interactables.append(it)

func _add_chest(id: String, pos: Vector3, base_gold: int, prog: EBProgression) -> void:
	var opened: Array = prog.castle_state.get("opened_chests", [])
	var prop := _spawn_prop("chest", pos, 1.55, 0.4)

	var it := EBInteractable.new()
	it.interact_id = id
	it.kind = EBInteractable.Kind.CHEST
	it.label_zh = "开启宝箱"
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
	it.label_zh = "拾取金币"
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
	it.label_zh = "拾取生命药水"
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
	it.label_zh = "调查封印祭坛"
	it.interact_radius = 3.5
	it.marker_offset = Vector3(0, 2.3, 0)
	it.position = pos
	add_child(it)
	interactables.append(it)

## Cull local lights beyond 26 m. Device frame times are measured separately.
func step_torches(dt: float, player_pos: Vector3) -> void:
	_flicker_clock += dt
	# A hidden vault on the far side of the map need not solve two IK
	# chains every frame. The duel controller always enables its actors.
	for rig: EBSkinnedRig in enemy_rigs.values():
		if rig.duel_spacing <= 0.0:
			var nearby := rig.visible and player_pos.distance_squared_to(rig.position) < 32.0 * 32.0
			if rig.is_processing() != nearby:
				rig.set_process(nearby)
	for t in _torches:
		var light: OmniLight3D = t["light"]
		var dist_sq: float = player_pos.distance_squared_to(t["pos"])
		if dist_sq > 26.0 * 26.0:
			light.visible = false
		else:
			light.visible = true
			light.light_energy = float(t["base_e"]) + sin(_flicker_clock * 7.5 + float(t["phase"])) * 0.35
