extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://tests/test_castle_routes.gd
## Only the map, player controller and in-memory progression. No main scene or save manager.

const ROOMS := ["entry_gate", "courtyard", "balcony1", "dungeon_cells", "long_bridge",
	"staircase", "balcony2", "elevator_room", "altar_room", "throne_room"]
const CELL_LOCKS := ["chest_dungeon_cell", "portal_dungeon_up"]
const LIFT_LOCKS := ["chest_elevator", "portal_to_altar", "portal_elevator_up"]
const INNER_LOCKS := ["chest_throne", "pot_throne", "enc_god_king"]
const DT := 1.0 / 60.0

var castle := EBCastleMap.new()
var player := EBPlayerController.new()
var items: Dictionary[String, EBInteractable] = {}
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(what)

func _run() -> void:
	root.add_child(castle)
	root.add_child(player)
	await _build(EBProgression.new())
	_test_boundaries()
	await _well_route()
	await _build(EBProgression.new())
	await _bridge_route()
	await _lift_route()
	await _build(EBProgression.new())
	await _east_walk()
	await _build(EBProgression.new())
	await _watercourse()
	await _vaults()
	await _restore()
	player.free()
	castle.free()
	print("Castle routes: %d/%d checks passed" % [checks - failed, checks])
	quit(0 if failed == 0 else 1)

func _build(prog: EBProgression) -> void:
	items.clear()
	castle.build_castle(prog)
	var portals := 0
	for it in castle.interactables:
		items[it.interact_id] = it
		if it.kind == EBInteractable.Kind.PORTAL:
			portals += 1
	for rig in castle.enemy_rigs.values():
		rig.set_process(false)
	_expect(items.size() == castle.interactables.size() and castle.enemy_rigs.size() == 20 and portals == 9,
		"Unique interaction IDs, twenty encounters and nine passages")
	for point in castle.interactables:
		if point.kind in [EBInteractable.Kind.GOLD_BAG, EBInteractable.Kind.POTION]:
			_expect(not castle.room_at(point.position).is_empty(), "Pickup sits on a walkable surface: " + point.interact_id)
	await physics_frame
	await _land(castle.checkpoint_position(prog.castle_state.current_room), prog.castle_state.current_room)

func _capsule_clear(pos: Vector3) -> bool:
	var col := player.get_child(0) as CollisionShape3D
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = col.shape
	query.transform = Transform3D(Basis.IDENTITY, pos + col.position)
	query.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

# Only a portal or a fresh build changes position directly.
func _land(pos: Vector3, room: String) -> void:
	_expect(castle.room_at(pos) == room and _capsule_clear(pos), "Clear landing in %s at %s" % [room, pos])
	player.global_position = pos
	player.velocity = Vector3.ZERO
	for frame in 10:
		await physics_frame
		player.step_movement(DT, Vector2.ZERO, false, 0)
	_expect(player.is_on_floor() and player.global_position.distance_to(pos) < 0.2
		and castle.room_at(player.global_position) == room, "Stable landing in " + room)

func _walk(x: float, z: float, room: String) -> void:
	var goal := Vector2(x, z)
	for frame in 240:
		var offset := goal - Vector2(player.position.x, player.position.z)
		if offset.length() < 0.15:
			break
		await physics_frame
		player.step_movement(DT, offset.limit_length(), true, 0)
		if castle.room_at(player.global_position).is_empty():
			_expect(false, "Left walkable ground at %s toward %s" % [player.position, goal])
			return
	_expect(goal.distance_to(Vector2(player.position.x, player.position.z)) < 0.15
		and player.is_on_floor() and castle.room_at(player.position) == room,
		"Walk to %s in %s; stopped at %s" % [goal, room, player.position])

func _push_against(z: float) -> void:
	var dir := signf(z - player.position.z)
	for frame in 65:
		await physics_frame
		player.step_movement(DT, Vector2(0, dir), true, 0)
	var gap := (z - player.position.z) * dir
	_expect(gap > 0.4 and gap < 1.4 and player.is_on_floor() and not castle.room_at(player.position).is_empty(),
		"Barrier at z=%s must stop the sprint without a fall; stopped at %s" % [z, player.position])

func _portal(id: String) -> void:
	var it := items[id]
	_expect(it.is_in_range(player.position), "Reach portal " + id)
	await _land(it.payload.dest, it.payload.room)
	for other in castle.interactables:
		if other.kind == EBInteractable.Kind.PORTAL:
			_expect(not other.is_in_range(player.position), "%s should not land inside %s" % [id, other.interact_id])

