class_name EBCharacterPreview3D
extends SubViewportContainer

## Live 360-Degree Interactive Full-Body 3D Knight Showcase (SubViewport).
## Renders the player's actual EBSkinnedRig with real equipped Weapon, Shield,
## Swappable 3D Helmet, and Armor PBR tint standing on a dark stone pedestal.
## Drag horizontally to inspect your knight from every angle!

var _viewport: SubViewport
var _stage: Node3D
var _turntable: Node3D
var _rig: EBSkinnedRig
var _cam: Camera3D
var _dragging: bool = false
var _last_x: float = 0.0
var _auto_spin: bool = true

func _ready() -> void:
	stretch = true
	custom_minimum_size = Vector2(300, 380)
	mouse_filter = Control.MOUSE_FILTER_STOP

	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.size = Vector2i(380, 480)
	add_child(_viewport)

	_stage = Node3D.new()
	_viewport.add_child(_stage)

	var env := WorldEnvironment.new()
	env.environment = EBMaterialsLib.build_dark_citadel_environment()
	_stage.add_child(env)

	var key_light := DirectionalLight3D.new()
	key_light.light_color = Color(0.96, 0.92, 0.86)
	key_light.light_energy = 2.2
	key_light.rotation_degrees = Vector3(-32, 34, 0)
	_stage.add_child(key_light)

	var rim_light := OmniLight3D.new()
	rim_light.light_color = Color(0.58, 0.82, 1.0)
	rim_light.light_energy = 2.8
	rim_light.omni_range = 10.0
	rim_light.position = Vector3(-1.4, 2.0, -1.6)
	_stage.add_child(rim_light)

	var fill_light := OmniLight3D.new()
	fill_light.light_color = Color(1.0, 0.82, 0.56)
	fill_light.light_energy = 1.6
	fill_light.omni_range = 10.0
	fill_light.position = Vector3(1.6, 1.5, 2.4)
	_stage.add_child(fill_light)

	_turntable = Node3D.new()
	_stage.add_child(_turntable)

	# Carved circular stone armory plinth
	var plinth := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.72
	cm.bottom_radius = 0.82
	cm.height = 0.16
	plinth.mesh = cm
	plinth.material_override = EBMaterialsLib.stone_floor()
	plinth.position = Vector3(0, -0.08, 0)
	_turntable.add_child(plinth)

	_rig = EBSkinnedRig.new()
	_rig.build(EBTypes.EnemyArchetype.SWORD_SHIELD, "#c8d4e4", "#69d2ff", true, "knight", "longsword", "black_knight_shield")
	_turntable.add_child(_rig)

	_cam = Camera3D.new()
	_cam.fov = 42.0
	_cam.look_at_from_position(Vector3(0.0, 1.15, 3.85), Vector3(0.0, 0.98, 0.0), Vector3.UP)
	_stage.add_child(_cam)

func _process(delta: float) -> void:
	if _turntable != null and visible and _auto_spin and not _dragging:
		_turntable.rotation.y += delta * 0.35

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_last_x = mb.position.x
			if _dragging: _auto_spin = false
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var dx := mm.position.x - _last_x
		_last_x = mm.position.x
		_turntable.rotation.y += dx * 0.012
		accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_dragging = st.pressed
		_last_x = st.position.x
		if _dragging: _auto_spin = false
		accept_event()
	elif event is InputEventScreenDrag and _dragging:
		var sd := event as InputEventScreenDrag
		_turntable.rotation.y += sd.relative.x * 0.014
		accept_event()

func refresh_loadout(equipped: Dictionary) -> void:
	if _rig != null:
		_rig.apply_player_loadout(equipped)
