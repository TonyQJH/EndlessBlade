extends Node

## Presentation only. The caller has already committed this trip or pickup
## and owns exploration input. There are no timers, deferred arrivals, save
## writes or changes to the player's parent.
signal arrived

const UI := preload("res://src/ui/citadel_style.gd")
const Works := preload("res://src/world/journey_works.gd")
const Shaft := preload("res://src/world/journey_shaft.gd")
const Pose := preload("res://src/world/journey_pose.gd")
const Loot := preload("res://src/world/journey_loot.gd")
const Route := Works.Route
const Kind := EBInteractable.Kind

var travelling := false
var _game: Node
var _player: EBPlayerController
var _rig: EBSkinnedRig
var _castle: EBCastleMap
var _director: EBCameraDirector
var _camera: Camera3D
var _hud: CanvasLayer
var _overlay := CanvasLayer.new()
var _skip_button := SkipButton.new()
var _shaft: Shaft
var _id: String
var _route: int
var _origin: Vector3
var _destination: Vector3
var _port: Vector3
var _board: Vector3
var _exit: Vector3
var _start_turn: float
var _axis: float
var _first_eye: float
var _last_eye: float
var _end_yaw: float
var _elapsed := 0.0
var _approach: float
var _ride: float
var _walk_off: float
var _hud_visible: bool
var _castle_visible: bool
var _follow_enabled: bool
var _loot: Array[Loot] = []
var _featured: Loot
var _pickup_origin: Vector3
var _pickup_yaw: float
var _pickup_pitch: float
var _pickup_eye: float
var _attention := 0.0
var _lens := PickupLens.new()

class SkipButton:
	extends Button
	var finger := -1

	func _draw() -> void:
		for i in 2:
			var mid := Vector2(28 + i * 10, size.y * 0.5)
			draw_polyline(PackedVector2Array([mid + Vector2(-7, -9), mid, mid + Vector2(-7, 9)]),
				UI.GOLD, 3.0, true)

	func cancel() -> void:
		finger = -1
		modulate = Color.WHITE

	func _gui_input(event: InputEvent) -> void:
		# Mouse emulation is deliberately disabled on touch devices.
		if event is InputEventScreenTouch:
			accept_event()
			if event.pressed and finger == -1:
				finger = event.index
				modulate = UI.GOLD
			elif not event.pressed and finger == event.index:
				cancel()
				if not event.canceled and Rect2(Vector2.ZERO, size).has_point(event.position):
					pressed.emit()
		elif event is InputEventScreenDrag and event.index == finger:
			accept_event()
			modulate = UI.GOLD if Rect2(Vector2.ZERO, size).has_point(event.position) else Color.WHITE

## Restore the unmodified spring camera BEFORE the next follow update.
## This keeps the optional pickup insert out of the follow filter and
## prevents the camera from dragging the player when they start moving.
class PickupLens:
	extends Node
	var camera: Camera3D
	var base: Transform3D
	var fov: float

	func store(lens: Camera3D) -> void:
		camera = lens
		base = lens.global_transform
		fov = lens.fov
		set_process(true)

	func _process(_dt: float) -> void:
		restore()

	func restore() -> void:
		if is_instance_valid(camera):
			camera.global_transform = base
			camera.fov = fov
			camera = null
		set_process(false)

func setup(game: Node) -> void:
	_game = game
	_player = game.player
	_rig = game.player_rig
	_castle = game.castle
	_director = game.cam_director
	_camera = _director.camera
	_hud = game.get("hud") as CanvasLayer
	# Both the normal pose and the spring camera precede this overlay.
	# The main scene still projects its markers after it.
	process_priority = 1
	set_process(false)
	add_child(_lens)
	_lens.process_priority = 0
	_lens.set_process(false)
	_overlay.layer = 9
	_overlay.hide()
	add_child(_overlay)
	_skip_button.name = "SkipJourney"
	_skip_button.theme = UI.theme()
	_skip_button.theme_type_variation = UI.ACTION
	_skip_button.text = "跳过" if UI.theme().default_font.has_char("跳".unicode_at(0)) else "SKIP"
	_skip_button.accessibility_name = "跳过"
	_skip_button.focus_mode = Control.FOCUS_NONE
	_skip_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_skip_button.custom_minimum_size = Vector2(168, 84)
	_skip_button.add_theme_font_size_override("font_size", 27)
	_overlay.add_child(_skip_button)
	_skip_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_skip_button.pressed.connect(skip)
	get_viewport().size_changed.connect(_fit_skip)
	_fit_skip()

