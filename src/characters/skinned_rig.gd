class_name EBSkinnedRig
extends EBCharacterRig

## Photorealistic CC0 Skinned Skeletal Character Rig (Mixamo 24-bone).
## Loads real sculpted PBR .glb characters & weapons/shields, solves universal
## character-space bone aiming (works identically on A-pose, T-pose, and Demon rigs),
## applies clean per-character PBR metallic retinting, drives full-body combat poses,
## 2/3 & 1/3 HP mid-battle cutscenes, stepbacks, and cinematic death executions.

const CHAR_MODELS := {
	"knight": "res://assets/models/cc0/characters/knight_gothic.glb",
	"captain": "res://assets/models/cc0/characters/guard_captain.glb",
	"inquisitor": "res://assets/models/cc0/characters/inquisitor.glb",
	"brute": "res://assets/models/cc0/characters/demon_brute.glb",
	"wraith": "res://assets/models/cc0/characters/demon_wraith.glb",
}

const WEAPON_MODELS := {
	"longsword": "res://assets/models/cc0/weapons/longsword.glb",
	"moonlight": "res://assets/models/cc0/weapons/moonlight_greatsword.glb",
	"crimson": "res://assets/models/cc0/weapons/crimson_greatsword.glb",
	"halberd": "res://assets/models/cc0/weapons/halberd.glb",
	"axe": "res://assets/models/cc0/weapons/battle_axe.glb",
	"mace": "res://assets/models/cc0/weapons/flanged_mace.glb",
}

const SHIELD_MODELS := {
	"black_knight": "res://assets/models/cc0/weapons/black_knight_shield.glb",
	"round_knight": "res://assets/models/cc0/weapons/knight_shield.glb",
}

static var _scene_cache: Dictionary = {}

var _model_pivot: Node3D
var _char_instance: Node3D
var _skel: Skeleton3D
var _bones: Dictionary = {}   # name -> bone_idx
var _rest_global: Dictionary = {} # bone_idx -> Transform3D

var _is_player: bool = false
var _body_scale: float = 1.0
var _model_key: String = "knight"
var _weapon_key: String = "longsword"
var _shield_key: String = "black_knight"
var _is_dual_wield: bool = false
var _has_shield: bool = true

var _weapon_holder_r: Node3D
var _weapon_holder_l: Node3D
var _shield_holder_l: Node3D
var _telegraph_light: OmniLight3D
var _telegraph_blade_mesh: MeshInstance3D
var _telegraph_mat: StandardMaterial3D
var _crown_aura: Node3D = null
var _cape_extra: MeshInstance3D = null

var _clock: float = 0.0
var _loco_speed: float = 0.0

# Smoothed character-local bone target directions (+X = char left, +Y = up, +Z = char forward)
var _cur_r_arm := Vector3(-0.34, -0.50, 0.78)
var _cur_r_fore := Vector3(-0.08, 0.35, 0.93)
var _cur_l_arm := Vector3(0.45, -0.45, 0.76)
var _cur_l_fore := Vector3(-0.22, 0.25, 0.94)
var _cur_r_leg := Vector3(-0.08, -0.96, -0.24)
var _cur_r_shin := Vector3(-0.06, -0.96, -0.26)
var _cur_l_leg := Vector3(0.08, -0.96, 0.24)
var _cur_l_shin := Vector3(0.06, -0.98, 0.14)
var _cur_spine_rot := Vector3.ZERO
var _cur_head_rot := Vector3.ZERO
var _cur_hips_offset := Vector3.ZERO
var _cur_blade_up := Vector3(-0.18, 0.92, 0.34)
var _cur_pivot_offset := Vector3.ZERO
var _cur_pivot_yaw := 0.0
var _cur_pivot_pitch := 0.0

static func _load_scene(path: String) -> PackedScene:
	if _scene_cache.has(path):
		return _scene_cache[path]
	if ResourceLoader.exists(path):
		var ps := load(path) as PackedScene
		if ps != null:
			_scene_cache[path] = ps
			return ps
	return null