func _consume(id: String) -> void:
	var it := items[id]
	_expect(it.is_in_range(player.position), "Reach " + id + " from " + str(player.position))
	if it.kind == EBInteractable.Kind.ENEMY:
		castle.open_gate(it.payload.unlocks_gate)
	it.mark_consumed()
	castle.sync_locks()
	_expect(not it.visual_node.visible and not it.is_in_range(player.position)
		and not it.is_in_guide_range(player.position) and _capsule_clear(it.position + Vector3.UP * 0.1),
		"No visible, interactive or solid remnant of " + id)

func _locks(ids: Array, locked: bool) -> void:
	for id in ids:
		var it := items[id]
		var reason := String(it.payload.get("locked_reason", ""))
		var nearby := it.position + Vector3.BACK * 0.8
		_expect(it.locked == locked and reason.is_empty() != locked
			and it.is_in_range(nearby) != locked and it.is_in_guide_range(nearby) != locked,
			"%s locked=%s, including range, guide and reason" % [id, locked])

func _checkpoints(allowed: Array) -> void:
	var entry := Vector3(0, 0.1, 1.8)
	_expect(castle.checkpoint_position() == entry and castle.checkpoint_position("old_room") == entry,
		"Default and unknown rooms return to the entry")
	for room in ROOMS:
		var pos := castle.checkpoint_position(room)
		var expected: String = room if room in allowed else "entry_gate"
		_expect(castle.room_at(pos) == expected and _capsule_clear(pos), "%s checkpoint -> %s" % [room, expected])

func _test_boundaries() -> void:
	_checkpoints(["entry_gate", "dungeon_cells"])
	_locks(CELL_LOCKS + LIFT_LOCKS + INNER_LOCKS + ["chest_balcony1", "chest_balcony2"], true)
	# Sweep the real capsule across each closed doorway at intervals smaller
	# than its radius. This covers both jambs and the full former side routes.
	var spans := {"gate_entry": 7.4, "gate_courtyard": 9.4, "gate_bridge": 3.3,
		"gate_elevator": 8.4, "gate_throne_inner": 10.4}
	for id in spans:
		var origin: Vector3 = castle.gates[id].position
		var holes: Array[float] = []
		for k in 65:
			var x: float = lerpf(-spans[id], spans[id], k / 64.0)
			var start := Transform3D(Basis.IDENTITY, origin + Vector3(x, 0.65, 1.25))
			if not player.test_move(start, Vector3.FORWARD * 2.5):
				holes.append(x)
		_expect(holes.is_empty(), "%s passable while closed at x=%s" % [id, holes])
	for pos in [Vector3(0, -1, -4), Vector3(0, 5, -4), Vector3(-18, 0, -12), Vector3(0, 0, -60),
			Vector3(0, 0, -73), Vector3(0, 4.5, -89), Vector3(9, 0, -11), Vector3(8, 4.5, -67),
			Vector3(6, 0, -45), Vector3(-21, -5, -48), Vector3(0, 0, -23.5), Vector3(0, 0, -14),
			Vector3(0, 12, -85), Vector3(-5.6, 0, -3.6), Vector3.INF]:
		_expect(castle.room_at(pos).is_empty(), "Reject non-route " + str(pos))
	var guard := items["enc_courtyard"]
	var behind := Vector3(0, 0, -34.8)
	_expect(guard.distance_to_player(behind) < guard.interact_radius and not guard.is_in_range(behind)
		and not guard.is_in_guide_range(behind), "Cannot challenge a guard through a shut gate")

func _well_route() -> void:
	await _walk(-4.25, -10.2, "entry_gate")
	await _portal("portal_well")
	await _walk(-20.7, -14, "dungeon_cells")
	_consume("gold_dungeon_1")
	await _walk(-18, -17, "dungeon_cells")
	_consume("enc_dungeon_1")
	_locks(CELL_LOCKS, true)
	_checkpoints(["entry_gate", "dungeon_cells"])
	await _walk(-20, -32, "dungeon_cells")
	_expect(not items["portal_dungeon_up"].is_in_range(player.position)
		and not items["chest_dungeon_cell"].is_in_range(player.position), "Walking past a guard yields neither exit nor chest")
	await _walk(-18, -29, "dungeon_cells")
	_consume("enc_dungeon_2")
	_locks(CELL_LOCKS, false)
	await _walk(-20.5, -31, "dungeon_cells")
	_consume("chest_dungeon_cell")
	await _walk(-18, -32, "dungeon_cells")
	await _portal("portal_dungeon_up")
	_checkpoints(["entry_gate", "dungeon_cells", "elevator_room", "staircase", "balcony2"])
	for x in [-6.2, 6.2]:
		await _walk(x, -71, "elevator_room")
		await _push_against(-68)
	await _walk(0, -71, "elevator_room")
	await _walk(0, -54, "staircase")
	await _push_against(-51.8) # Reverse traversal from the shortcut must stop here.
	await _walk(0, -73, "elevator_room")
	_consume("enc_elevator_golem")
	_checkpoints(["entry_gate", "dungeon_cells", "elevator_room", "staircase", "balcony2", "altar_room", "throne_room"])

