class_name EBCharacterPreview3D
extends "res://src/ui/preview_orbit.gd"

## The live loadout stands on the painted causeway. Only its soft contact
## shadow is rendered locally. The footprint also bounds codex footwork.

var _rig: EBSkinnedRig
var _plinth: MeshInstance3D
var _equipped := {}

func _ready() -> void:
	super()
	custom_minimum_size = custom_minimum_size.max(Vector2(300, 380))

	light_portrait(Vector3.UP, 1.0)
	reset_view(0.16)
	_plinth = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.72
	cm.bottom_radius = cm.top_radius
	cm.height = 0.008
	_plinth.mesh = cm
	var shadow := ShaderMaterial.new()
	shadow.shader = preload("res://src/ui/footprint.gdshader")
	_plinth.material_override = shadow
	_plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plinth.position.y = -cm.height * 0.5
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
	var helmet := EBItemCatalog.get_item(_equipped[EBTypes.EquipSlot.HELM])
	var radius := maxf(0.53 + guard * 0.51, 0.61 + length * 0.285)
	var tip := _turntable.to_local(_rig.blade_tip.global_position)
	radius = maxf(radius, Vector2(tip.x, tip.z).length() + 0.065)
	var top := maxf(2.05 if helmet.crest.is_empty() else 2.20, tip.y + 0.13)
	_cam.size = maxf(top + 0.18, 2.04 * radius * size.y / size.x)
	var center := Vector3.UP * maxf(top * 0.5, _cam.size * 0.38)
	_cam.look_at_from_position(center + Vector3(0, 0.54, 5.0), center)

func refresh_loadout(equipped: Dictionary) -> void:
	if _rig == null:
		return
	var next := EBItemCatalog.starter_loadout()
	next.merge(equipped, true)
	if next == _equipped:
		return
	_equipped = next
	_rig.armory_stance = true
	_rig.apply_player_loadout(_equipped)
	_rig.advance_pose(0.3)
	_fit()
	reveal_model()