func build(p_archetype: int, primary_hex: String = "#9aa6b8", glow_hex: String = "#69d2ff", is_player: bool = false, model_override: String = "", weapon_override: String = "", shield_override: String = "") -> void:
	archetype = p_archetype
	_is_player = is_player

	# Pick photorealistic CC0 model per archetype / override
	if not model_override.is_empty() and CHAR_MODELS.has(model_override):
		_model_key = model_override
	elif is_player:
		_model_key = "knight"
	else:
		match archetype:
			EBTypes.EnemyArchetype.DUAL_BLADE: _model_key = "inquisitor"
			EBTypes.EnemyArchetype.POLEARM: _model_key = "knight"
			EBTypes.EnemyArchetype.HEAVY_SHIELD: _model_key = "captain"
			EBTypes.EnemyArchetype.GIANT_TITAN: _model_key = "brute"
			_: _model_key = "knight"

	match archetype:
		EBTypes.EnemyArchetype.DUAL_BLADE:
			_body_scale = 0.98
			_is_dual_wield = true
			_has_shield = false
			_weapon_key = "longsword" if weapon_override.is_empty() else weapon_override
		EBTypes.EnemyArchetype.POLEARM:
			_body_scale = 1.12
			_is_dual_wield = false
			_has_shield = false
			_weapon_key = "halberd" if weapon_override.is_empty() else weapon_override
		EBTypes.EnemyArchetype.HEAVY_SHIELD:
			_body_scale = 1.16
			_is_dual_wield = false
			_has_shield = true
			_weapon_key = "mace" if weapon_override.is_empty() else weapon_override
			_shield_key = "black_knight" if shield_override.is_empty() else shield_override
		EBTypes.EnemyArchetype.GIANT_TITAN:
			_body_scale = 1.42
			_is_dual_wield = false
			_has_shield = false
			_weapon_key = "axe" if weapon_override.is_empty() else weapon_override
		_:
			_body_scale = 1.0 if is_player else 1.10
			_is_dual_wield = false
			_has_shield = true
			_weapon_key = "longsword" if weapon_override.is_empty() else weapon_override
			_shield_key = "black_knight" if shield_override.is_empty() else shield_override

	var base_h: float = 2.30 if _model_key == "brute" else 1.90
	rig_height = base_h * _body_scale

	_model_pivot = Node3D.new()
	_model_pivot.rotation.y = 0.0 # GLB faces +Z natively, matching EBPlayerController & EBCastleMap (+Z forward)!
	_model_pivot.scale = Vector3.ONE * _body_scale
	add_child(_model_pivot)

	var ps := _load_scene(CHAR_MODELS[_model_key])
	if ps != null:
		_char_instance = ps.instantiate()
		_model_pivot.add_child(_char_instance)
		# Stop any baked default idle clip so our unified combat solver has 100% control
		var ap := _find_animation_player(_char_instance)
		if ap != null:
			ap.stop()
		_skel = _find_skeleton(_char_instance)
		if _skel != null:
			_cache_bones()

	# Scale-invariant equipment sockets attached at rig root (synced every frame to bone world pos)
	socket_weapon_r = Node3D.new()
	add_child(socket_weapon_r)
	_weapon_holder_r = Node3D.new()
	socket_weapon_r.add_child(_weapon_holder_r)

	blade_base = Marker3D.new()
	blade_base.position = Vector3(0, 0.22, 0)
	socket_weapon_r.add_child(blade_base)
	blade_tip = Marker3D.new()
	blade_tip.position = Vector3(0, 1.28, 0)
	socket_weapon_r.add_child(blade_tip)

	# Sleek blade telegraph glow sheath (invisible until windup/parry!)
	_telegraph_mat = StandardMaterial3D.new()
	_telegraph_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_telegraph_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_telegraph_mat.albedo_color = Color(1, 1, 1, 0.0)
	_telegraph_mat.emission_enabled = true
	_telegraph_mat.emission = Color.WHITE
	_telegraph_mat.emission_energy_multiplier = 4.5
	_telegraph_blade_mesh = MeshInstance3D.new()
	var t_cyl := CylinderMesh.new()
	t_cyl.top_radius = 0.014
	t_cyl.bottom_radius = 0.055
	t_cyl.height = 1.08
	_telegraph_blade_mesh.mesh = t_cyl
	_telegraph_blade_mesh.material_override = _telegraph_mat
	_telegraph_blade_mesh.position = Vector3(0, 0.78, 0)
	_telegraph_blade_mesh.visible = false
	socket_weapon_r.add_child(_telegraph_blade_mesh)

	_telegraph_light = OmniLight3D.new()
	_telegraph_light.position = Vector3(0, 0.85, 0)
	_telegraph_light.light_energy = 0.0
	_telegraph_light.omni_range = 3.2
	socket_weapon_r.add_child(_telegraph_light)

	socket_shield_l = Node3D.new()
	add_child(socket_shield_l)
	_shield_holder_l = Node3D.new()
	socket_shield_l.add_child(_shield_holder_l)
	_weapon_holder_l = Node3D.new()
	socket_shield_l.add_child(_weapon_holder_l)

	# Apply color & metallic grading + mount real CC0 weapons & shields
	var tint := Color.from_string(primary_hex, Color(0.86, 0.90, 0.96))
	var glow := Color.from_string(glow_hex, Color(0.45, 0.80, 1.0)) if not glow_hex.is_empty() else Color.TRANSPARENT
	_apply_pbr_tint(tint, glow, is_player)
	_mount_weapon(_weapon_key, glow)
	if _has_shield:
		_mount_shield(_shield_key, tint)
	elif _is_dual_wield:
		_mount_offhand_blade(glow)

	# Immediately solve first frame pose so rig never flashes T-pose on frame 0
	_apply_pose_immediate()

func set_locomotion(speed_ratio: float) -> void:
	_loco_speed = clampf(speed_ratio, 0.0, 1.2)
	super.set_locomotion(speed_ratio)

func apply_player_loadout(equipped: Dictionary) -> void:
	var w: Dictionary = EBItemCatalog.get_item(str(equipped.get("weapon", "w_starter_sword")))
	var s: Dictionary = EBItemCatalog.get_item(str(equipped.get("shield", "s_starter_shield")))
	var a: Dictionary = EBItemCatalog.get_item(str(equipped.get("armor", "a_starter_plate")))
	var wid: String = str(w.get("id", ""))
	var wkey := "longsword"
	if wid == "w_infinity_blade" or wid.find("light") >= 0 or wid.find("ice") >= 0 or wid.find("solar") >= 0:
		wkey = "moonlight"
	elif wid.find("dark") >= 0 or wid.find("fire") >= 0 or wid.find("blood") >= 0 or wid.find("demon") >= 0:
		wkey = "crimson"
	elif wid.find("axe") >= 0 or wid.find("cleaver") >= 0:
		wkey = "axe"
	elif wid.find("mace") >= 0 or wid.find("hammer") >= 0:
		wkey = "mace"
	var wglow := Color.from_string(str(w.get("glow", "")), Color.TRANSPARENT)
	var armor_hex := str(a.get("color", "#b8c6dc"))
	var armor_tint := Color.from_string(armor_hex, Color(0.82, 0.88, 0.96)).lerp(Color.WHITE, 0.35)
	_apply_pbr_tint(armor_tint, wglow, true)
	_mount_weapon(wkey, wglow)
	var sid := str(s.get("id", ""))
	var skey := "round_knight" if sid == "s_starter_shield" else "black_knight"
	_mount_shield(skey, Color.from_string(str(s.get("color", "#7a8699")), Color(0.8, 0.84, 0.9)))

