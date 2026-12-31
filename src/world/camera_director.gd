class_name EBCameraDirector
extends Node3D

## Seamlessly blends between:
##  - Third-person SpringArm exploration follow behind knight
##  - Encounter-specific shoulder, elevation, lens and follow-through
##  - A closer view during openings and boss pressure
##  - Dramatic 2/3 HP & 1/3 HP mid-battle cutscene low-angle sweeps
##  - Tight Clash / Stab / 0 HP Death Execution camera orbits + combat trauma shake

enum CamMode { EXPLORE, DUEL, DUEL_ZOOMED, CLASH_ZOOM, CUTSCENE, EXECUTION }

const DUEL_DISTANCE := 2.65
const Family := EBTypes.EnemyArchetype

## In the fighters' frame, +X is the sword shoulder, +Z is behind the hero.
## Keep the same shoulder through the entire fight (including the inserts).
class Shot:
	var eye: Vector3
	var lens: float
	var aim: float
	var bank: float

	func _init(offset: Vector3, fov: float, focus_height: float, roll: float) -> void:
		eye = offset
		lens = fov
		aim = focus_height
		bank = deg_to_rad(roll)

	func offset(away: Vector3) -> Vector3:
		return away * eye.z + Vector3.UP.cross(away) * eye.x + Vector3.UP * eye.y

	func push(away: Vector3) -> Vector3:
		# Move off the shield edge for the counter, never through the hero.
		return Vector3.UP.cross(away) * signf(eye.x) * 0.12 - away * 0.25 + Vector3.UP * (1.52 - eye.y) * 0.22

var camera: Camera3D = null
var _spring_pivot: Node3D = null
var _spring_arm: SpringArm3D = null
var _eye_ray := PhysicsRayQueryParameters3D.new()
var _follow_target: Node3D = null
var _snap_next := false

var mode: int = CamMode.EXPLORE
var yaw: float = 0.0
var pitch: float = -0.24
var cutscene_speed := 1.0
var stab_focus := false
var break_focus := false
var duel_stage := 1

var _duel_cam_pos: Vector3 = Vector3.ZERO
var _duel_look_at: Vector3 = Vector3.ZERO
var _duel_fov := 46.0
var _duel_bank := 0.0
var _bank := 0.0
var _duel_key: SpotLight3D
var _zoom_cam_pos: Vector3 = Vector3.ZERO
var _zoom_look_at: Vector3 = Vector3.ZERO
var _clash_cam_pos: Vector3 = Vector3.ZERO
var _clash_look_at: Vector3 = Vector3.ZERO
var _cutscene_center: Vector3 = Vector3.ZERO
var _cutscene_fwd: Vector3 = Vector3.FORWARD
var _cutscene_right: Vector3 = Vector3.RIGHT
var _cutscene_height: float = 2.0
var _cutscene_clock: float = 0.0

var _shake_trauma: float = 0.0
var _shake_phase: float = 0.0
var _blend_speed: float = 7.5

func _ready() -> void:
	_spring_pivot = Node3D.new()
	add_child(_spring_pivot)

	_spring_arm = SpringArm3D.new()
	_spring_arm.spring_length = 4.2
	_spring_arm.collision_mask = 1
	_spring_arm.margin = 0.25
	_spring_pivot.add_child(_spring_arm)

	camera = Camera3D.new()
	camera.fov = 54.0
	camera.near = 0.1
	camera.far = 180.0
	camera.current = true
	add_child(camera)

	# Moonlit steel specular rim fill riding with camera so realistic plate armor gleams vividly!
	var rim := OmniLight3D.new()
	rim.light_color = Color(0.80, 0.88, 1.0)
	rim.light_energy = 2.1
	rim.omni_range = 15.0
	rim.shadow_enabled = false
	rim.position = Vector3(0.6, 0.9, -0.4)
	camera.add_child(rim)

	# A soft key from the weapon side makes the palm readable even under
	# a dungeon ceiling. It stays fixed in the room during camera movement.
	_duel_key = SpotLight3D.new()
	_duel_key.light_color = Color(1.0, 0.90, 0.78)
	_duel_key.spot_angle = 51.0
	_duel_key.spot_range = 7.0
	_duel_key.visible = false
	add_child(_duel_key)