func _bridge_route() -> void:
	_checkpoints(["entry_gate", "dungeon_cells"])
	await _walk(-6.9, -1.5, "entry_gate")
	await _walk(-6.9, -3.2, "entry_gate")
	var chest := items["chest_entry_tree"]
	_expect(chest.distance_to_player(player.position) <= chest.interact_radius
		and not chest.is_in_range(player.position), "The tree blocks a nearby chest")
	await _walk(-6.9, -5.5, "entry_gate")
	await _walk(-4, -5.5, "entry_gate")
	_consume("chest_entry_tree")
	await _walk(0, -10, "entry_gate")
	await _push_against(-14)
	_consume("enc_entry_guard")
	_checkpoints(["entry_gate", "dungeon_cells", "courtyard", "balcony1"])
	await _walk(0, -16.5, "courtyard")
	for x in [-9.25, 9.25]:
		await _walk(x, -16.5, "courtyard")
		await _push_against(-14)
	await _walk(3, -16.5, "courtyard")
	await _walk(3, -24, "courtyard")
	await _walk(16.2, -24, "balcony1")
	_locks(["chest_balcony1"], true)
	_consume("enc_balcony1")
	_locks(["chest_balcony1"], false)
	_consume("chest_balcony1")
	await _walk(3, -24, "courtyard")
	await _walk(0, -31, "courtyard")
	await _push_against(-34)
	_consume("enc_courtyard")
	_checkpoints(["entry_gate", "dungeon_cells", "courtyard", "balcony1", "long_bridge"])
	await _walk(0, -48, "long_bridge")
	await _push_against(-51.8)
	await _walk(0, -46, "long_bridge")
	_consume("enc_bridge_titan")
	for z in [-57.65, -60.0, -62.35]:
		await _walk(0, z, "staircase")
		await _walk(7, z, "balcony2")
		if z == -60.0:
			await _walk(11.5, z, "balcony2")
			_locks(["chest_balcony2"], true)
			_consume("enc_balcony2")
			_locks(["chest_balcony2"], false)
			_consume("chest_balcony2")
		await _walk(-2.8, z, "staircase")
	await _walk(0, -72, "elevator_room")

func _lift_route() -> void:
	await _push_against(-78.2)
	_locks(LIFT_LOCKS, true)
	_consume("enc_elevator_golem")
	_locks(LIFT_LOCKS, false)
	_checkpoints(ROOMS)
	var outside := Vector3(6.8, 4.5, -77.6)
	var chest := items["chest_elevator"]
	_expect(chest.distance_to_player(outside) < chest.interact_radius and not chest.is_in_range(outside),
		"The solid flank still blocks the unlocked chest")
	await _walk(0, -80.5, "elevator_room")
	await _walk(6, -80.5, "elevator_room")
	_consume("chest_elevator")
	await _walk(-6, -80.5, "elevator_room")
	await _portal("portal_to_altar")
	await _push_against(-74)
	_expect(items["altar_endless_blade"].is_in_range(player.position), "Solid altar is usable from its edge")
	await _walk(-21, -68.7, "altar_room")
	await _portal("portal_altar_up")
	await _walk(0, -81, "elevator_room")
	await _portal("portal_elevator_up")
	await _walk(0, -96, "throne_room")
	await _push_against(-101.8)
	_locks(INNER_LOCKS, true)
	_consume("enc_dark_knight")
	_locks(INNER_LOCKS, false)
	await _walk(0, -104.5, "throne_room")
	await _walk(6, -104.5, "throne_room")
	_consume("chest_throne")
	await _walk(-6, -104.5, "throne_room")
	_consume("pot_throne")
	await _walk(0, -104.5, "throne_room")
	await _walk(0, -112.5, "throne_room")
	_expect(items["enc_god_king"].is_in_range(player.position), "Walk onto the dais and reach the last encounter")

