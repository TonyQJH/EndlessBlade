class_name EBItemPreview3D
extends SubViewportContainer

## Live 3D Rotating PBR Equipment Showcase (SubViewport) for all 146 items!
## Displays the exact sculpted CC0 weapon, shield, helmet, armor knight, or
## glowing arcane ring with dramatic moonlit + golden rim lighting inside the
## Shop and Equip screens — 1:1 to Infinity Blade I's 3D armory inspector!

var _viewport: SubViewport
var _stage: Node3D
var _turntable: Node3D
var _cam: Camera3D

func _ready() -> void:
	stretch = true
	custom_minimum_size = Vector2(260, 260)

	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.size = Vector2i(320, 320)
	add_child(_viewport)

	_stage = Node3D.new()
	_viewport.add_child(_stage)

	var env := WorldEnvironment.new()
	env.environment = EBMaterialsLib.build_night_citadel_environment()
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

	_turntable = Node3D.new()
	_stage.add_child(_turntable)

	_cam = Camera3D.new()
	_cam.fov = 40.0
	_cam.look_at_from_position(Vector3(0, 0.35, 2.2), Vector3.ZERO, Vector3.UP)
	_stage.add_child(_cam)

func _process(delta: float) -> void:
	if _turntable != null and visible:
		_turntable.rotation.y += delta * 0.85

func show_item(item_id: String) -> void:
	if _turntable == null:
		return
	for c in _turntable.get_children():
		c.queue_free()
	var item: Dictionary = EBItemCatalog.get_item(item_id)
	if item.is_empty():
		return
	var slot: int = int(item["slot"])
	var mkey: String = str(item.get("mesh_key", ""))
	var tint := Color.from_string(str(item.get("color", "#c0cad8")), Color.WHITE)
	var glow := Color.from_string(str(item.get("glow", "")), Color.TRANSPARENT)

	match slot:
		EBTypes.EquipSlot.WEAPON:
			var wdef: Dictionary = EBAssetRegistry.WEAPONS.get(mkey, EBAssetRegistry.WEAPONS["longsword"])
			var ps := load(String(wdef["path"])) as PackedScene
			if ps:
				var inst := ps.instantiate() as Node3D
				_turntable.add_child(inst)
				EBSkinnedRig.align_weapon_instance(inst, wdef, 1.32)
				inst.position.y -= 0.45
				_cam.look_at_from_position(Vector3(0, 0.25, 2.0), Vector3(0, 0.15, 0), Vector3.UP)
				_grade(inst, tint, glow)
		EBTypes.EquipSlot.SHIELD:
			var sdef: Dictionary = EBAssetRegistry.SHIELDS.get(mkey, EBAssetRegistry.SHIELDS["heraldic_shield"])
			var ps := load(String(sdef["path"])) as PackedScene
			if ps:
				var inst := ps.instantiate() as Node3D
				_turntable.add_child(inst)
				inst.position = Vector3(0, -0.35, 0)
				_cam.position = Vector3(0, 0.10, 1.65)
				_grade(inst, tint, glow)
		EBTypes.EquipSlot.HELM:
			var hdef: Dictionary = EBAssetRegistry.HELMETS.get(mkey, EBAssetRegistry.HELMETS["knight_great_helm"])
			var ps := load(String(hdef["path"])) as PackedScene
			if ps:
				var inst := ps.instantiate() as Node3D
				_turntable.add_child(inst)
				inst.scale = Vector3.ONE * 1.45
				inst.position = Vector3(0, -0.25, 0)
				_cam.position = Vector3(0, 0.10, 1.35)
				_grade(inst, tint, glow)
		EBTypes.EquipSlot.RING:
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.28
			tm.outer_radius = 0.40
			ring.mesh = tm
			ring.rotation_degrees = Vector3(62, 0, 0)
			ring.material_override = EBMaterialsLib.armor_metal(tint, glow if glow.a > 0.1 else tint, 1.6)
			_turntable.add_child(ring)
			var gem := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.14
			gem.mesh = sm
			gem.position = Vector3(0, 0.34, 0)
			gem.material_override = EBMaterialsLib.emissive_mat(glow if glow.a > 0.1 else tint, 3.2)
			_turntable.add_child(gem)
			_cam.position = Vector3(0, 0.15, 1.5)
		EBTypes.EquipSlot.ARMOR:
			var cdef: Dictionary = EBAssetRegistry.CHARACTERS.get(mkey, EBAssetRegistry.CHARACTERS["knight"])
			var ps := load(String(cdef["path"])) as PackedScene
			if ps:
				var inst := ps.instantiate() as Node3D
				_turntable.add_child(inst)
				inst.position = Vector3(0, -0.95, 0)
				_cam.position = Vector3(0, 0.25, 2.75)
				_grade(inst, tint, glow)

func _grade(n: Node, tint: Color, glow: Color) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh:
			for i in range(mi.mesh.get_surface_count()):
				var sm := mi.get_active_material(i)
				if sm is StandardMaterial3D:
					var m := sm.duplicate() as StandardMaterial3D
					m.albedo_color = tint.lerp(Color.WHITE, 0.45)
					m.metallic = maxf(m.metallic, 0.72)
					if glow.a > 0.1:
						m.emission_enabled = true
						m.emission = glow
						m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
						m.emission_energy_multiplier = 0.28
					mi.set_surface_override_material(i, m)
	for c in n.get_children():
		_grade(c, tint, glow)