func attach_player(player: Node3D) -> void:
	_follow_target = player
	_spring_arm.clear_excluded_objects()
	_eye_ray.collision_mask = _spring_arm.collision_mask
	_eye_ray.exclude = []
	if player is CollisionObject3D:
		_spring_arm.add_excluded_object(player.get_rid())
		_eye_ray.exclude = [player.get_rid()]
	yaw = 0.0
	pitch = -0.22
	_snap_explore()

func _snap_explore() -> void:
	if _follow_target == null:
		return
	_snap_next = true
	_process(0.0)

func apply_look_delta(delta: Vector2, invert_y: bool = false) -> void:
	if mode != CamMode.EXPLORE:
		return
	yaw -= delta.x * 0.0055
	var y_sign: float = 1.0 if invert_y else -1.0
	pitch = clampf(pitch + delta.y * 0.0045 * y_sign, -0.78, 0.36)

static func measure_spacing(hero: EBSkinnedRig, foe: EBSkinnedRig) -> float:
	if not foe:
		return DUEL_DISTANCE
	var gap := clampf(1.76 + (hero.blade_tip.position.length() - 0.80) * 0.52, 1.65, 2.12)
	if foe.archetype == EBTypes.EnemyArchetype.POLEARM:
		gap = maxf(gap, 2.14)
	elif foe.archetype == EBTypes.EnemyArchetype.HEAVY_SHIELD:
		gap = maxf(gap, 1.90)
	return lerpf(gap, DUEL_DISTANCE, smoothstep(2.25, 3.10, foe.rig_height))

## Compose once in local space for both the collision probes and actual lens.
## First select the fighting style, then accommodate specific sightlines: the
## high gallery, the dark cells, the open bridge and the two ends of the hall.
static func _shot(enemy: Dictionary, height: float, spacing: float) -> Shot:
	var giant := smoothstep(2.22, 3.45, height)
	var shot: Shot
	match str(enemy.get("id", "")):
		"skeleton_knight":
			shot = Shot.new(Vector3(-1.82, 2.20, 1.45), 41.0, 0.53, -1.2)
		"inferno_paladin":
			shot = Shot.new(Vector3(2.22, 1.33, 1.46), 42.0, 0.60, 1.8)
		"feral_troll":
			shot = Shot.new(Vector3(-2.30, 0.78, 1.19), 53.5, 0.70, -3.2)
		"the_dark_knight":
			shot = Shot.new(Vector3(-1.66, 1.83, 1.50), 39.5, 0.63, -2.0)
		"the_god_king":
			shot = Shot.new(Vector3(1.47, 1.15, 1.53), 42.0, 0.70, 0.0)
		_:
			match int(enemy.get("archetype", Family.SWORD_SHIELD)):
				Family.DUAL_BLADE:
					shot = Shot.new(Vector3(1.65, 1.48, 1.08), 42.5, 0.65, 2.5)
				Family.POLEARM:
					shot = Shot.new(Vector3(-2.12, 2.52, 1.81), 41.5, 0.56, -1.6)
				Family.HEAVY_SHIELD:
					shot = Shot.new(Vector3(2.47, 1.60, 1.44), 43.0 + 6.0 * giant, 0.63, -2.3)
				Family.GIANT_TITAN:
					shot = Shot.new(Vector3(1.68, 0.95, 1.42), 47.5 + 7.0 * giant, 0.72, 2.6)
				_:
					shot = Shot.new(Vector3(1.82, 1.80, 1.56), 41.5 + 12.0 * giant, 0.61, 0.0)
	# Long player weapons move the fighters apart. Split the difference
	# between their two distances from the camera.
	shot.eye.z += 0.5 * (lerpf(1.81, DUEL_DISTANCE, giant) - spacing)
	return shot