func apply_enemy_style(enemy_def: Dictionary) -> void:
	var eid := str(enemy_def.get("id", ""))
	var is_gk: bool = bool(enemy_def.get("is_god_king", false)) or eid == "god_king" or eid == "the_god_king"
	var is_dk: bool = eid == "dark_knight" or eid == "the_dark_knight"
	if is_gk:
		_body_scale = 1.18
		_model_pivot.scale = Vector3.ONE * _body_scale
		rig_height = 1.90 * _body_scale
		# Imperial Gold Raidriar Helio Plate + Glowing Cyan Endless Blade!
		_apply_pbr_tint(Color(1.0, 0.84, 0.42), Color(0.38, 0.88, 1.0), false, 0.96, 0.22)
		_mount_weapon("moonlight", Color(0.35, 0.88, 1.0), 1.15)
		_mount_shield("black_knight", Color(0.95, 0.78, 0.36))
		_add_royal_cape(Color(0.52, 0.06, 0.08))
		_add_god_king_crown_aura()
	elif is_dk:
		_body_scale = 1.15
		_model_pivot.scale = Vector3.ONE * _body_scale
		rig_height = 1.90 * _body_scale
		_apply_pbr_tint(Color(0.38, 0.36, 0.44), Color(1.0, 0.22, 0.16), false, 0.92, 0.28)
		_mount_weapon("crimson", Color(1.0, 0.20, 0.14), 1.12)
		_mount_shield("black_knight", Color(0.34, 0.32, 0.38))
		_add_royal_cape(Color(0.18, 0.04, 0.05))
	elif eid == "inferno_paladin":
		_apply_pbr_tint(Color(0.88, 0.56, 0.38), Color(1.0, 0.44, 0.12), false, 0.90, 0.28)
		_mount_weapon("halberd", Color(1.0, 0.42, 0.12), 1.08)
	elif eid == "feral_troll" or eid == "executioner" or eid == "archarin" or eid == "zero_mech" or eid == "iron_golem":
		var tint := Color(0.85, 0.58, 0.52) if eid == "feral_troll" else Color(0.52, 0.58, 0.68)
		_apply_pbr_tint(tint, Color(1.0, 0.38, 0.14), false, 0.45, 0.52)
		_mount_weapon("crimson" if eid == "archarin" else "axe", Color(1.0, 0.35, 0.12), 1.48)
	elif eid == "kuero" or eid == "gortoel" or eid == "ealoseum":
		_apply_pbr_tint(Color(0.68, 0.62, 0.88), Color(0.55, 0.90, 1.0), false, 0.85, 0.30)
		_mount_weapon("crimson", Color(0.55, 0.90, 1.0), 1.12)
	else:
		var prim := Color.from_string(str(enemy_def.get("color", "#8a94a6")), Color(0.76, 0.80, 0.86))
		var readable := prim.lerp(Color(0.92, 0.90, 0.86), 0.45)
		_apply_pbr_tint(readable, Color.TRANSPARENT, false)

func _add_royal_cape(col: Color) -> void:
	if _cape_extra != null and is_instance_valid(_cape_extra):
		return
	_cape_extra = MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = Vector3(0.60, 1.28, 0.025)
	_cape_extra.mesh = m
	_cape_extra.material_override = EBMaterialsLib.cloth_banner(col)
	# Back of character is -Z (character faces +Z!)
	_cape_extra.position = Vector3(0, 0.96 * _body_scale, -0.24 * _body_scale)
	_cape_extra.rotation_degrees.x = -9.0
	add_child(_cape_extra)

func _add_god_king_crown_aura() -> void:
	if _crown_aura != null and is_instance_valid(_crown_aura):
		return
	_crown_aura = Node3D.new()
	_crown_aura.position = Vector3(0, rig_height + 0.10, 0)
	add_child(_crown_aura)
	var halo := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.24
	tm.outer_radius = 0.28
	halo.mesh = tm
	halo.material_override = EBMaterialsLib.emissive_mat(Color(1.0, 0.84, 0.38), 3.0)
	_crown_aura.add_child(halo)
	var gl := OmniLight3D.new()
	gl.light_color = Color(1.0, 0.85, 0.48)
	gl.light_energy = 1.6
	gl.omni_range = 4.0
	_crown_aura.add_child(gl)

func _apply_pbr_tint(tint: Color, glow: Color, boost_hero_sheen: bool, metallic_override: float = -1.0, rough_override: float = -1.0) -> void:
	if _char_instance == null:
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(_char_instance, meshes)
	for mi in meshes:
		if mi.mesh == null:
			continue
		for surf_i in range(mi.mesh.get_surface_count()):
			var src_mat := mi.get_active_material(surf_i)
			if src_mat is StandardMaterial3D:
				var m := src_mat.duplicate() as StandardMaterial3D
				# Preserve photorealistic baseColor texture while grading color cleanly
				var grade := tint
				if boost_hero_sheen:
					grade = tint.lerp(Color(1.0, 1.0, 1.0), 0.55)
				m.albedo_color = grade
				if metallic_override >= 0.0:
					m.metallic = maxf(m.metallic, metallic_override)
				if rough_override >= 0.0:
					m.roughness = minf(m.roughness, rough_override)
				m.rim_enabled = true
				m.rim = 0.50 if boost_hero_sheen else 0.42
				m.rim_tint = 0.45
				if glow.a > 0.1 and m.emission_enabled:
					m.emission = glow
					m.emission_energy_multiplier = 2.0
				mi.set_surface_override_material(surf_i, m)

