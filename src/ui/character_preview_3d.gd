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
var _touch_id := -1
var _equipped := {}

func _ready() -> void:
	stretch = true
	custom_minimum_size = custom_minimum_size.max(Vector2(300, 380))
	mouse_filter = Control.MOUSE_FILTER_STOP

	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)

	_stage = Node3D.new()
	_viewport.add_child(_stage)

	var env := WorldEnvironment.new()
	env.environment = EBMaterialsLib.build_dark_citadel_environment()
	env.environment.fog_enabled = false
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
	_turntable.rotation.y = 0.22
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
	_turntable.add_child(_rig)

	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_stage.add_child(_cam)
	resized.connect(_fit)
	visibility_changed.connect(_release_drag)

func _process(delta: float) -> void:
	if _turntable and is_visible_in_tree() and _auto_spin and not _dragging:
		_turntable.rotation.y += delta * 0.24

func _release_drag() -> void:
	_dragging = false
	_touch_id = -1

func _fit() -> void:
	if _equipped.is_empty() or size.x <= 0 or size.y <= 0:
		return
	# Fit the swept radius, not just the front view. Changing the camera
	# never changes the size of the weapon relative to the character.
	var weapon := EBItemCatalog.get_item(_equipped[EBTypes.EquipSlot.WEAPON])
	var shield := EBItemCatalog.get_item(_equipped[EBTypes.EquipSlot.SHIELD])
	var length := _rig.rig_height * float(EBAssetRegistry.WEAPONS[weapon.mesh_key].ratio)
	var guard := _rig.rig_height * float(EBAssetRegistry.SHIELDS[shield.mesh_key].ratio)
	var radius := maxf(0.63 + guard * 0.60, 0.73 + length * 0.29)
	var top := maxf(2.02, 1.31 + length * 0.86)
	var center := Vector3.UP * (top - 0.16) * 0.5
	_cam.size = maxf(top + 0.20, 2.0 * radius * size.y / size.x) * 1.10
	_cam.look_at_from_position(center + Vector3(0, 0.37, 5.0), center)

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
		if _touch_id != -1 and _touch_id != st.index:
			return
		_touch_id = st.index if st.pressed else -1
		_dragging = st.pressed
		_last_x = st.position.x
		if _dragging: _auto_spin = false
		accept_event()
	elif event is InputEventScreenDrag and _dragging and event.index == _touch_id:
		var sd := event as InputEventScreenDrag
		_turntable.rotation.y += sd.relative.x * 0.014
		accept_event()

func refresh_loadout(equipped: Dictionary) -> void:
	if _rig == null:
		return
	var next := EBItemCatalog.starter_loadout()
	next.merge(equipped, true)
	if next == _equipped:
		return
	_equipped = next
	_rig.apply_player_loadout(_equipped)
	_fit()