## Entering from an arbitrary side of a bridge, gate or pillar can put the
## camera outside the room. Choose the closest clear angle once, at entry.
func duel_position(approach: Vector3, enemy_pos: Vector3, enemy_height: float, spacing := DUEL_DISTANCE, enemy: Dictionary = {}) -> Vector3:
	var away := (approach - enemy_pos).slide(Vector3.UP)
	away = away.normalized() if away.length_squared() > 0.04 else Vector3.BACK
	var shot := _shot(enemy, enemy_height, spacing)
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	if _follow_target is CollisionObject3D:
		ray.exclude = [_follow_target.get_rid()]
	var fallback := Vector3.INF
	for angle in [0, 20, -20, 40, -40, 60, -60, 90, -90, 120, -120, 150, -150, 180]:
		var dir := away.rotated(Vector3.UP, deg_to_rad(angle))
		var spot := enemy_pos + dir * spacing
		ray.from = spot + Vector3.UP * 0.5
		ray.to = spot - Vector3.UP * 0.16
		if space.intersect_ray(ray).is_empty():
			continue
		ray.from = enemy_pos + Vector3.UP * 0.82
		ray.to = spot + dir * 0.43 + Vector3.UP * 0.82
		if not space.intersect_ray(ray).is_empty():
			continue
		if not fallback.is_finite():
			fallback = spot
		var eye := spot + shot.offset(dir)
		var clear := true
		for viewpoint: Vector3 in [eye, eye + shot.push(dir)]:
			ray.from = enemy_pos + Vector3.UP * (enemy_height * 0.60)
			ray.to = viewpoint + ray.from.direction_to(viewpoint) * 0.25
			if not space.intersect_ray(ray).is_empty():
				clear = false
				break
			ray.from = spot + Vector3.UP * 1.15
			if not space.intersect_ray(ray).is_empty():
				clear = false
				break
		if clear:
			return spot
	return fallback if fallback.is_finite() else enemy_pos + away * spacing

## Separate the player's blade from the opponent's face. Reserve the space
## above the opponent's weapon for the windup, below the fixed HUD.
func enter_duel(player_pos: Vector3, enemy_pos: Vector3, enemy_height := 2.2, weapon_length := 1.1, enemy: Dictionary = {}) -> void:
	var to_enemy: Vector3 = (enemy_pos - player_pos)
	to_enemy.y = 0.0
	if to_enemy.length_squared() < 0.01:
		to_enemy = Vector3(0.0, 0.0, -1.0)
	var fwd: Vector3 = to_enemy.normalized()
	var shot := _shot(enemy, enemy_height, to_enemy.length())
	var side := fwd.cross(Vector3.UP) * signf(shot.eye.x)

	var giant := smoothstep(2.22, 3.45, enemy_height)
	var reach := clampf(weapon_length - enemy_height * 0.56, 0.0, 1.0)
	_duel_cam_pos = player_pos + shot.offset(-fwd)
	# Split their bearings, not their world positions. The nearer actor takes
	# up much more of the frame, particularly from a low or very close eye.
	var across := absf(shot.eye.x)
	var depth := shot.eye.z + to_enemy.length()
	var bearing := lerpf(atan2(across, depth), atan2(across, shot.eye.z), 0.42)
	var aim := enemy_height * shot.aim + reach * 0.16
	_duel_look_at = enemy_pos - side * (tan(bearing) * depth - across) + Vector3.UP * aim
	_duel_fov = shot.lens + 3.0 * reach
	_duel_bank = shot.bank
	_zoom_cam_pos = _duel_cam_pos + shot.push(-fwd)
	# Moving closer crops the top of an overhead windup first. Keep the
	# attack hand and first part of the weapon below the status strip.
	_zoom_look_at = _duel_look_at.lerp(enemy_pos + Vector3.UP * aim, 0.12) + Vector3.UP * enemy_height * 0.08
	duel_stage = 1
	break_focus = false
	stab_focus = false
	_shake_trauma = 0.0

	_duel_key.light_energy = 4.2 + giant * 2.8
	_duel_key.look_at_from_position(enemy_pos - fwd * 2.25 - side * 1.5 + Vector3.UP * (enemy_height + 0.48),
		enemy_pos + Vector3.UP * (enemy_height * 0.61))
	_duel_key.visible = true

	var mid: Vector3 = player_pos.lerp(enemy_pos, 0.5)
	var tall := smoothstep(2.12, 2.75, enemy_height)
	_clash_cam_pos = mid + side * (2.44 + 1.08 * tall) - fwd * 0.24 + Vector3.UP * (1.56 + 0.28 * tall)
	_clash_look_at = mid + Vector3.UP * (1.43 + 0.27 * tall)

	_cutscene_center = enemy_pos
	_cutscene_fwd = fwd
	_cutscene_right = side
	_cutscene_height = enemy_height
	mode = CamMode.DUEL