func _mount_weapon(key: String, glow: Color = Color.TRANSPARENT, scale_mult: float = 1.0) -> void:
	for c in _weapon_holder_r.get_children():
		c.queue_free()
	var path: String = WEAPON_MODELS.get(key, WEAPON_MODELS["longsword"])
	var ps := _load_scene(path)
	if ps == null:
		return
	var inst := ps.instantiate()
	_weapon_holder_r.add_child(inst)
	var sc := _body_scale * scale_mult
	match key:
		"longsword":
			# Tip at -X, pommel at +X -> rotate -90 deg Z so blade points straight +Y
			inst.rotation_degrees = Vector3(0, 0, -90)
			inst.scale = Vector3.ONE * (0.70 * sc)
			inst.position = Vector3(0, 0.48 * sc, 0)
			blade_tip.position = Vector3(0, 1.18 * sc, 0)
		"moonlight":
			# Diagonal XY -> rotate +138.5 deg Z so blade points straight +Y, leather grip seated cleanly in gauntlet!
			inst.rotation_degrees = Vector3(0, 0, 138.5)
			inst.scale = Vector3.ONE * (0.72 * sc)
			inst.position = Vector3(0.46 * sc, 1.02 * sc, 0)
			blade_tip.position = Vector3(0, 1.38 * sc, 0)
		"crimson":
			# Diagonal YZ -> rotate -136.3 deg X so blade points straight +Y
			inst.rotation_degrees = Vector3(-136.3, 0, 0)
			inst.scale = Vector3.ONE * (0.72 * sc)
			inst.position = Vector3(0, 0.94 * sc, 0.42 * sc)
			blade_tip.position = Vector3(0, 1.36 * sc, 0)
		"halberd":
			inst.scale = Vector3.ONE * (1.05 * sc)
			inst.position = Vector3(0, 0.42 * sc, 0)
			blade_tip.position = Vector3(0, 1.48 * sc, 0)
		"axe":
			inst.scale = Vector3.ONE * (0.86 * sc)
			inst.position = Vector3(0, 0.36 * sc, 0)
			blade_tip.position = Vector3(0, 1.24 * sc, 0)
		"mace":
			inst.scale = Vector3.ONE * (0.52 * sc)
			inst.position = Vector3(0, 0.32 * sc, 0)
			blade_tip.position = Vector3(0, 0.88 * sc, 0)

	# Boost weapon metallic gleam & optional elemental/Endless Blade glow
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(inst, meshes)
	for mi in meshes:
		if mi.mesh == null:
			continue
		for si in range(mi.mesh.get_surface_count()):
			var sm := mi.get_active_material(si)
			if sm is StandardMaterial3D:
				var m := sm.duplicate() as StandardMaterial3D
				m.metallic = maxf(m.metallic, 0.78)
				m.roughness = minf(m.roughness, 0.32)
				m.rim_enabled = true
				m.rim = 0.55
				if key == "moonlight" or glow.a > 0.2:
					m.emission_enabled = true
					m.emission = glow if glow.a > 0.2 else Color(0.32, 0.85, 1.0)
					m.emission_energy_multiplier = 1.45 if key == "moonlight" else 0.75
				mi.set_surface_override_material(si, m)

func _mount_offhand_blade(glow: Color) -> void:
	for c in _weapon_holder_l.get_children():
		c.queue_free()
	var ps := _load_scene(WEAPON_MODELS["longsword"])
	if ps == null:
		return
	var inst := ps.instantiate()
	_weapon_holder_l.add_child(inst)
	var sc := _body_scale * 0.58
	inst.rotation_degrees = Vector3(0, 0, -90)
	inst.scale = Vector3.ONE * sc
	inst.position = Vector3(0, 0.38 * sc, 0)
	if glow.a > 0.2:
		var meshes: Array[MeshInstance3D] = []
		_collect_meshes(inst, meshes)
		for mi in meshes:
			for si in range(mi.mesh.get_surface_count()):
				var sm := mi.get_active_material(si)
				if sm is StandardMaterial3D:
					var m := sm.duplicate() as StandardMaterial3D
					m.emission_enabled = true
					m.emission = glow
					m.emission_energy_multiplier = 0.65
					mi.set_surface_override_material(si, m)

func _mount_shield(key: String, tint: Color) -> void:
	for c in _shield_holder_l.get_children():
		c.queue_free()
	var path: String = SHIELD_MODELS.get(key, SHIELD_MODELS["black_knight"])
	var ps := _load_scene(path)
	if ps == null:
		return
	var inst := ps.instantiate()
	_shield_holder_l.add_child(inst)
	var sc := _body_scale
	if key == "black_knight":
		inst.scale = Vector3.ONE * (0.98 * sc)
		inst.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
		inst.position = Vector3(0, -0.36 * sc, 0.05 * sc)
	else:
		inst.scale = Vector3.ONE * (0.86 * sc)
		inst.position = Vector3(0, -0.34 * sc, 0.04 * sc)
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(inst, meshes)
	for mi in meshes:
		if mi.mesh == null:
			continue
		for si in range(mi.mesh.get_surface_count()):
			var sm := mi.get_active_material(si)
			if sm is StandardMaterial3D:
				var m := sm.duplicate() as StandardMaterial3D
				m.albedo_color = tint.lerp(Color.WHITE, 0.45)
				m.metallic = maxf(m.metallic, 0.72)
				m.roughness = minf(m.roughness, 0.34)
				m.rim_enabled = true
				m.rim = 0.45
				mi.set_surface_override_material(si, m)

func _cache_bones() -> void:
	_bones.clear()
	_rest_global.clear()
	_skel.reset_bone_poses()
	for i in range(_skel.get_bone_count()):
		var bname := _skel.get_bone_name(i)
		_bones[bname] = i
		_rest_global[i] = _skel.get_bone_global_pose(i)

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var f := _find_skeleton(c)
		if f != null:
			return f
	return null

func _find_animation_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var f := _find_animation_player(c)
		if f != null:
			return f
	return null

func _collect_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c, out)

