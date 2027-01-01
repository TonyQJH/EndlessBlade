extends SceneTree

## godot --headless --fixed-fps 60 --script res://tests/test_journey_fx.gd
## A live castle, player, skinned rig and follow director. No save manager.
const FX := preload("res://src/world/journey_fx.gd")
const Kind := EBInteractable.Kind
const START := {
	"portal_well": Vector3(-4.5, 0.01, -10.0),
	"portal_dungeon_up": Vector3(-18.65, -4.99, -30.6),
	"portal_elevator_up": Vector3(0.47, 4.51, -78.66),
	"portal_return": Vector3(-3.1, 12.01, -89.16),
	"portal_to_altar": Vector3(-4.4, 4.51, -81.16),
	"portal_altar_up": Vector3(-20.7, -4.99, -69.8),
	"portal_waterlift": Vector3(-29.32, -4.99, -54.46),
	"portal_waterlift_back": Vector3(5.67, 4.51, -72.3),
	"portal_postern": Vector3(-34.3, -4.99, -16.7),
	"portal_future": Vector3(0.0, 0.01, 0.7),
	"gold_entry_1": Vector3(4.43, 0.01, -1.28),
	"pot_entry_1": Vector3(5.19, 0.01, -7.14),
	"chest_entry_tree": Vector3(-3.47, 0.01, -2.23),
}

class Sound:
	extends Node
	var cues: Array[String] = []

	func play(key: String, _db := -3.0, _jitter := 0.0, _pitch := 1.0) -> void:
		cues.append(key)

	func play_ui(key: String) -> void:
		cues.append(key)

class HUD:
	extends CanvasLayer
	var blocked := false

	func is_any_overlay_open() -> bool:
		return blocked

class Scene:
	extends Node3D
	var castle := EBCastleMap.new()
	var player := EBPlayerController.new()
	var player_rig := EBSkinnedRig.new()
	var cam_director := EBCameraDirector.new()
	var sfx := Sound.new()
	var hud := HUD.new()
	var fx := FX.new()
	var items: Dictionary[String, EBInteractable] = {}
	var arrivals := 0

	func _ready() -> void:
		var profile := EBProgression.new()
		profile.castle_state.defeated_rooms = ["enc_elevator_golem", "enc_dungeon_1", "enc_dungeon_2",
			"enc_sluice", "enc_cistern", "gate_elevator", "gate_sluice", "gate_crypt"]
		add_child(castle)
		castle.build_castle(profile)
		castle._add_portal("portal_future", "前往庭院", Vector3(0, 0.2, -1.7), Vector3(0.4, 0.1, -17.5), "courtyard")
		for it in castle.interactables:
			items[it.interact_id] = it
		for rig in castle.enemy_rigs.values():
			rig.set_process(false)
		add_child(player)
		player_rig.apply_player_loadout(profile.equipped)
		player.add_child(player_rig)
		player.rig = player_rig
		add_child(cam_director)
		add_child(hud)
		add_child(sfx)
		add_child(fx)
		fx.setup(self)
		fx.arrived.connect(func(): arrivals += 1)

	func position_at(id: String) -> EBInteractable:
		var item := items[id]
		player.global_position = START[id]
		player.move_speed_ratio = 0.0
		player_rig.set_locomotion(0.0)
		var facing := item.global_position - player.global_position
		player_rig.rotation.y = atan2(facing.x, facing.z)
		cam_director.attach_player(player)
		cam_director.yaw = player_rig.rotation.y - PI
		cam_director._place_camera(0.0, true)
		castle.step_torches(0.0, player.global_position)
		sfx.cues.clear()
		return item

var game := Scene.new()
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
	root.add_child(game)
	await physics_frame
	await process_frame
	for id: String in START:
		if not game.items.has(id):
			continue
		if game.items[id].kind == Kind.PORTAL:
			await _ride(id)
		else:
			await _collect(id)
	await _interrupt()
	game.free()
	await process_frame
	print("Journey FX: %d/%d checks passed" % [checks - failed, checks])
	quit(1 if failed else 0)

func _frames(seconds: float) -> int:
	return maxi(1, roundi(seconds / root.get_process_delta_time()))