func set_duel_zoomed(zoomed: bool) -> void:
	if mode == CamMode.EXPLORE:
		return
	mode = CamMode.DUEL_ZOOMED if zoomed else CamMode.DUEL

func set_clash_zoom(active: bool) -> void:
	if mode == CamMode.EXPLORE:
		return
	mode = CamMode.CLASH_ZOOM if active else CamMode.DUEL

## Dramatic 2/3 HP & 1/3 HP mid-battle cutscene low-angle sweep around the enemy!
func enter_mid_battle_cutscene(enemy_pos: Vector3, enemy_height: float = 2.2) -> void:
	_cutscene_center = enemy_pos
	_cutscene_height = enemy_height
	_cutscene_clock = 0.0
	mode = CamMode.CUTSCENE

## Dramatic 0 HP Death Execution low-angle orbit!
func enter_execution_camera(enemy_pos: Vector3, enemy_height: float = 2.2) -> void:
	_cutscene_center = enemy_pos
	_cutscene_height = enemy_height
	_cutscene_clock = 0.0
	mode = CamMode.EXECUTION

func return_to_duel() -> void:
	cutscene_speed = 1.0
	stab_focus = false
	break_focus = false
	mode = CamMode.DUEL

func return_to_explore() -> void:
	cutscene_speed = 1.0
	stab_focus = false
	break_focus = false
	mode = CamMode.EXPLORE
	_duel_key.visible = false

func add_shake(amount: float) -> void:
	_shake_trauma = clampf(_shake_trauma + amount, 0.0, 1.0)