func _process(delta: float) -> void:
	_clock += delta
	_pose_time += delta
	var t := clampf(_pose_time / maxf(0.05, _pose_duration), 0.0, 1.0)

	# Auto-return transient action poses to combat idle
	if t >= 1.0 and _pose not in ["idle", "walk", "run", "block", "staggered", "clash", "death", "phase_kneel"]:
		_pose = "idle"
		_pose_time = 0.0
		_telegraph_color = Color.TRANSPARENT

	# Desired targets in character-local space (+X = left, +Y = up, +Z = forward)
	var breath := sin(_clock * 2.5) * 0.04
	var r_arm := Vector3(-0.42, -0.52 + breath, 0.72)
	var r_fore := Vector3(-0.18, 0.32 + breath, 0.92)
	var l_arm := Vector3(0.56, -0.54 - breath, 0.62)
	var l_fore := Vector3(0.16, 0.12, 0.96)
	var r_leg := Vector3(-0.08, -0.96, -0.24)
	var r_shin := Vector3(-0.06, -0.96, -0.26)
	var l_leg := Vector3(0.08, -0.96, 0.24)
	var l_shin := Vector3(0.06, -0.98, 0.14)
	var spine_rot := Vector3(0.05, 0.22, 0.0) # Classic heroic bladed combat stance!
	var head_rot := Vector3(-0.03, -0.18, 0.0)
	var hips_off := Vector3(0.0, -0.04 + breath * 0.2, 0.0)
	var blade_up := Vector3(-0.30, 0.88, 0.35)
	var piv_off := Vector3.ZERO
	var piv_yaw := 0.0
	var piv_pitch := 0.0
	var blend_speed := 15.0

	match _pose:
		"walk", "run":
			var spd := 10.5 if _pose == "run" else 6.8
			var amp := 0.56 if _pose == "run" else 0.34
			var s := sin(_clock * spd)
			var c := cos(_clock * spd)
			spine_rot = Vector3(0.18 if _pose == "run" else 0.08, -s * 0.12, 0.0)
			head_rot = Vector3(-0.10, s * 0.08, 0.0)
			hips_off = Vector3(0.0, absf(c) * 0.05 - 0.04, 0.0)
			l_leg = Vector3(0.06, -0.95, s * amp)
			l_shin = Vector3(0.05, -0.95, s * amp - maxf(0.0, -c) * 0.42)
			r_leg = Vector3(-0.06, -0.95, -s * amp)
			r_shin = Vector3(-0.05, -0.95, -s * amp - maxf(0.0, c) * 0.42)
			# Keep sword carried naturally low-right & shield braced while running
			r_arm = Vector3(-0.36, -0.78, 0.42 - s * 0.22)
			r_fore = Vector3(-0.18, -0.35, 0.90 - s * 0.15)
			blade_up = Vector3(-0.25, 0.35, 0.88)
			l_arm = Vector3(0.40, -0.62, 0.64 + s * 0.18)
			l_fore = Vector3(-0.10, 0.05, 0.98)
			blend_speed = 14.0

		"windup":
			var coil := ease(t, 0.45)
			var dv := _dir_vec(_pose_dir)
			# Pull sword arm dramatically toward windup side!
			r_arm = Vector3(-0.55 - dv.x * 0.55, 0.35 + dv.y * 0.55, 0.35 - coil * 0.45).normalized()
			r_fore = Vector3(-0.30 - dv.x * 0.45, 0.65 + dv.y * 0.40, 0.55 - coil * 0.35).normalized()
			blade_up = Vector3(-dv.x * 0.65, 0.72 + dv.y * 0.35, -0.25).normalized()
			l_arm = Vector3(0.48, -0.25, 0.82)
			l_fore = Vector3(-0.20, 0.25, 0.95)
			spine_rot = Vector3(-0.10 * coil, (-0.52 if dv.x <= 0.0 else 0.52) * coil, 0.08 * dv.x * coil)
			hips_off = Vector3(0, -0.09 * coil, -0.10 * coil)
			blend_speed = 18.0

		"swing", "jump_finisher":
			var snap := ease(minf(t * 2.1, 1.0), 0.25)
			var dv := _dir_vec(_pose_dir)
			# Explosive slash sweeping across center!
			r_arm = Vector3(lerpf(-0.65, 0.55, snap) * (1.0 if dv.x >= 0.0 else -1.0), lerpf(0.55, -0.35, snap), 0.88).normalized()
			r_fore = Vector3(lerpf(-0.35, 0.65, snap) * (1.0 if dv.x >= 0.0 else -1.0), lerpf(0.45, -0.20, snap), 0.96).normalized()
			blade_up = Vector3(dv.x * 0.78, lerpf(0.85, -0.35, snap), 0.75).normalized()
			spine_rot = Vector3(0.24 * snap, lerpf(-0.48, 0.62, snap) * (1.0 if dv.x >= 0.0 else -1.0), 0.0)
			piv_off = Vector3(0, (sin(t * PI) * 0.55) if _pose == "jump_finisher" else 0.0, 0.38 * sin(t * PI))
			blend_speed = 28.0

		"parry":
			var k := sin(t * PI)
			# Crisp diagonal steel intercept across chest!
			r_arm = Vector3(-0.10, 0.15, 0.96).normalized()
			r_fore = Vector3(0.42, 0.58, 0.68).normalized()
			blade_up = Vector3(0.68, 0.62, 0.36).normalized()
			l_arm = Vector3(0.58, -0.35, 0.70)
			spine_rot = Vector3(-0.12 * k, -0.38 * k, -0.08 * k)
			piv_off = Vector3(0, 0, -0.14 * k)
			blend_speed = 34.0

		"dodge_l", "dodge_r":
			var sgn := 1.0 if _pose == "dodge_l" else -1.0 # +X is character left!
			var k := sin(t * PI)
			piv_off = Vector3(sgn * 0.68 * k, -0.20 * k, -0.14 * k)
			spine_rot = Vector3(0.24 * k, -sgn * 0.30 * k, -sgn * 0.35 * k)
			r_arm = Vector3(-0.55, -0.50, 0.62)
			l_arm = Vector3(0.55, -0.35, 0.75)
			l_leg = Vector3(0.24 * k, -0.88, 0.32)
			r_leg = Vector3(-0.24 * k, -0.88, -0.18)
			blend_speed = 26.0

		"block":
			# Shield slammed solidly center-front!
			l_arm = Vector3(0.24, -0.15, 0.96).normalized()
			l_fore = Vector3(-0.58, 0.25, 0.78).normalized()
			r_arm = Vector3(-0.55, -0.38, 0.68)
			r_fore = Vector3(-0.25, 0.28, 0.90)
			blade_up = Vector3(-0.45, 0.85, 0.24)
			spine_rot = Vector3(0.14, 0.36, 0.0)
			hips_off = Vector3(0, -0.12, -0.08)
			blend_speed = 24.0

		"block_hit":
			var k := sin(t * PI)
			l_arm = Vector3(0.24, -0.08, 0.94).normalized()
			l_fore = Vector3(-0.60, 0.32, 0.74).normalized()
			spine_rot = Vector3(-0.24 * k, 0.44, 0.0)
			piv_off = Vector3(0, 0, -0.28 * k)
			blend_speed = 30.0

		"staggered":
			# Wide-open dizzy stagger — unmistakably readable!
			var sway := sin(_clock * 8.5)
			spine_rot = Vector3(-0.26, sway * 0.28, sway * 0.16)
			head_rot = Vector3(-0.35, -sway * 0.35, sway * 0.22)
			r_arm = Vector3(-0.88, -0.22, 0.35).normalized()
			r_fore = Vector3(-0.80, -0.15, 0.48).normalized()
			blade_up = Vector3(-0.85, -0.10, 0.42).normalized()
			l_arm = Vector3(0.88, -0.22, 0.35).normalized()
			l_fore = Vector3(0.82, -0.10, 0.48).normalized()
			hips_off = Vector3(sway * 0.06, -0.10, -0.12)
			blend_speed = 16.0

		"clash":
			# Blades locked center-chest straining forward!
			var vib := sin(_clock * 46.0) * 0.05
			r_arm = Vector3(-0.18, 0.22, 0.96).normalized()
			r_fore = Vector3(0.25 + vib, 0.45, 0.85).normalized()
			blade_up = Vector3(0.35 + vib, 0.82, 0.44).normalized()
			l_arm = Vector3(0.26, -0.10, 0.95).normalized()
			l_fore = Vector3(-0.35, 0.32, 0.88).normalized()
			spine_rot = Vector3(0.22, vib * 1.5, 0.0)
			piv_off = Vector3(vib * 0.35, -0.08, 0.24)
			blend_speed = 30.0

		"hit_react":
			var k := sin(t * PI)
			spine_rot = Vector3(-0.38 * k, 0.34 * k, -0.18 * k)
			head_rot = Vector3(-0.42 * k, 0.28 * k, 0.0)
			r_arm = Vector3(-0.72, -0.25, 0.55)
			l_arm = Vector3(0.72, -0.25, 0.55)
			piv_off = Vector3(0, 0, -0.26 * k)
			blend_speed = 28.0

		"super_cast":
			var k := sin(t * PI)
			r_arm = Vector3(-0.15, 0.95, 0.25).normalized()
			r_fore = Vector3(-0.08, 0.98, 0.15).normalized()
			blade_up = Vector3(0.0, 1.0, 0.10).normalized()
			l_arm = Vector3(0.65, 0.45, 0.55).normalized()
			spine_rot = Vector3(-0.20 * k, 0.0, 0.0)
			piv_off = Vector3(0, 0.28 * k, 0.35 * k)
			blend_speed = 22.0

		"stepback":
			# Explosive acrobatic leap back (-Z) before Fury Chain!
			var arc := sin(t * PI)
			piv_off = Vector3(0, 0.42 * arc, -1.15 * ease(t, 0.5))
			spine_rot = Vector3(0.28, -0.25, 0.0)
			r_arm = Vector3(-0.75, 0.35, 0.45).normalized()
			r_fore = Vector3(-0.45, 0.55, 0.65).normalized()
			l_arm = Vector3(0.65, -0.15, 0.72)
			blend_speed = 18.0

		"phase_retreat":
			# 2/3 HP & 1/3 HP dramatic stagger/spin back cutscene!
			var spin := ease(minf(t * 1.4, 1.0), 0.4)
			piv_off = Vector3(0, sin(minf(t * 1.4, 1.0) * PI) * 0.35, -0.85 * sin(t * PI))
			piv_yaw = TAU * spin if t < 0.65 else 0.0
			spine_rot = Vector3(-0.22 * sin(t * PI), 0.45 * sin(t * PI), 0.0)
			r_arm = Vector3(-0.78, 0.28, 0.50).normalized()
			r_fore = Vector3(-0.35, 0.72, 0.58).normalized()
			blade_up = Vector3(-0.45, 0.85, 0.20).normalized()
			l_arm = Vector3(0.75, 0.15, 0.62)
			blend_speed = 16.0

		"phase_roar":
			# Giant Titan / Heavy Boss 2/3 & 1/3 HP skyward roar cutscene!
			var roar := sin(t * PI)
			spine_rot = Vector3(-0.36 * roar, 0.0, 0.0)
			head_rot = Vector3(-0.55 * roar, 0.0, 0.0)
			r_arm = Vector3(-0.88, 0.55 * roar, 0.20).normalized()
			r_fore = Vector3(-0.65, 0.78 * roar, 0.22).normalized()
			l_arm = Vector3(0.88, 0.55 * roar, 0.20).normalized()
			l_fore = Vector3(0.65, 0.78 * roar, 0.22).normalized()
			hips_off = Vector3(0, -0.22 * (1.0 - roar), -0.25 * roar)
			blend_speed = 14.0

		"phase_kneel":
			# God King 66% disarm / imperious outstretched hand offer!
			spine_rot = Vector3(-0.08, -0.22, 0.0)
			r_arm = Vector3(-0.25, -0.62, 0.70).normalized()
			r_fore = Vector3(-0.18, -0.45, 0.85).normalized()
			blade_up = Vector3(-0.22, -0.78, 0.55).normalized()
			l_arm = Vector3(0.18, 0.15, 0.96).normalized()
			l_fore = Vector3(0.10, 0.25, 0.96).normalized()
			blend_speed = 10.0

		"exec_stab":
			# Player's heroic 0 HP Death Execution lunging chest impale (+Z)!
			var lunge := ease(minf(t * 1.6, 1.0), 0.3)
			piv_off = Vector3(0, 0.12 * sin(t * PI), 0.95 * lunge)
			spine_rot = Vector3(0.32 * lunge, 0.42 * lunge, 0.0)
			r_arm = Vector3(-0.05, 0.10, 0.99).normalized()
			r_fore = Vector3(0.0, 0.05, 0.99).normalized()
			blade_up = Vector3(0.0, 0.08, 0.99).normalized()
			l_arm = Vector3(0.62, -0.30, 0.65)
			blend_speed = 20.0

		"death":
			# Dramatic stagger to knees & collapse onto stone floor (-Z)!
			var fall := ease(minf(t * 1.25, 1.0), 0.35)
			piv_pitch = -1.32 * fall
			piv_off = Vector3(0, -0.82 * fall, -0.55 * fall)
			spine_rot = Vector3(-0.35 * fall, 0.25 * fall, 0.0)
			r_arm = Vector3(-0.85, -0.35, 0.30)
			l_arm = Vector3(0.85, -0.35, 0.30)
			blend_speed = 10.0

	var k_dt := clampf(delta * blend_speed, 0.0, 1.0)
	_cur_r_arm = _cur_r_arm.lerp(r_arm.normalized(), k_dt).normalized()
	_cur_r_fore = _cur_r_fore.lerp(r_fore.normalized(), k_dt).normalized()
	_cur_l_arm = _cur_l_arm.lerp(l_arm.normalized(), k_dt).normalized()
	_cur_l_fore = _cur_l_fore.lerp(l_fore.normalized(), k_dt).normalized()
	_cur_r_leg = _cur_r_leg.lerp(r_leg.normalized(), k_dt).normalized()
	_cur_r_shin = _cur_r_shin.lerp(r_shin.normalized(), k_dt).normalized()
	_cur_l_leg = _cur_l_leg.lerp(l_leg.normalized(), k_dt).normalized()
	_cur_l_shin = _cur_l_shin.lerp(l_shin.normalized(), k_dt).normalized()
	_cur_spine_rot = _cur_spine_rot.lerp(spine_rot, k_dt)
	_cur_head_rot = _cur_head_rot.lerp(head_rot, k_dt)
	_cur_hips_offset = _cur_hips_offset.lerp(hips_off, k_dt)
	_cur_blade_up = _cur_blade_up.lerp(blade_up.normalized(), k_dt).normalized()
	_cur_pivot_offset = _cur_pivot_offset.lerp(piv_off, k_dt)
	_cur_pivot_yaw = lerpf(_cur_pivot_yaw, piv_yaw, k_dt)
	_cur_pivot_pitch = lerpf(_cur_pivot_pitch, piv_pitch, k_dt)

	_apply_skeleton_pose()
	_sync_equipment_sockets()
	_update_telegraph_vfx(delta)