func _ride(id: String) -> void:
	var item := game.position_at(id)
	var fx := game.fx
	var count := game.arrivals
	var origin := game.player.global_position
	var dest: Vector3 = item.payload.dest
	fx.travel(item, origin, dest)
	fx.travel(item, origin, origin)
	_expect(fx.travelling and fx._overlay.visible and not game.hud.visible and not game.cam_director.is_processing(),
		id + ": camera and overlay taken once")
	var moved := false
	var in_frame := true
	var mechanism := false
	var motion := 0.0
	var first_eye := game.cam_director.camera.global_position
	var hand := game.player_rig.socket_weapon_r.position
	for frame in _frames(6.50):
		await process_frame
		if not fx.travelling:
			break
		var foot := game.player.global_position
		var eye := game.cam_director.camera
		in_frame = in_frame and eye.is_position_in_frustum(foot + Vector3.UP * 1.13)
		motion = maxf(motion, game.player_rig.socket_weapon_r.position.distance_to(hand))
		if not game.castle.visible:
			moved = moved or (foot.distance_to(origin) > 0.6 and foot.distance_to(dest) > 0.6)
			if id == "portal_well":
				mechanism = mechanism or fx._shaft.line.scale.y > 3.0
			elif id in ["portal_future", "portal_postern"]:
				mechanism = mechanism or game.player_rig._pose == "run"
			else:
				mechanism = mechanism or (fx._shaft.car.global_position.distance_to(foot) < 0.07
					and absf(fx._shaft.wheels[0].rotation.z) > 0.25)
	_expect(not fx.travelling, id + ": ends without input")
	fx.skip()
	_expect(in_frame and moved and mechanism and motion > 0.20, id + ": framed actor, hand and working transport")
	_expect(game.arrivals == count + 1 and game.player.global_position == dest and game.player.get_parent() == game,
		id + ": one arrival, full destination and unchanged ownership")
	_expect(game.castle.visible and game.hud.visible and not fx._overlay.visible and not fx._shaft
		and game.cam_director.is_processing() and game.cam_director.camera.global_position.distance_to(first_eye) > 1.0,
		id + ": hand-off restores the world and follow lens")
	_expect(game.sfx.cues.count("travel_start") == 1 and game.sfx.cues.count("travel_arrive") == 1,
		id + ": exactly one start and end cue")

func _collect(id: String) -> void:
	var item := game.position_at(id)
	var fx := game.fx
	var count := game.arrivals
	fx.collect(item)
	item.mark_consumed()
	_expect(not fx.travelling and game.player.exploration_enabled and fx._loot.size() == 1
		and not item.visual_node.visible, id + ": non-blocking visual copy")
	var loot := fx._loot[0]
	for i in _frames(0.63 if item.kind == Kind.CHEST else 0.32):
		await process_frame
	if item.kind == Kind.CHEST:
		_expect(loot.lid.rotation.x < -1.1 and loot._lamp.light_energy > 0.4 and game.sfx.cues == ["chest_open", "coin"],
			"Chest hinge opens before the last coin cue")
	elif item.kind == Kind.POTION:
		_expect(loot.prop.position.y > 0.45 and game.sfx.cues == ["potion_pickup"], "Vial lifts with its own sound")
	else:
		# The dummy RenderingServer returns identity for MultiMesh readback.
		# Sample the same transforms sent to the GPU, then move the target.
		var hand := loot.to_local(game.player_rig.casting_hand())
		var toss := FX.Loot.coin_pose(0, loot.age - 0.055, hand, false)
		var catch := FX.Loot.coin_pose(0, 0.70, hand + Vector3.RIGHT, false)
		_expect(loot.coins.instance_count >= 8 and toss.origin.y > 0.8 and toss.basis != Basis.IDENTITY
			and catch.origin.is_equal_approx(hand + Vector3.RIGHT) and game.sfx.cues == ["coin"],
			"Individual spinning coins leave the pile and track a moving hand")
	for i in _frames(2.07):
		if i < _frames(0.30):
			game.player.step_movement(root.get_process_delta_time(), Vector2.RIGHT, false, 0.0)
			game.player_rig.set_locomotion(game.player.move_speed_ratio)
		await process_frame
	_expect(game.player.global_position.distance_to(START[id]) > 0.5 and fx._loot.is_empty()
		and not is_instance_valid(loot) and game.arrivals == count, id + ": independent movement and cleanup")

func _touch(index: int, point: Vector2, down: bool, cancelled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = down
	event.canceled = cancelled
	root.push_input(event, true)

func _interrupt() -> void:
	var item := game.position_at("portal_well")
	var fx := game.fx
	var count := game.arrivals
	fx.travel(item, game.player.global_position, item.payload.dest)
	for i in _frames(1.43):
		await process_frame
	var center := fx._skip_button.get_global_rect().get_center()
	_touch(4, center, true)
	_touch(4, center, false, true)
	_expect(fx.travelling, "A cancelled touch cannot commit a skip")
	_touch(2, center, true)
	_touch(3, center, true)
	_touch(3, center, false)
	_expect(fx.travelling, "The second finger does not own skip")
	_touch(2, center, false)
	_expect(not fx.travelling and game.arrivals == count + 1 and game.player.global_position == item.payload.dest,
		"Touch release skips synchronously in the shaft")
	fx.skip()
	item = game.position_at("portal_elevator_up")
	fx.travel(item, game.player.global_position, item.payload.dest)
	for i in _frames(1.5):
		await process_frame
	fx.clear()
	fx.clear()
	_expect(game.arrivals == count + 1 and not fx.travelling and not fx._shaft and game.castle.visible
		and game.cam_director.is_processing(), "Clearing an active ride is silent, idempotent and immediate")
	fx.collect(game.items.gold_entry_1)
	fx.collect(game.items.pot_entry_1)
	_expect(fx._loot.size() == 2, "Independent pickups may overlap")
	game.hud.blocked = true
	await process_frame
	await process_frame
	_expect(fx._loot.is_empty() and not fx.is_processing(), "No second coin sound or camera insert under a menu")
