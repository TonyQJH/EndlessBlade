class_name EBCharacterPreview3D
extends "res://src/ui/preview_orbit.gd"

## Live 360-Degree Interactive Full-Body 3D Knight Showcase (SubViewport).
## Renders the player's actual EBSkinnedRig with real equipped Weapon, Shield,
## Swappable 3D Helmet, and Armor PBR tint standing on a dark stone pedestal.
## Drag horizontally to inspect your knight from every angle!

var _rig: EBSkinnedRig
var _plinth: MeshInstance3D
var _equipped := {}

func _ready() -> void:
	super()
	custom_minimum_size = custom_minimum_size.max(Vector2(300, 380))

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

	reset_view(0.22)

	# Carved circular stone armory plinth
	_plinth = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.72
	cm.bottom_radius = 0.82
	cm.height = 0.16
	_plinth.mesh = cm
	_plinth.material_override = EBMaterialsLib.stone_floor()
	_plinth.position = Vector3(0, -0.08, 0)
	_turntable.add_child(_plinth)

	_rig = EBSkinnedRig.new()
	_turntable.add_child(_rig)
	resized.connect(_fit)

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