func _restore() -> void:
	var prog := EBProgression.new()
	prog.castle_state.current_room = "throne_room"
	prog.castle_state.defeated_rooms = ["gate_entry", "gate_courtyard", "gate_bridge",
		"enc_elevator_golem", "enc_dark_knight", "enc_dungeon_2"]
	prog.castle_state.opened_chests = ["chest_entry_tree"]
	prog.castle_state.picked_loot = ["gold_entry_1", "pot_entry_1"]
	await _build(prog)
	castle.sync_locks()
	_checkpoints(ROOMS)
	_locks(LIFT_LOCKS + INNER_LOCKS, false)
	_locks(CELL_LOCKS, true) # Only the second guard is defeated.
	for id in castle.gates:
		var gate: StaticBody3D = castle.gates[id]
		var open: bool = id in ["gate_entry", "gate_courtyard", "gate_bridge", "gate_elevator", "gate_throne_inner"]
		_expect(gate.visible != open and gate.get_child(0).disabled == open, "Restored gate state: " + id)
	for id in ["chest_entry_tree", "gold_entry_1", "pot_entry_1", "enc_elevator_golem", "enc_dark_knight"]:
		var it := items[id]
		_expect(it.consumed and not it.visual_node.visible and _capsule_clear(it.position + Vector3.UP * 0.1),
			"Restored consumption leaves no invisible obstruction: " + id)
	await _walk(0, -104.5, "throne_room")

func _east_walk() -> void:
	await _walk(0, -9, "entry_gate")
	_consume("enc_entry_guard")
	await _walk(0, -17, "courtyard")
	await _walk(3, -24, "courtyard")
	await _walk(14, -24, "balcony1")
	await _push_against(-28.5)
	_consume("enc_balcony1")
	await _walk(14, -32, "bell_walk")
	_consume("enc_bell_low")
	await _walk(13, -47, "bell_stairs")
	_consume("enc_bell_high")
	await _walk(10, -50, "bell_stairs")
	await _walk(10, -60, "balcony2")
	await _walk(0, -60, "staircase")
	await _walk(0, -72, "elevator_room")
	_expect(not items.enc_bridge_titan.consumed and not items.enc_courtyard.consumed,
		"The gallery bypasses the bridge without silently awarding either duel")
	_checkpoints(["entry_gate", "courtyard", "balcony1", "staircase", "balcony2", "dungeon_cells", "elevator_room"])

func _watercourse() -> void:
	await _walk(-4.2, -10.2, "entry_gate")
	await _portal("portal_well")
	await _walk(-18, -21, "dungeon_cells")
	await _walk(-28, -21, "cistern")
	_locks(["portal_postern"], true)
	_consume("enc_sluice")
	_locks(["portal_postern"], false)
	await _walk(-35, -16.5, "cistern")
	await _portal("portal_postern")
	await _walk(-4.2, -10.2, "entry_gate")
	await _portal("portal_well")
	await _walk(-18, -21, "dungeon_cells")
	await _walk(-28, -21, "cistern")
	await _walk(-31, -35, "cistern")
	_consume("enc_ossuary")
	await _walk(-31, -49, "cistern")
	_locks(["portal_waterlift", "portal_waterlift_back"], true)
	_consume("enc_cistern")
	_locks(["portal_waterlift", "portal_waterlift_back"], false)
	await _walk(-30, -56, "cistern")
	await _portal("portal_waterlift")
	await _walk(6.6, -73.2, "elevator_room")
	await _portal("portal_waterlift_back")
	await _walk(-30, -56, "cistern")
	await _portal("portal_waterlift")
	await _walk(0, -72, "elevator_room")
	_consume("enc_elevator_golem")
	await _walk(0, -81, "elevator_room")
	await _portal("portal_elevator_up")
	await _walk(-5.4, -89, "throne_room")
	await _portal("portal_return")
	_expect(not castle._dungeon_clear(), "Waterlift bypasses the original two-cell barrier")

func _vaults() -> void:
	var prog := EBProgression.new()
	prog.castle_state.current_room = "altar_room"
	prog.castle_state.defeated_rooms = ["enc_dungeon_1", "enc_dungeon_2", "enc_elevator_golem"]
	await _build(prog)
	await _walk(-23.5, -74, "altar_room")
	await _walk(-22, -79, "altar_room")
	await _walk(-21, -86, "choir")
	_expect(castle.checkpoint_position("vault_kuero") == castle.CHECKPOINTS.entry_gate,
		"A room name is not a key")
	await _walk(-28.5, -92, "choir")
	await _push_against(-98)
	prog.owned_items.append("wpn_endless_blade")
	_expect(prog.open_seals(), "Bearing the sword opens three arches")
	castle.sync_locks()
	_expect(items.enc_deep_zero_mech.locked, "Fourth arch requires the three seals")
	for id: String in EBCastleMap.Wings.VAULTS:
		var x: float = EBCastleMap.Wings.VAULTS[id][1]
		var key := "enc_deep_" + id
		await _walk(x, -93, "choir")
		await _walk(x, -104, "vault_" + id)
		_consume(key)
		if id != "zero_mech":
			prog.deathless_killed[id] = true
			castle.sync_locks()
		await _walk(x, -93, "choir")
		_expect(castle.room_at(castle.checkpoint_position("vault_" + id)) == "vault_" + id, "Reload " + id)