func _fit_skip() -> void:
	var inset := Vector2(42, 33)
	if OS.has_feature("mobile"):
		var pixels := Vector2(DisplayServer.window_get_size())
		var safe := Rect2(DisplayServer.get_display_safe_area()).intersection(Rect2(Vector2.ZERO, pixels))
		if safe.has_area():
			inset += Vector2(pixels.x - safe.end.x, safe.position.y) * get_viewport().get_visible_rect().size / pixels
	_skip_button.offset_right = -inset.x
	_skip_button.offset_left = -inset.x - _skip_button.custom_minimum_size.x
	_skip_button.offset_top = inset.y
	_skip_button.offset_bottom = inset.y + _skip_button.custom_minimum_size.y

func collect(it: EBInteractable) -> void:
	if travelling or it.kind not in [Kind.CHEST, Kind.GOLD_BAG, Kind.POTION]:
		return
	_lens.restore()
	var fx := Loot.new()
	add_child(fx)
	fx.build(it, _game.sfx)
	_loot.append(fx)
	_featured = fx
	_pickup_origin = _player.global_position
	_pickup_yaw = _director.yaw
	_pickup_pitch = _director.pitch
	_pickup_eye = _choose_view(_pickup_origin, fx.global_position, _pickup_yaw, true)
	_attention = 1.0 if _player.move_speed_ratio <= 0.08 else 0.0
	fx.advance(0.0, _rig, _game.sfx, true)
	set_process(true)

func travel(it: EBInteractable, origin: Vector3, destination: Vector3) -> void:
	if travelling:
		return
	_clear_loot()
	travelling = true
	_id = it.interact_id
	_route = Works.route(_id)
	_origin = origin
	_destination = destination
	_port = it.global_position
	_port.y = origin.y if _route == Route.PASSAGE else _port.y - (0.30 if _id == "portal_elevator_up" else 0.20)
	_board = _port + Vector3.UP * 0.054
	_exit = Works.landing(_id, destination)
	_axis = Works.bearing(_id)
	_start_turn = _rig.rotation.y
	_end_yaw = _arrival_yaw()
	_elapsed = 0.0
	_hud_visible = _hud and _hud.visible
	_castle_visible = _castle.visible
	_follow_enabled = _director.is_processing()
	_director.set_process(false)
	if _hud:
		_hud.hide()
	_overlay.show()
	if _route == Route.WELL:
		# The two roof posts run along the local Z axis of the well.
		# Approach the nearer of the two open sides, not through a post.
		var side := 1.0 if (origin - _port).rotated(Vector3.UP, -0.3).x >= 0 else -1.0
		var radial := Vector3.RIGHT.rotated(Vector3.UP, 0.3) * side
		_board = _port + radial * 0.89 + Vector3.UP * 0.49
		_axis = atan2(-radial.x, -radial.z)
		_exit.y += 1.06
	elif _route == Route.PASSAGE:
		_board = _port
		var into := (_port - origin).slide(Vector3.UP)
		_axis = (atan2(into.x, into.z) if into.length() > 0.08 else _start_turn) - PI * 0.5
	elif Works.RETURN_TRIP.has(_id):
		# Use the other landing's actual position. The saved arrival is
		# a walk away, outside the return portal's interaction radius.
		for other in _castle.interactables:
			if other.interact_id == Works.RETURN_TRIP[_id]:
				_exit = other.global_position
				_exit.y = destination.y - 0.046
				break
	var gap := _origin.distance_to(_board)
	_approach = 1.07 if _route == Route.WELL else 0.67 + minf(gap, 3.2) * 0.16
	match _route:
		Route.WELL: _ride = 1.72
		Route.PASSAGE: _ride = 1.38
		Route.SLUICE: _ride = 1.90
		Route.SHRINE: _ride = 2.31
		_: _ride = 2.12
	_walk_off = maxf(0.91, 0.40 + _exit.distance_to(_destination) * 0.248)
	var opening := 0.68 if _route == Route.WELL else _axis
	_first_eye = _choose_view(_origin, _port, opening, false)
	if _route == Route.WELL and origin.z >= _port.z:
		_first_eye = 0.10 # Profile view of the knee clearing the stone lip.
	_last_eye = _choose_view(_exit, _exit, _end_yaw, false)
	if _route == Route.SHRINE:
		# Behind these landings there is as little as 1.4 m of clearance.
		# Pass between the two fixed posts instead of orbiting through one.
		_last_eye = _end_yaw - 0.18
	_shaft = Shaft.new()
	add_child(_shaft)
	_shaft.rotation.y = _axis
	_shaft.build(_route)
	if _game.sfx.has_method("play_ui"):
		_game.sfx.play_ui("travel_start")
	set_process(true)
	_enter(0.0, 0.0)

