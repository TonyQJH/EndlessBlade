class_name EBCameraDirector
extends Node3D

## Seamlessly blends between:
##  - Third-person SpringArm exploration follow behind knight
##  - Authentic Infinity Blade I over-the-shoulder 1v1 combat framing
##  - God King Phase 2 intense zoomed duel framing
##  - Dramatic 2/3 HP & 1/3 HP mid-battle cutscene low-angle sweeps
##  - Tight Clash / Stab / 0 HP Death Execution camera orbits + combat trauma shake

enum CamMode { EXPLORE, DUEL, DUEL_ZOOMED, CLASH_ZOOM, CUTSCENE, EXECUTION }

var camera: Camera3D = null
var _spring_pivot: Node3D = null
var _spring_arm: SpringArm3D = null
var _follow_target: Node3D = null

var mode: int = CamMode.EXPLORE
var yaw: float = 0.0
var pitch: float = -0.24

var _duel_cam_pos: Vector3 = Vector3.ZERO
var _duel_look_at: Vector3 = Vector3.ZERO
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

func attach_player(player: Node3D) -> void:
	_follow_target = player
	yaw = 0.0
	pitch = -0.22
	_snap_explore()

func _snap_explore() -> void:
	if _follow_target == null:
		return
	_spring_pivot.global_position = _follow_target.global_position + Vector3(0.0, 1.78, 0.0)
	_spring_pivot.rotation = Vector3(pitch, yaw, 0.0)
	var target_pos: Vector3 = _spring_arm.to_global(Vector3(0.32, 0.12, _spring_arm.get_hit_length()))
	camera.global_position = target_pos
	camera.look_at(_follow_target.global_position + Vector3(0.0, 1.48, 0.0), Vector3.UP)

func apply_look_delta(delta: Vector2, invert_y: bool = false) -> void:
	if mode != CamMode.EXPLORE:
		return
	yaw -= delta.x * 0.0055
	var y_sign: float = 1.0 if invert_y else -1.0
	pitch = clampf(pitch + delta.y * 0.0045 * y_sign, -0.78, 0.36)

## Authentic IB1 over-the-shoulder duel framing:
## Player armored back/left shoulder frames lower-LEFT; enemy fills center-RIGHT unobstructed!
func enter_duel(player_pos: Vector3, enemy_pos: Vector3, enemy_height: float = 2.2) -> void:
	var to_enemy: Vector3 = (enemy_pos - player_pos)
	to_enemy.y = 0.0
	if to_enemy.length_squared() < 0.01:
		to_enemy = Vector3(0.0, 0.0, -1.0)
	var fwd: Vector3 = to_enemy.normalized()
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()

	_duel_cam_pos = player_pos - fwd * 2.25 + right * 1.15 + Vector3(0.0, 1.92, 0.0)
	_duel_look_at = enemy_pos - right * 0.10 + Vector3(0.0, enemy_height * 0.56, 0.0)

	# God King Stage 2 intense zoomed camera (closer over shoulder!)
	_zoom_cam_pos = player_pos - fwd * 1.65 + right * 0.92 + Vector3(0.0, 1.78, 0.0)
	_zoom_look_at = enemy_pos + Vector3(0.0, enemy_height * 0.60, 0.0)

	var mid: Vector3 = player_pos.lerp(enemy_pos, 0.5)
	_clash_cam_pos = mid + right * 1.95 - fwd * 0.45 + Vector3(0.0, 1.48, 0.0)
	_clash_look_at = mid + Vector3(0.0, 1.38, 0.0)

	_cutscene_center = enemy_pos
	_cutscene_fwd = fwd
	_cutscene_right = right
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
	mode = CamMode.DUEL

func return_to_explore() -> void:
	mode = CamMode.EXPLORE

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

	match mode:
		CamMode.EXPLORE:
			_spring_pivot.global_position = _follow_target.global_position + Vector3(0.0, 1.78, 0.0)
			_spring_pivot.rotation = Vector3(pitch, yaw, 0.0)
			var arm_len: float = maxf(1.2, _spring_arm.get_hit_length())
			desired_pos = _spring_arm.to_global(Vector3(0.30, 0.12, arm_len))
			desired_look = _follow_target.global_position + Vector3(0.0, 1.48, 0.0) + Vector3(-sin(yaw), 0.0, -cos(yaw)) * 1.5
			desired_fov = 56.0
		CamMode.DUEL_ZOOMED:
			desired_pos = _zoom_cam_pos
			desired_look = _zoom_look_at
			desired_fov = 44.0
		CamMode.CLASH_ZOOM:
			desired_pos = _clash_cam_pos
			desired_look = _clash_look_at
			desired_fov = 42.0
		CamMode.CUTSCENE:
			_cutscene_clock += dt
			var ang := -0.45 + minf(_cutscene_clock * 0.65, 1.05)
			var dist := 2.75
			var radial := (-_cutscene_fwd * cos(ang) + _cutscene_right * sin(ang)).normalized()
			desired_pos = _cutscene_center + radial * dist + Vector3(0.0, _cutscene_height * 0.42, 0.0)
			desired_look = _cutscene_center + Vector3(0.0, _cutscene_height * 0.64, 0.0)
			desired_fov = 40.0
		CamMode.EXECUTION:
			_cutscene_clock += dt
			var ang := 0.35 + _cutscene_clock * 0.95
			var radial := (-_cutscene_fwd * cos(ang) + _cutscene_right * sin(ang)).normalized()
			desired_pos = _cutscene_center + radial * 2.45 + Vector3(0.0, 1.15, 0.0)
			desired_look = _cutscene_center + Vector3(0.0, _cutscene_height * 0.52, 0.0)
			desired_fov = 42.0
		_:
			desired_pos = _duel_cam_pos
			desired_look = _duel_look_at
			desired_fov = 50.0

	var k: float = minf(1.0, dt * _blend_speed)
	camera.global_position = camera.global_position.lerp(desired_pos + shake_off, k)
	var target_xform: Transform3D = camera.global_transform.looking_at(desired_look, Vector3.UP)
	camera.global_transform.basis = camera.global_transform.basis.slerp(target_xform.basis, k)
	camera.fov = lerpf(camera.fov, desired_fov, k)