func _apply_pose_immediate() -> void:
	_apply_skeleton_pose()
	_sync_equipment_sockets()

func _apply_skeleton_pose() -> void:
	if _model_pivot == null:
		return
	_model_pivot.position = _cur_pivot_offset + Vector3(0, _cur_hips_offset.y, 0)
	_model_pivot.rotation = Vector3(_cur_pivot_pitch, _cur_pivot_yaw, 0.0)
	if _skel == null:
		return
	_skel.reset_bone_poses()

	# Torso & Head twists (distributed smoothly across Spine02 -> Spine01 -> Spine)
	_rotate_bone_delta("Spine02", _cur_spine_rot * 0.35)
	_rotate_bone_delta("Spine01", _cur_spine_rot * 0.35)
	_rotate_bone_delta("Spine", _cur_spine_rot * 0.30)
	_rotate_bone_delta("Head", _cur_head_rot)

	# Character-space limb aiming (top-down so child bones read updated parent pose!)
	_aim_bone_dir("RightArm", _cur_r_arm)
	_aim_bone_dir("RightForeArm", _cur_r_fore)
	_aim_bone_dir("LeftArm", _cur_l_arm)
	_aim_bone_dir("LeftForeArm", _cur_l_fore)
	_aim_bone_dir("RightUpLeg", _cur_r_leg)
	_aim_bone_dir("RightLeg", _cur_r_shin)
	_aim_bone_dir("LeftUpLeg", _cur_l_leg)
	_aim_bone_dir("LeftLeg", _cur_l_shin)