func _arrival_yaw() -> float:
	match _id:
		"portal_altar_up": return -PI * 0.5 # The royal lift, not the back wall.
		"portal_dungeon_up": return -0.61
		"portal_waterlift": return 1.14
		"portal_waterlift_back": return 2.74
		"portal_return": return 2.03
		_: return _director.yaw if _route == Route.PASSAGE else 0.0

func _process(dt: float) -> void:
	if not travelling:
		if _hud and _hud.is_any_overlay_open():
			_clear_loot()
		else:
			_update_loot(dt)
		return
	var previous := _elapsed
	_elapsed += dt
	var exit_time := _approach + _ride
	if _elapsed >= exit_time + _walk_off:
		_finish(true)
		return
	if previous < _approach * 0.55 and _elapsed >= _approach * 0.55:
		_game.sfx.play("step", -10.0)
	if _elapsed < _approach:
		_enter(dt, _elapsed / _approach)
		return
	if previous < _approach:
		_castle.hide()
		if _route not in [Route.WELL, Route.PASSAGE]:
			_game.sfx.play("gate", -8.0, 0.025, 0.89 if _exit.y < _board.y else 1.04)
		else:
			_game.sfx.play("settle", -11.0, 0.02, 0.91)
	if _elapsed < exit_time:
		_cross(dt, (_elapsed - _approach) / _ride)
		return
	if previous < exit_time:
		_shaft.chamber.hide()
		_castle.visible = _castle_visible
		_castle.step_torches(0.0, _destination)
		_director.yaw = _end_yaw
		_director.pitch = -0.22
		if _route != Route.WELL:
			_game.sfx.play("step_alt" if _route == Route.PASSAGE else "heavy_land", -10.0, 0.02, 0.94)
	var elapsed := _elapsed - exit_time
	var beat := _walk_off * (0.36 if _route == Route.WELL else 0.56)
	if elapsed - dt < beat and elapsed >= beat:
		_game.sfx.play("heavy_land" if _route == Route.WELL else "step_alt", -9.0)
	_leave(dt, elapsed / _walk_off)

