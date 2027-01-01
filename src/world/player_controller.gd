class_name EBPlayerController
extends CharacterBody3D

## Third-person dark knight controller with smooth wall-sliding, slope-friendly
## stairs, sprint acceleration, and automatic facing alignment.

const WALK_SPEED: float = 4.6
const SPRINT_SPEED: float = 7.4
const GRAVITY: float = 22.0
const TURN_SPEED: float = 11.0

var exploration_enabled: bool = true
var camera_yaw: float = 0.0
var rig: Node3D = null
var move_speed_ratio: float = 0.0

func _ready() -> void:
	floor_max_angle = deg_to_rad(52.0) # climbs castle stone slopes effortlessly!
	floor_snap_length = 0.35
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.85
	col.shape = cap
	col.position = Vector3(0.0, 0.925, 0.0)
	add_child(col)

func step_movement(dt: float, input_vec: Vector2, sprinting: bool, cam_yaw: float) -> void:
	camera_yaw = cam_yaw
	if not exploration_enabled:
		velocity = Vector3.ZERO
		move_speed_ratio = 0.0
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * dt
	else:
		velocity.y = 0.0

	var forward := Vector3(-sin(camera_yaw), 0.0, -cos(camera_yaw))
	var right := Vector3(cos(camera_yaw), 0.0, -sin(camera_yaw))
	var wish_dir: Vector3 = (right * input_vec.x + forward * (-input_vec.y))
	var mag: float = clampf(wish_dir.length(), 0.0, 1.0)

	if mag > 0.06:
		wish_dir = wish_dir.normalized()
		var target_speed: float = SPRINT_SPEED if sprinting else WALK_SPEED
		velocity.x = lerpf(velocity.x, wish_dir.x * target_speed * mag, minf(1.0, dt * 14.0))
		velocity.z = lerpf(velocity.z, wish_dir.z * target_speed * mag, minf(1.0, dt * 14.0))
		var desired_yaw: float = atan2(wish_dir.x, wish_dir.z)
		if rig != null:
			rig.rotation.y = lerp_angle(rig.rotation.y, desired_yaw, 1.0 - exp(-dt * TURN_SPEED))
	else:
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, dt * 16.0))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, dt * 16.0))

	move_and_slide()
	# Feed the gait what actually travelled. Input magnitude alone keeps
	# the legs sprinting into masonry and snaps to idle during braking.
	var travel := get_position_delta().slide(Vector3.UP).length()
	move_speed_ratio = clampf(travel / maxf(0.00001, dt * SPRINT_SPEED), 0.0, 1.0)