func _rotate_bone_delta(bname: String, euler: Vector3) -> void:
	if not _bones.has(bname):
		return
	var idx: int = _bones[bname]
	var rest_q := _skel.get_bone_rest(idx).basis.orthonormalized().get_rotation_quaternion()
	var dq := Quaternion.from_euler(euler)
	_skel.set_bone_pose_rotation(idx, (rest_q * dq).normalized())

func _aim_bone_dir(bname: String, target_dir: Vector3) -> void:
	if not _bones.has(bname):
		return
	var idx: int = _bones[bname]
	var parent_idx := _skel.get_bone_parent(idx)
	var cur_global := _skel.get_bone_global_pose(idx)
	var cur_y := cur_global.basis.y.normalized()
	var tgt := target_dir.normalized()
	if cur_y.length_squared() < 0.001 or tgt.length_squared() < 0.001:
		return
	var delta_q := _shortest_arc_quat(cur_y, tgt)
	var new_global_q := (delta_q * cur_global.basis.orthonormalized().get_rotation_quaternion()).normalized()
	if parent_idx >= 0:
		var parent_q := _skel.get_bone_global_pose(parent_idx).basis.orthonormalized().get_rotation_quaternion()
		_skel.set_bone_pose_rotation(idx, (parent_q.inverse() * new_global_q).normalized())
	else:
		_skel.set_bone_pose_rotation(idx, new_global_q)