func _enter(dt: float, t: float) -> void:
	var well := _route == Route.WELL
	var u := smoothstep(0.04, 0.95, t)
	var foot := _origin.lerp(_board, u)
	var toward := _port - _origin
	var heading := atan2(toward.x, toward.z) if toward.slide(Vector3.UP).length() > 0.08 else _start_turn
	var turn := lerp_angle(_start_turn, heading, smoothstep(0.0, 0.28, t))
	if well:
		var radial := (_origin - _port).slide(Vector3.UP)
		var side := (_board - _port).slide(Vector3.UP)
		var angle := lerp_angle(heading, _axis, smoothstep(0.0, 0.68, t))
		var hop := smoothstep(0.66, 1.0, t)
		var distance := lerpf(radial.length(), 1.24, smoothstep(0.02, 0.68, t))
		foot = _port + Vector3.FORWARD.rotated(Vector3.UP, angle) * lerpf(distance, side.length(), hop)
		foot.y = lerpf(_origin.y, _board.y, hop)
		turn = lerp_angle(_start_turn, angle, smoothstep(0.0, 0.38, t))
	elif _route != Route.PASSAGE:
		turn = lerp_angle(turn, _axis + 0.21, smoothstep(0.48, 1.0, t))
	_player.global_position = foot
	_rig.rotation.y = turn
	var walking := _origin.distance_to(_board) > 0.45 and t < (0.61 if well else 0.80)
	_rig.set_locomotion(0.56 if walking else 0.0)
	if well:
		var weight := smoothstep(0.32, 0.87, t)
		var hand := Pose.new().rappel(_rig, dt, (t - 1.0) * 0.39, weight, 0.0)
		var anchor := _port + Vector3.UP * 2.12
		var knot := (_port + Vector3.UP * 1.12).lerp(hand, weight)
		_shaft.rope(anchor, knot, t * 6.0, 0.48 + 0.56 * weight)
	elif _route != Route.PASSAGE:
		Pose.new().ride(_rig, dt, (t - 1.0) * 0.32, _exit.y < _board.y, smoothstep(0.59, 1.0, t))
	var focus := foot.lerp(_port, 0.36) + Vector3.UP * (1.11 if well else 1.03)
	var pan := 0.14 * (u - 0.5) if _director.cinematic_camera else 0.0
	var distance := 3.50 + 0.37 * foot.distance_to(_port)
	var eye := focus + Vector3(0, 1.19 - 0.57 * u, distance).rotated(Vector3.UP, _first_eye + pan)
	_frame(_safe_eye(foot, eye), focus, 48.0)

func _cross(dt: float, t: float) -> void:
	var well := _route == Route.WELL
	var walking := _route == Route.PASSAGE
	var down := _exit.y < _board.y
	var u := smoothstep(0.0, 1.0, t)
	var travel_t := 0.66 * t + 0.34 * t * t if well else u
	var foot := _board.lerp(_exit, travel_t)
	var active := sin(t * PI)
	var local := Basis(Vector3.UP, _axis)
	_shaft.move(foot, clampf(foot.y - _board.y, -10.0, 10.0), t)
	_rig.set_locomotion(0.8 if walking else 0.0)
	_rig.rotation.y = _axis + (PI * 0.5 if walking else 0.21 - 0.39 * u)
	_player.global_position = foot
	if well:
		_player.global_position += local.x * (0.18 * sin(t * TAU) * active)
		var hand := Pose.new().rappel(_rig, dt, t, 1.0, 0.0)
		var anchor := foot + Vector3.UP * (2.90 + _board.y - foot.y) + local.z * 0.14
		_shaft.rope(anchor, hand, t * 10.2, 2.92, local.z * 0.72 - local.x * 0.25)
	elif not walking:
		Pose.new().ride(_rig, dt, t, down, 1.0)
	var sign_y := -1.0 if down else 1.0
	var pan := (0.55 - u * 1.00) * sign_y
	var height := 1.52 + sign_y * (0.78 - 1.55 * u)
	var distance := 3.71 - 0.43 * active
	var aim := 1.08 + 0.13 * active
	if well:
		pan = 0.51 - 0.89 * u
		height = 0.62 + 1.75 * u
		distance -= 0.22
	elif walking:
		pan = 0.38 - u * 0.78
		height = 1.65 - 0.56 * active
	if not _director.cinematic_camera:
		pan = 0.24
		height = 1.5
		distance = 3.85
	var eye := foot + local * Vector3(0, height, distance).rotated(Vector3.UP, pan)
	_frame(eye, foot + Vector3.UP * aim, 50.0 if well else 47.5)

