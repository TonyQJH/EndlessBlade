class_name EBItemPreview3D
extends SubViewportContainer

## Isolated equipment inspector. Every selection resets the camera and uses
## the same imported mesh, shaft frame and material finish as the live rig.
const Fit = preload("res://src/characters/gear_fit.gd")

var _viewport: SubViewport
var _stage: Node3D
var _turntable: Node3D
var _cam: Camera3D
var _id := ""
var _span := Vector2.ONE

func _ready() -> void:
	stretch = true
	custom_minimum_size = custom_minimum_size.max(Vector2(260, 260))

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
	key_light.light_color = Color(0.95, 0.92, 0.88)
	key_light.light_energy = 2.2
	key_light.rotation_degrees = Vector3(-35, 38, 0)
	_stage.add_child(key_light)

	var rim_light := OmniLight3D.new()
	rim_light.light_color = Color(0.55, 0.82, 1.0)
	rim_light.light_energy = 2.8
	rim_light.position = Vector3(-1.4, 1.0, -1.2)
	_stage.add_child(rim_light)

	var fill := OmniLight3D.new()
	fill.position = Vector3(0.9, 0.6, 1.7)
	fill.light_energy = 1.4
	_stage.add_child(fill)

	_turntable = Node3D.new()
	_stage.add_child(_turntable)

	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.position = Vector3(0, 0, 4)
	_stage.add_child(_cam)
	resized.connect(_fit)
	_fit()

func _process(delta: float) -> void:
	if _turntable and is_visible_in_tree():
		_turntable.rotation.y += delta * 0.52

func _fit() -> void:
	var aspect := size.x / maxf(1.0, size.y)
	_cam.size = maxf(_span.y, _span.x / maxf(0.1, aspect)) * 1.18

func show_item(item_id: String) -> void:
	if _turntable == null or _id == item_id:
		return
	_id = item_id
	for c in _turntable.get_children():
		c.free()
	_turntable.rotation = Vector3(0.0, -0.30, 0.0)
	var item: Dictionary = EBItemCatalog.get_item(item_id)
	if item.is_empty():
		return
	var slot: int = int(item["slot"])
	var mkey: String = str(item.get("mesh_key", ""))
	var tint := Color.from_string(str(item.get("color", "#c0cad8")), Color.WHITE)
	var glow := Color.from_string(str(item.get("glow", "")), Color.TRANSPARENT)

	match slot:
		EBTypes.EquipSlot.WEAPON:
			var def: Dictionary = EBAssetRegistry.WEAPONS[mkey]
			var inst := (load(def.path) as PackedScene).instantiate() as Node3D
			inst.transform = Fit.weapon(def, 1.0)
			inst.position.y -= ((inst.transform * def.pommel).y + (inst.transform * def.tip).y) * 0.5
			# Tilt the entire object around its centre, not around the grip.
			inst.transform = inst.transform.rotated(Vector3.BACK, -0.36)
			Fit.finish(inst, tint, glow)
			_turntable.add_child(inst)
			_span = Vector2(0.80, 1.02)
		EBTypes.EquipSlot.SHIELD:
			var def: Dictionary = EBAssetRegistry.SHIELDS[mkey]
			var inst := (load(def.path) as PackedScene).instantiate() as Node3D
			inst.transform = Fit.shield(def, 1.0, 0.16)
			Fit.finish(inst, tint, Color.TRANSPARENT)
			_turntable.add_child(inst)
			_turntable.add_child(Fit.shield_grip(def, 1.0, 0.16))
			_span = Vector2(1.12, 1.10)
		EBTypes.EquipSlot.HELM:
			var def: Dictionary = EBAssetRegistry.HELMETS[mkey]
			var inst := Fit.helmet(def, 1.0)
			inst.position.y = -0.58 if def.has("shell") else -0.5
			Fit.finish(inst, tint, glow)
			_turntable.add_child(inst)
			_span = Vector2(1.38, 1.27) if def.has("shell") else Vector2(1.16, 1.04)
		EBTypes.EquipSlot.RING:
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.28
			tm.outer_radius = 0.40
			ring.mesh = tm
			ring.rotation_degrees = Vector3(62, 0, 0)
			ring.material_override = EBMaterialsLib.armor_metal(tint)
			_turntable.add_child(ring)
			var gem := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.105
			sm.height = 0.185
			gem.mesh = sm
			gem.position = ring.basis * Vector3(0, 0, -0.38)
			gem.material_override = EBMaterialsLib.emissive_mat(glow if glow.a > 0.1 else tint, 0.6)
			_turntable.add_child(gem)
			_span = Vector2(0.98, 0.98)
		EBTypes.EquipSlot.ARMOR:
			var rig := EBSkinnedRig.new()
			_turntable.add_child(rig)
			rig.display_armor(item)
			rig.position.y = -rig.rig_height * 0.50
			_span = Vector2(1.48, rig.rig_height)
	_fit()