func _shortest_arc_quat(from_v: Vector3, to_v: Vector3) -> Quaternion:
	var a := from_v.normalized()
	var b := to_v.normalized()
	var d := clampf(a.dot(b), -1.0, 1.0)
	if d > 0.9999:
		return Quaternion.IDENTITY
	if d < -0.9999:
		var ortho := a.cross(Vector3.RIGHT)
		if ortho.length_squared() < 0.001:
			ortho = a.cross(Vector3.FORWARD)
		return Quaternion(ortho.normalized(), PI)
	return Quaternion(a, b)

func _bone_local_pos(bname: String) -> Vector3:
	if _skel == null or not _bones.has(bname):
		return Vector3(0, 1.2 * _body_scale, 0)
	var idx: int = _bones[bname]
	# Convert from skeleton space into EBCharacterRig local space (safe even before entering SceneTree!)
	var bp := _skel.get_bone_global_pose(idx).origin
	var n: Node = _skel
	var xform := Transform3D.IDENTITY
	while n != null and n != self:
		if n is Node3D:
			xform = (n as Node3D).transform * xform
		n = n.get_parent()
	return xform * bp

func _sync_equipment_sockets() -> void:
	if _skel == null:
		return
	# Right hand weapon socket: exact palm position + crisp blade orientation in rig local space
	var r_hand := _bone_local_pos("RightHand")
	var r_elbow := _bone_local_pos("RightForeArm")
	var r_fdir := (r_hand - r_elbow).normalized()
	if r_fdir.length_squared() < 0.01:
		r_fdir = Vector3(0, 0, -1)
	var palm_pos := r_hand + r_fdir * (0.04 * _body_scale)
	# Convert character-space blade aim (+Z forward) into rig local space (-Z forward via _model_pivot rotation)
	var blade_y := (_model_pivot.basis.orthonormalized() * _cur_blade_up).normalized()
	var blade_x := r_fdir.cross(blade_y)
	if blade_x.length_squared() < 0.001:
		blade_x = Vector3.RIGHT
	blade_x = blade_x.normalized()
	var blade_z := blade_x.cross(blade_y).normalized()
	blade_x = blade_y.cross(blade_z).normalized()
	socket_weapon_r.transform = Transform3D(Basis(blade_x, blade_y, blade_z), palm_pos)

	# Left forearm shield (or dual-wield offhand blade) socket
	var l_hand := _bone_local_pos("LeftHand")
	var l_elbow := _bone_local_pos("LeftForeArm")
	var l_fdir := (l_hand - l_elbow).normalized()
	if l_fdir.length_squared() < 0.01:
		l_fdir = Vector3(0, 0, -1)
	if _has_shield:
		# Strapped cleanly on outer left forearm (+X is character left, +Z is forward!)
		var is_blk := (_pose == "block" or _pose == "block_hit")
		var sh_pos := l_elbow.lerp(l_hand, 0.68) + (Vector3(-0.04, 0.06, 0.14) if is_blk else Vector3(0.11, 0.02, 0.09)) * _body_scale
		var sh_z := (Vector3(0.16, 0.04, 0.98) if is_blk else Vector3(0.72, 0.06, 0.69)).normalized()
		var sh_y := Vector3.UP
		var sh_x := sh_y.cross(sh_z).normalized()
		sh_y = sh_z.cross(sh_x).normalized()
		socket_shield_l.transform = Transform3D(Basis(sh_x, sh_y, sh_z), sh_pos)
	else:
		var l_palm := l_hand + l_fdir * (0.04 * _body_scale)
		var lb_y := (_model_pivot.basis.orthonormalized() * Vector3(0.28, 0.85, 0.44).normalized()).normalized()
		var lb_x := l_fdir.cross(lb_y)
		if lb_x.length_squared() < 0.001:
			lb_x = Vector3.RIGHT
		lb_x = lb_x.normalized()
		var lb_z := lb_x.cross(lb_y).normalized()
		socket_shield_l.transform = Transform3D(Basis(lb_x, lb_y, lb_z), l_palm)

func _update_telegraph_vfx(delta: float) -> void:
	if _telegraph_light == null or _telegraph_blade_mesh == null:
		return
	if _telegraph_color.a > 0.05:
		_telegraph_light.light_color = _telegraph_color
		_telegraph_light.light_energy = lerpf(_telegraph_light.light_energy, 4.2, delta * 20.0)
		_telegraph_blade_mesh.visible = true
		_telegraph_mat.albedo_color = Color(_telegraph_color.r, _telegraph_color.g, _telegraph_color.b, 0.58)
		_telegraph_mat.emission = _telegraph_color
		_telegraph_mat.emission_energy_multiplier = 4.8
	else:
		_telegraph_light.light_energy = lerpf(_telegraph_light.light_energy, 0.0, delta * 14.0)
		_telegraph_blade_mesh.visible = false

func _dir_vec(dir: int) -> Vector2:
	match dir:
		EBTypes.Dir8.RIGHT: return Vector2(1.0, 0.0)
		EBTypes.Dir8.LEFT: return Vector2(-1.0, 0.0)
		EBTypes.Dir8.UP: return Vector2(0.0, 1.0)
		EBTypes.Dir8.DOWN: return Vector2(0.0, -1.0)
		EBTypes.Dir8.UP_RIGHT: return Vector2(0.7, 0.7)
		EBTypes.Dir8.UP_LEFT: return Vector2(-0.7, 0.7)
		EBTypes.Dir8.DOWN_RIGHT: return Vector2(0.7, -0.7)
		EBTypes.Dir8.DOWN_LEFT: return Vector2(-0.7, -0.7)
	return Vector2(1.0, 0.0)