func _leave(dt: float, t: float) -> void:
	var well := _route == Route.WELL
	var u := smoothstep(0.035, 0.95, t)
	var delta := _destination - _exit
	var gap := delta.slide(Vector3.UP).length()
	var stride := lerpf(u, clampf((t - 0.06) / 0.86, 0.0, 1.0), 0.56)
	var walk := atan2(delta.x, delta.z) if gap > 0.05 else _end_yaw + PI
	_rig.rotation.y = lerp_angle(walk, _end_yaw + PI, smoothstep(0.69, 1.0, t))
	_player.global_position = _exit.lerp(_destination, stride)
	if well:
		var drop := minf(1.0, t / 0.36)
		_player.global_position = _exit.lerp(_destination, drop * drop)
		var release := smoothstep(0.11, 0.35, t)
		var hand := Pose.new().rappel(_rig, dt, 1.0 + 0.27 * drop, 1.0 - release, release)
		var anchor := _destination + Vector3.UP * 5.18
		var knot := hand.lerp(anchor + Vector3.RIGHT * (0.61 * sin(PI * release)), smoothstep(0.13, 0.61, t))
		_shaft.rope(anchor, knot, t * 10.0, 1.78 * (1.0 - smoothstep(0.35, 0.69, t)))
		var recoil := smoothstep(0.28, 0.43, t) * (1.0 - smoothstep(0.49, 0.95, t))
		Pose.new().land(_rig, dt, recoil)
	else:
		_rig.set_locomotion((0.76 if gap > 4 else 0.54) if t < 0.87 and gap > 0.1 else 0.0)
		Pose.new().ride(_rig, dt, 0.89 + t * 0.41, _exit.y < _board.y, 1.0 - smoothstep(0.0, 0.25, t))
	_shaft.landing(_destination if well else _exit, (t - 0.36) / 0.59 if well else t * 2.7)
	# Sample the actual spring eye at the new floor, including wall probes,
	# then give it the shot before releasing input. A skip uses the same eye.
	_director._place_camera(0.0, true)
	var follow := _camera.global_transform
	var foot := _player.global_position
	var blend := smoothstep(0.25 if well else 0.08, 0.985, t)
	var yaw := lerp_angle(_last_eye, _end_yaw, blend)
	var close := 1.0 - smoothstep(0.04, 0.46, t) if _route == Route.SHRINE else 0.0
	var eye := foot + Vector3(0, 1.37 + close * 0.73, 3.08).rotated(Vector3.UP, yaw)
	var eased := _safe_eye(foot, eye.lerp(follow.origin, blend))
	_frame(eased, foot + Vector3.UP * (1.01 + 0.45 * close), 49.0)
	_camera.global_basis = _camera.global_basis.slerp(follow.basis, blend)
	_camera.fov = lerpf(_camera.fov, 56.0, blend)

func _frame(eye: Vector3, target: Vector3, lens: float) -> void:
	if eye.distance_squared_to(target) < 0.001 or absf(eye.direction_to(target).y) > 0.999:
		eye += Vector3.BACK * 0.28
	_camera.look_at_from_position(eye, target)
	var aspect := get_viewport().get_visible_rect().size.aspect()
	_camera.fov = lens + 4.0 * (1.0 - smoothstep(1.33, 1.77, aspect))

func _safe_eye(foot: Vector3, eye: Vector3) -> Vector3:
	var start := foot + Vector3.UP * 1.29
	var ray := PhysicsRayQueryParameters3D.create(start, eye, EBInteractable.WORLD_MASK)
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return eye
	return hit.position + eye.direction_to(start) * 0.23

func _choose_view(foot: Vector3, object: Vector3, facing: float, pickup: bool) -> float:
	var away := (foot - object).slide(Vector3.UP)
	var angle := facing
	if pickup and away.length_squared() > 0.09:
		angle = atan2(away.x, away.z)
	var selected := facing
	var best := -INF
	var center := foot.lerp(object, 0.36)
	var radius := 3.60 + foot.distance_to(object) * (0.24 if pickup else 0.37)
	for offset: float in [1.04, -1.04, 0.62, -0.62, 0.24, -0.24, 1.54, -1.54, 0.0]:
		var yaw := angle + offset
		var eye := center + Vector3(0, 2.24, radius).rotated(Vector3.UP, yaw)
		# The hall's portcullis flanks are close to the side lifts. Test
		# the sweep and both subjects rather than just the centre ray.
		var obstruction := 0.0
		for side: float in [-1.0, 1.0]:
			var edge := eye + Vector3.RIGHT.rotated(Vector3.UP, yaw) * (side * 0.52)
			obstruction = maxf(obstruction, edge.distance_to(_safe_eye(foot, edge)))
			obstruction = maxf(obstruction, edge.distance_to(_safe_eye(object, edge)))
		var preferred := 1.14 if pickup else 0.65
		var score := -obstruction - 0.45 * absf(absf(offset) - preferred) - 0.15 * absf(angle_difference(facing, yaw))
		if score > best:
			best = score
			selected = yaw
	return selected