func _process(dt: float) -> void:
	if _follow_target == null:
		return

	_shake_trauma = maxf(0.0, _shake_trauma - dt * 2.5)
	_shake_phase += dt * 44.0
	var shake_mag: float = _shake_trauma * _shake_trauma * 0.24
	var shake_off := Vector3(
		sin(_shake_phase * 1.3) * shake_mag,
		cos(_shake_phase * 1.7) * shake_mag,
		0.0
	)

	var desired_pos: Vector3
	var desired_look: Vector3
	var desired_fov: float = 54.0
	var desired_bank := 0.0
	var relocated := false

	match mode:
		CamMode.EXPLORE:
			var pivot := _follow_target.global_position + Vector3(0.0, 1.78, 0.0)
			# A portal changes rooms instantly. Neither the old camera position
			# nor the previous physics frame's spring length is valid there.
			relocated = _snap_next or pivot.distance_to(_spring_pivot.global_position) > _spring_arm.spring_length
			_snap_next = false
			_spring_pivot.global_position = pivot
			_spring_pivot.rotation = Vector3(pitch, yaw, 0.0)
			var arm_len := _spring_arm.spring_length if relocated or _spring_arm.get_hit_length() <= 0.0 else maxf(0.25, _spring_arm.get_hit_length())
			desired_pos = _spring_arm.to_global(Vector3(0.30, 0.12, arm_len))
			desired_look = _follow_target.global_position + Vector3(0.0, 1.48, 0.0) + Vector3(-sin(yaw), 0.0, -cos(yaw)) * 1.5
			desired_fov = 56.0
		CamMode.CLASH_ZOOM:
			desired_pos = _clash_cam_pos
			desired_look = _clash_look_at
			# The lens holds vertical FOV. On a narrower viewport, preserve
			# horizontal room for both heads, including a longer polearm stance.
			var screen := get_viewport().get_visible_rect().size
			var half_span := (desired_look - _cutscene_center).slide(Vector3.UP).length() + 0.26
			var half_height := half_span * screen.y / maxf(1.0, screen.x)
			desired_fov = clampf(2.0 * rad_to_deg(atan2(half_height, desired_pos.distance_to(desired_look))), 42.0, 68.0)
		CamMode.CUTSCENE:
			_cutscene_clock += dt * cutscene_speed
			# Stay on the open shoulder. Passing through zero azimuth puts
			# the camera directly behind the player's back and shield.
			var t := smoothstep(0.0, 1.48, _cutscene_clock)
			if duel_stage == 3:
				t = 1.0 - t
			var ang := lerpf(0.72, 1.35, t)
			var dist := maxf(2.75, _cutscene_height * 1.18)
			var radial := (-_cutscene_fwd * cos(ang) + _cutscene_right * sin(ang)).normalized()
			desired_pos = _cutscene_center + radial * dist + Vector3.UP * lerpf(_cutscene_height * 0.33, _cutscene_height * 0.65, t)
			desired_look = _cutscene_center + _cutscene_fwd * 0.27 + Vector3.UP * (_cutscene_height * 0.70)
			desired_bank = _duel_bank * 1.7
			desired_fov = 48.0
		CamMode.EXECUTION:
			_cutscene_clock += dt
			var fallen := smoothstep(0.22, 1.12, _cutscene_clock)
			var ang := 0.92 + minf(0.74, _cutscene_clock * 0.60)
			var radial := (-_cutscene_fwd * cos(ang) + _cutscene_right * sin(ang)).normalized()
			var center := _cutscene_center - _cutscene_fwd * (0.70 - 0.76 * fallen)
			var lift := clampf(_duel_cam_pos.y - _cutscene_center.y, 1.10, 1.95)
			desired_pos = center + radial * maxf(3.20, _cutscene_height * 1.35) + Vector3.UP * lerpf(lift, 2.30, fallen)
			desired_look = center + Vector3.UP * lerpf(_cutscene_height * 0.61, 0.77, fallen)
			desired_fov = 48.0
		_:
			# No sway or per-move tracking during tells. Only move in when
			# the player has an opening; reframe after the stage inserts.
			var push := 1.0 if break_focus or mode == CamMode.DUEL_ZOOMED else 0.28 * (duel_stage - 1)
			desired_pos = _duel_cam_pos.lerp(_zoom_cam_pos, push)
			desired_look = _duel_look_at.lerp(_zoom_look_at, 0.18 if break_focus else push)
			desired_bank = _duel_bank * (1.0 + 0.55 * push)
			desired_fov = _duel_fov - 2.5 * push
			var screen := get_viewport().get_visible_rect().size
			desired_fov += 5.0 * (1.0 - smoothstep(1.30, 1.70, screen.aspect()))

	if stab_focus and mode in [CamMode.DUEL, CamMode.DUEL_ZOOMED]:
		var chest := _cutscene_center + Vector3.UP * (_cutscene_height * 0.65)
		desired_look = desired_look.lerp(chest, 0.48)
		desired_fov -= 5.0
	var k: float = 1.0 if relocated else minf(1.0, dt * _blend_speed)
	var eye := camera.global_position.lerp(desired_pos + shake_off, k)
	# Check the interpolated, shaken eye too. A safe destination does not
	# guarantee a clear path through a doorway during an orbit or close-up.
	if mode == CamMode.EXPLORE:
		_eye_ray.from = _spring_pivot.global_position
	elif mode == CamMode.CLASH_ZOOM:
		_eye_ray.from = _clash_look_at
	else:
		_eye_ray.from = _cutscene_center + Vector3.UP * (_cutscene_height * 0.60)
	_eye_ray.to = eye
	var wall := get_world_3d().direct_space_state.intersect_ray(_eye_ray)
	if not wall.is_empty():
		eye = wall.position + eye.direction_to(_eye_ray.from) * _spring_arm.margin
	camera.global_position = eye
	var target_xform: Transform3D = camera.global_transform.looking_at(desired_look, Vector3.UP)
	var gaze := -camera.global_transform.basis.slerp(target_xform.basis, k).z
	if absf(gaze.y) < 0.9999:
		camera.look_at(eye + gaze, Vector3.UP)
		_bank = lerpf(_bank, desired_bank, k)
		camera.rotate_object_local(Vector3.BACK, _bank)
	camera.fov = lerpf(camera.fov, desired_fov, k)