func _update_loot(dt: float) -> void:
	for i in range(_loot.size() - 1, -1, -1):
		var effect := _loot[i]
		var latest := effect == _featured
		effect.advance(dt, _rig, _game.sfx, latest)
		if effect.age >= effect.duration:
			if latest:
				_featured = null
			_loot.remove_at(i)
			effect.free()
		elif latest and _director.cinematic_camera:
			_pickup_shot(effect, dt)
	set_process(not _loot.is_empty())

func _pickup_shot(effect: Loot, dt: float) -> void:
	var foot := _player.global_position
	var moving := foot.distance_to(_pickup_origin) > 0.15 or _player.move_speed_ratio > 0.1
	if moving or absf(_director.yaw - _pickup_yaw) + absf(_director.pitch - _pickup_pitch) > 0.025:
		_attention = maxf(0.0, _attention - dt * 5.9)
	var t := effect.age / effect.duration
	var weight := _attention * smoothstep(0.0, 0.27, t) * (1.0 - smoothstep(0.62, 1.0, t))
	if effect.kind != Kind.CHEST:
		weight *= 0.55
	if weight <= 0.001:
		return
	var pivot := foot.lerp(effect.global_position, 0.44)
	var from := _camera.global_position - pivot
	# Do not whip the camera around when the player uses a pickup behind
	# them. The coins themselves home to the current pose either way.
	var bearing := atan2(from.x, from.z)
	var yaw := bearing + clampf(angle_difference(bearing, _pickup_eye), -1.24, 1.24) * weight
	var radius := 3.02 + foot.distance_to(effect.global_position) * 0.24
	var dist := lerpf(from.slide(Vector3.UP).length(), radius, weight)
	var eye := pivot + Vector3(0, lerpf(from.y, 2.04, weight), dist).rotated(Vector3.UP, yaw)
	_lens.store(_camera)
	# Leave the reward text above the high arc from an open chest.
	var chest := effect.kind == Kind.CHEST
	_frame(_safe_eye(foot, eye), pivot + Vector3.UP * (1.09 if chest else 0.94), 46.5 if chest else 44.0)
	_camera.global_basis = _lens.base.basis.slerp(_camera.global_basis, smoothstep(0.0, 0.64, weight))
	_camera.fov = lerpf(_lens.fov, _camera.fov, weight)

func _clear_loot() -> void:
	_lens.restore()
	if not _loot.is_empty():
		for effect in _loot:
			effect.free()
		_loot.clear()
		_featured = null
		_rig._apply_pose_immediate()
	set_process(false)

func skip() -> void:
	if travelling:
		_finish(true)

func clear() -> void:
	if travelling:
		_finish(false)
	_clear_loot()

func _finish(notify: bool) -> void:
	travelling = false
	set_process(false)
	_skip_button.cancel()
	_overlay.hide()
	_shaft.free()
	_shaft = null
	_castle.visible = _castle_visible
	_player.global_position = _destination
	_rig.rotation.y = _end_yaw + PI
	_rig.set_locomotion(0.0)
	_rig._apply_pose_immediate()
	_castle.step_torches(0.0, _destination)
	_director.attach_player(_player)
	_director.yaw = _end_yaw
	_director._place_camera(0.0, true)
	_director.set_process(_follow_enabled)
	if _hud:
		_hud.visible = _hud_visible
	if notify:
		if _game.sfx.has_method("play_ui"):
			_game.sfx.play_ui("travel_arrive")
		arrived.emit()
