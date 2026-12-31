class_name EBSkinnedRig
extends EBCharacterRig

## Photorealistic CC0 Skinned Skeletal Character Rig (Universal Mixamo 24-bone).
## Supports ALL 11 CC0 Rigged Characters, ALL 21 Sculpted Weapons (via exact
## principal-axis hilt->tip quaternion alignment), ALL 5 Shields, AND live
## swappable 3D Helmets mounted on the Head bone!

static var _scene_cache: Dictionary = {}

var _model_pivot: Node3D
var _char_instance: Node3D
var _skel: Skeleton3D
var _bones: Dictionary = {}

var _is_player: bool = false
var _body_scale: float = 1.0
var _model_key: String = "knight"
var _weapon_key: String = "longsword"
var _shield_key: String = "black_knight_shield"
var _helm_key: String = ""
var _is_dual_wield: bool = false
var _has_shield: bool = true

var _weapon_holder_r: Node3D
var _weapon_holder_l: Node3D
var _shield_holder_l: Node3D
var _helm_holder: Node3D
var _telegraph_light: OmniLight3D
var _telegraph_blade_mesh: MeshInstance3D
var _telegraph_mat: StandardMaterial3D
var _crown_aura: Node3D = null
var _cape_extra: MeshInstance3D = null

var _clock: float = 0.0
var _loco_speed: float = 0.0

var _cur_r_arm := Vector3(-0.42, -0.52, 0.72)
var _cur_r_fore := Vector3(-0.18, 0.32, 0.92)
var _cur_l_arm := Vector3(0.56, -0.54, 0.62)
var _cur_l_fore := Vector3(0.16, 0.12, 0.96)
var _cur_r_leg := Vector3(-0.08, -0.96, -0.24)
var _cur_r_shin := Vector3(-0.06, -0.96, -0.26)
var _cur_l_leg := Vector3(0.08, -0.96, 0.24)
var _cur_l_shin := Vector3(0.06, -0.98, 0.14)
var _cur_spine_rot := Vector3.ZERO
var _cur_head_rot := Vector3.ZERO
var _cur_hips_offset := Vector3.ZERO
var _cur_blade_up := Vector3(-0.30, 0.88, 0.35)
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

func build(p_archetype: int, primary_hex: String = "#9aa6b8", glow_hex: String = "#69d2ff", is_player: bool = false, model_override: String = "", weapon_override: String = "", shield_override: String = "", scale_override: float = -1.0) -> void:
	archetype = p_archetype
	_is_player = is_player

	if not model_override.is_empty() and EBAssetRegistry.CHARACTERS.has(model_override):
		_model_key = model_override
	elif is_player:
		_model_key = "knight"
	else:
		match archetype:
			EBTypes.EnemyArchetype.DUAL_BLADE: _model_key = "inquisitor"
			EBTypes.EnemyArchetype.POLEARM: _model_key = "dragonkin"
			EBTypes.EnemyArchetype.HEAVY_SHIELD: _model_key = "captain"
			EBTypes.EnemyArchetype.GIANT_TITAN: _model_key = "brute"
			_: _model_key = "knight"

	match archetype:
		EBTypes.EnemyArchetype.DUAL_BLADE:
			_body_scale = 0.98
			_is_dual_wield = true
			_has_shield = false
			_weapon_key = "chaos_katana" if weapon_override.is_empty() else weapon_override
		EBTypes.EnemyArchetype.POLEARM:
			_body_scale = 1.12
			_is_dual_wield = false
			_has_shield = false
			_weapon_key = "halberd" if weapon_override.is_empty() else weapon_override
		EBTypes.EnemyArchetype.HEAVY_SHIELD:
			_body_scale = 1.16
			_is_dual_wield = false
			_has_shield = true
			_weapon_key = "inquisitor_mace" if weapon_override.is_empty() else weapon_override
			_shield_key = "black_knight_shield" if shield_override.is_empty() else shield_override
		EBTypes.EnemyArchetype.GIANT_TITAN:
			_body_scale = 1.40
			_is_dual_wield = false
			_has_shield = false
			_weapon_key = "battle_axe" if weapon_override.is_empty() else weapon_override
		_:
			_body_scale = 1.0 if is_player else 1.08
			_is_dual_wield = false
			_has_shield = true
			_weapon_key = "longsword" if weapon_override.is_empty() else weapon_override
			_shield_key = "black_knight_shield" if shield_override.is_empty() else shield_override

	if scale_override > 0.1:
		_body_scale = scale_override
	if not shield_override.is_empty():
		_has_shield = true
		_shield_key = shield_override

	var char_info: Dictionary = EBAssetRegistry.CHARACTERS.get(_model_key, EBAssetRegistry.CHARACTERS["knight"])
	rig_height = float(char_info["height"]) * _body_scale

	_model_pivot = Node3D.new()
	_model_pivot.rotation.y = 0.0 # All 11 CC0 GLB characters face +Z natively!
	_model_pivot.scale = Vector3.ONE * _body_scale
	add_child(_model_pivot)

	var ps := _load_scene(String(char_info["path"]))
	if ps != null:
		_char_instance = ps.instantiate()
		_model_pivot.add_child(_char_instance)
		var ap := _find_animation_player(_char_instance)
		if ap != null:
			ap.stop()
		_skel = _find_skeleton(_char_instance)
		if _skel != null:
			_cache_bones()

	# Scale-invariant equipment sockets attached at rig root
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

	# Swappable 3D Helmet Socket tracking Head bone!
	socket_helmet = Node3D.new()
	add_child(socket_helmet)
	_helm_holder = Node3D.new()
	socket_helmet.add_child(_helm_holder)

	var tint := Color.from_string(primary_hex, Color(0.86, 0.90, 0.96))
	var glow := Color.from_string(glow_hex, Color(0.45, 0.80, 1.0)) if not glow_hex.is_empty() else Color.TRANSPARENT
	_apply_pbr_tint(tint, glow, is_player)
	_mount_weapon(_weapon_key, glow)
	if _has_shield:
		_mount_shield(_shield_key, tint)
	elif _is_dual_wield:
		_mount_offhand_blade(_weapon_key, glow)

	_apply_pose_immediate()

func set_locomotion(speed_ratio: float) -> void:
	_loco_speed = clampf(speed_ratio, 0.0, 1.2)
	super.set_locomotion(speed_ratio)

## Real-time 3D visual swap for ALL 146 items (Weapon + Shield + Swappable 3D Helmet + Armor PBR)!
func apply_player_loadout(equipped: Dictionary) -> void:
	var w: Dictionary = EBItemCatalog.get_item(str(equipped.get(EBTypes.EquipSlot.WEAPON, equipped.get("weapon", "wpn_oathborn"))))
	var s: Dictionary = EBItemCatalog.get_item(str(equipped.get(EBTypes.EquipSlot.SHIELD, equipped.get("shield", "shd_wooden"))))
	var h: Dictionary = EBItemCatalog.get_item(str(equipped.get(EBTypes.EquipSlot.HELM, equipped.get("helm", "hlm_steel"))))
	var a: Dictionary = EBItemCatalog.get_item(str(equipped.get(EBTypes.EquipSlot.ARMOR, equipped.get("armor", "arm_leather"))))

	var wkey: String = str(w.get("mesh_key", "longsword"))
	if wkey.is_empty(): wkey = "longsword"
	var wglow := Color.from_string(str(w.get("glow", "")), Color.TRANSPARENT)
	var wcol := Color.from_string(str(w.get("color", "#c0cad8")), Color(0.85, 0.88, 0.94))
	_mount_weapon(wkey, wglow, 1.0, wcol)

	var skey: String = str(s.get("mesh_key", "knight_shield"))
	if skey.is_empty(): skey = "knight_shield"
	var scol := Color.from_string(str(s.get("color", "#8a94a6")), Color(0.85, 0.88, 0.92))
	var sglow := Color.from_string(str(s.get("glow", "")), Color.TRANSPARENT)
	_mount_shield(skey, scol, sglow)

	var hkey: String = str(h.get("mesh_key", ""))
	var hcol := Color.from_string(str(h.get("color", "#9aa4b4")), Color(0.85, 0.88, 0.92))
	var hglow := Color.from_string(str(h.get("glow", "")), Color.TRANSPARENT)
	var char_info: Dictionary = EBAssetRegistry.CHARACTERS.get(_model_key, EBAssetRegistry.CHARACTERS["knight"])
	var hid := str(h.get("id", "hlm_steel"))
	# Mount swappable external 3D helmet cleanly (enveloping scale on built-in-helm knights so ZERO clipping!)
	if hid != "hlm_steel" and not hkey.is_empty():
		_mount_helmet(hkey, hcol, hglow, bool(char_info.get("built_in_helm", false)))
	else:
		_clear_helmet()

	var armor_hex := str(a.get("color", "#b8c6dc"))
	var aglow := Color.from_string(str(a.get("glow", "")), Color.TRANSPARENT)
	var armor_tint := Color.from_string(armor_hex, Color(0.82, 0.88, 0.96)).lerp(Color.WHITE, 0.35)
	_apply_pbr_tint(armor_tint, aglow, true)

func apply_enemy_style(enemy_def: Dictionary) -> void:
	var eid := str(enemy_def.get("id", ""))
	var arch: int = int(enemy_def.get("archetype", EBTypes.EnemyArchetype.SWORD_SHIELD))
	var prof: Dictionary = EBAssetRegistry.enemy_visual_profile(eid, arch)
	var is_gk: bool = bool(enemy_def.get("is_god_king", false)) or eid == "the_god_king"
	var is_dk: bool = bool(enemy_def.get("is_dark_knight", false)) or eid == "the_dark_knight"

	var wkey: String = str(prof.get("weapon", "longsword"))
	var skey: String = str(prof.get("shield", ""))
	var hkey: String = str(prof.get("helm", ""))
	var el_id: int = int(enemy_def.get("element", EBTypes.Element.NONE))
	var el_glow := _element_color(el_id)

	if is_gk:
		_apply_pbr_tint(Color(1.0, 0.84, 0.40), Color(0.38, 0.88, 1.0), false, 0.96, 0.20)
		_mount_weapon("moonlight_greatsword", Color(0.35, 0.88, 1.0), 1.04)
		_mount_shield("heraldic_shield", Color(1.0, 0.85, 0.42), Color.TRANSPARENT)
		_clear_helmet()
		_add_god_king_crown_aura()
	elif is_dk:
		_apply_pbr_tint(Color(0.32, 0.30, 0.40), Color(1.0, 0.20, 0.16), false, 0.92, 0.26)
		_mount_weapon("crimson_greatsword", Color(1.0, 0.20, 0.16), 1.04)
		_mount_shield("black_knight_shield", Color(0.34, 0.32, 0.40), Color.TRANSPARENT)
		_clear_helmet()
	elif eid == "zero_mech":
		# Menacing gunmetal-titanium sci-fi colossus with glowing cyan reactor core!
		_apply_pbr_tint(Color(0.42, 0.54, 0.68), Color(0.28, 0.92, 1.0), false, 0.94, 0.22)
		_mount_weapon("void_shadow_greatsword", Color(0.35, 0.92, 1.0), 1.0)
	else:
		var prim := Color.from_string(str(enemy_def.get("color", "#8a94a6")), Color(0.76, 0.80, 0.86))
		var readable := prim.lerp(Color(0.94, 0.92, 0.88), 0.48)
		_apply_pbr_tint(readable, el_glow, false)
		_mount_weapon(wkey, el_glow, 1.0)
		if not skey.is_empty():
			_has_shield = true
			_mount_shield(skey, readable, Color.TRANSPARENT)
		if not hkey.is_empty():
			var cinfo: Dictionary = EBAssetRegistry.CHARACTERS.get(_model_key, {})
			_mount_helmet(hkey, readable, el_glow, bool(cinfo.get("built_in_helm", false)))

func _element_color(el: int) -> Color:
	match el:
		EBTypes.Element.FIRE: return Color(1.0, 0.42, 0.14)
		EBTypes.Element.ICE: return Color(0.45, 0.88, 1.0)
		EBTypes.Element.SHOCK: return Color(0.55, 0.72, 1.0)
		EBTypes.Element.POISON: return Color(0.42, 0.95, 0.36)
		EBTypes.Element.LIGHT: return Color(1.0, 0.94, 0.62)
		EBTypes.Element.DARK: return Color(0.72, 0.34, 1.0)
		EBTypes.Element.DRAIN: return Color(1.0, 0.24, 0.48)
	return Color.TRANSPARENT

func _add_royal_cape(col: Color) -> void:
	if _cape_extra != null and is_instance_valid(_cape_extra):
		return
	_cape_extra = MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = Vector3(0.62, 1.32, 0.025)
	_cape_extra.mesh = m
	_cape_extra.material_override = EBMaterialsLib.cloth_banner(col)
	_cape_extra.position = Vector3(0, 1.0 * _body_scale, -0.25 * _body_scale)
	_cape_extra.rotation_degrees.x = -9.0
	add_child(_cape_extra)

func _add_god_king_crown_aura() -> void:
	if _crown_aura != null and is_instance_valid(_crown_aura):
		return
	_crown_aura = Node3D.new()
	_crown_aura.position = Vector3(0, rig_height + 0.14, 0)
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
				var grade := tint.lerp(Color.WHITE, 0.55) if boost_hero_sheen else tint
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

## Universal exact-vertex-centroid weapon mounter:
## Aligns pommel -> tip onto +Y, scales strictly proportional to target_len (rig_height * ratio),
## and seats the EXACT 3D leather grip centroid (`grip_pt`) at local (0, 0, 0) = dead center of palm!
static func align_weapon_instance(inst: Node3D, wdef: Dictionary, target_len: float) -> float:
	var pommel: Vector3 = wdef["pommel"]
	var tip: Vector3 = wdef["tip"]
	var grip_pt: Vector3 = wdef.get("grip_pt", pommel.lerp(tip, 0.16))
	var raw_vec := tip - pommel
	var raw_len := maxf(0.05, raw_vec.length())
	var axis := raw_vec / raw_len
	var q: Quaternion
	var d := clampf(axis.dot(Vector3.UP), -1.0, 1.0)
	if d > 0.9999:
		q = Quaternion.IDENTITY
	elif d < -0.9999:
		q = Quaternion(Vector3.RIGHT, PI)
	else:
		q = Quaternion(axis, Vector3.UP)

	var s := target_len / raw_len
	var rotated_grip := q * (grip_pt * s)
	inst.basis = Basis(q) * Basis.from_scale(Vector3.ONE * s)
	inst.position = -rotated_grip
	var tip_y: float = (q * ((tip - grip_pt) * s)).y
	return maxf(0.45, tip_y)

func _mount_weapon(key: String, glow: Color = Color.TRANSPARENT, scale_mult: float = 1.0, tint: Color = Color.WHITE) -> void:
	for c in _weapon_holder_r.get_children():
		c.queue_free()
	var wdef: Dictionary = EBAssetRegistry.WEAPONS.get(key, EBAssetRegistry.WEAPONS["longsword"])
	var ps := _load_scene(String(wdef["path"]))
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	_weapon_holder_r.add_child(inst)
	var target_len: float = rig_height * float(wdef.get("ratio", 0.56)) * scale_mult
	var tip_y := align_weapon_instance(inst, wdef, target_len)
	blade_base.position = Vector3(0, tip_y * 0.16, 0)
	blade_tip.position = Vector3(0, tip_y, 0)
	_grade_equipment_meshes(inst, tint, glow, key == "moonlight" or key == "moonlight_greatsword")

func _mount_offhand_blade(key: String, glow: Color) -> void:
	for c in _weapon_holder_l.get_children():
		c.queue_free()
	var wdef: Dictionary = EBAssetRegistry.WEAPONS.get(key, EBAssetRegistry.WEAPONS["chaos_katana"])
	var ps := _load_scene(String(wdef["path"]))
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	_weapon_holder_l.add_child(inst)
	align_weapon_instance(inst, wdef, rig_height * 0.46)
	_grade_equipment_meshes(inst, Color.WHITE, glow, false)

func _mount_shield(key: String, tint: Color, _glow: Color = Color.TRANSPARENT) -> void:
	for c in _shield_holder_l.get_children():
		c.queue_free()
	var sdef: Dictionary = EBAssetRegistry.SHIELDS.get(key, EBAssetRegistry.SHIELDS["black_knight_shield"])
	var ps := _load_scene(String(sdef["path"]))
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	_shield_holder_l.add_child(inst)
	# Strictly proportional to character stature (e.g. 0.36 * 1.89m = 0.68m tall heater shield!)
	var desired_h: float = rig_height * float(sdef.get("ratio", 0.36))
	var sc: float = desired_h / maxf(0.1, float(sdef.get("raw_h", 0.75)))
	inst.scale = Vector3.ONE * sc
	inst.rotation_degrees = Vector3(float(sdef["tilt_x"]), 0.0, 0.0)
	inst.position = Vector3(0, -float(sdef.get("center_y", 0.38)) * sc, 0.02)
	_grade_equipment_meshes(inst, tint.lerp(Color.WHITE, 0.45), Color.TRANSPARENT, false)

func _clear_helmet() -> void:
	_helm_key = ""
	for c in _helm_holder.get_children():
		c.queue_free()

func _mount_helmet(key: String, tint: Color, glow: Color = Color.TRANSPARENT, envelop_built_in: bool = false) -> void:
	_clear_helmet()
	if not EBAssetRegistry.HELMETS.has(key):
		return
	_helm_key = key
	var hdef: Dictionary = EBAssetRegistry.HELMETS[key]
	var ps := _load_scene(String(hdef["path"]))
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	_helm_holder.add_child(inst)
	# Scale proportional to character head span (~0.17 * rig_height; 1.24x enveloping when over built-in sallet -> ZERO clipping!)
	var desired_h: float = rig_height * (0.215 if envelop_built_in else 0.175)
	var sc: float = desired_h / maxf(0.1, float(hdef.get("raw_h", 0.40)))
	inst.scale = Vector3.ONE * sc
	inst.position = Vector3(0, float(hdef.get("y_off", -0.05)) * sc, 0.015 * _body_scale)
	_grade_equipment_meshes(inst, tint.lerp(Color.WHITE, 0.42), glow, false)

func _grade_equipment_meshes(root_n: Node, tint: Color, glow: Color, strong_glow: bool) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root_n, meshes)
	for mi in meshes:
		if mi.mesh == null:
			continue
		for si in range(mi.mesh.get_surface_count()):
			var sm := mi.get_active_material(si)
			if sm is StandardMaterial3D:
				var m := sm.duplicate() as StandardMaterial3D
				m.albedo_color = tint.lerp(Color.WHITE, 0.62)
				m.metallic = maxf(m.metallic, 0.78)
				m.roughness = minf(m.roughness, 0.30)
				m.rim_enabled = true
				m.rim = 0.62
				m.rim_tint = 0.65
				# Keep sculpted PBR details & engravings crisp — NEVER wash out whole surface with flat emission!
				if strong_glow:
					m.emission_enabled = true
					m.emission = glow if glow.a > 0.2 else Color(0.32, 0.85, 1.0)
					m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
					m.emission_energy_multiplier = 0.45
				elif glow.a > 0.2 and m.emission_enabled:
					m.emission = glow
					m.emission_energy_multiplier = 0.65
				elif glow.a > 0.2:
					m.emission_enabled = true
					m.emission = glow
					m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
					m.emission_energy_multiplier = 0.12
				mi.set_surface_override_material(si, m)

func _cache_bones() -> void:
	_bones.clear()
	_skel.reset_bone_poses()
	for i in range(_skel.get_bone_count()):
		_bones[_skel.get_bone_name(i)] = i

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D: return n as Skeleton3D
	for c in n.get_children():
		var f := _find_skeleton(c)
		if f != null: return f
	return null

func _find_animation_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer: return n as AnimationPlayer
	for c in n.get_children():
		var f := _find_animation_player(c)
		if f != null: return f
	return null

func _collect_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D: out.append(n as MeshInstance3D)
	for c in n.get_children(): _collect_meshes(c, out)

func _process(delta: float) -> void:
	_clock += delta
	_pose_time += delta
	var t := clampf(_pose_time / maxf(0.05, _pose_duration), 0.0, 1.0)

	if t >= 1.0 and _pose not in ["idle", "walk", "run", "block", "staggered", "clash", "death", "phase_kneel"]:
		_pose = "idle"
		_pose_time = 0.0
		_telegraph_color = Color.TRANSPARENT

	var breath := sin(_clock * 2.5) * 0.04
	var r_arm := Vector3(-0.42, -0.52 + breath, 0.72)
	var r_fore := Vector3(-0.18, 0.32 + breath, 0.92)
	var l_arm := Vector3(0.56, -0.54 - breath, 0.62)
	var l_fore := Vector3(0.16, 0.12, 0.96)
	var r_leg := Vector3(-0.08, -0.96, -0.24)
	var r_shin := Vector3(-0.06, -0.96, -0.26)
	var l_leg := Vector3(0.08, -0.96, 0.24)
	var l_shin := Vector3(0.06, -0.98, 0.14)
	var spine_rot := Vector3(0.05, 0.22, 0.0)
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
			r_arm = Vector3(-0.36, -0.78, 0.42 - s * 0.22)
			r_fore = Vector3(-0.18, -0.35, 0.90 - s * 0.15)
			blade_up = Vector3(-0.25, 0.35, 0.88)
			l_arm = Vector3(0.46, -0.62, 0.60 + s * 0.18)
			l_fore = Vector3(0.10, 0.05, 0.98)
			blend_speed = 14.0
		"windup":
			var coil := ease(t, 0.45)
			var dv := _dir_vec(_pose_dir)
			r_arm = Vector3(-0.55 - dv.x * 0.55, 0.35 + dv.y * 0.55, 0.35 - coil * 0.45).normalized()
			r_fore = Vector3(-0.30 - dv.x * 0.45, 0.65 + dv.y * 0.40, 0.55 - coil * 0.35).normalized()
			blade_up = Vector3(-dv.x * 0.65, 0.72 + dv.y * 0.35, -0.25).normalized()
			l_arm = Vector3(0.48, -0.25, 0.82)
			l_fore = Vector3(0.12, 0.20, 0.95)
			spine_rot = Vector3(-0.10 * coil, (-0.52 if dv.x <= 0.0 else 0.52) * coil, 0.08 * dv.x * coil)
			hips_off = Vector3(0, -0.09 * coil, -0.10 * coil)
			blend_speed = 18.0
		"swing", "jump_finisher":
			var snap := ease(minf(t * 2.1, 1.0), 0.25)
			var dv := _dir_vec(_pose_dir)
			r_arm = Vector3(lerpf(-0.65, 0.55, snap) * (1.0 if dv.x >= 0.0 else -1.0), lerpf(0.55, -0.35, snap), 0.88).normalized()
			r_fore = Vector3(lerpf(-0.35, 0.65, snap) * (1.0 if dv.x >= 0.0 else -1.0), lerpf(0.45, -0.20, snap), 0.96).normalized()
			blade_up = Vector3(dv.x * 0.78, lerpf(0.85, -0.35, snap), 0.75).normalized()
			spine_rot = Vector3(0.24 * snap, lerpf(-0.48, 0.62, snap) * (1.0 if dv.x >= 0.0 else -1.0), 0.0)
			piv_off = Vector3(0, (sin(t * PI) * 0.55) if _pose == "jump_finisher" else 0.0, 0.38 * sin(t * PI))
			blend_speed = 28.0
		"parry":
			var k := sin(t * PI)
			r_arm = Vector3(-0.10, 0.15, 0.96).normalized()
			r_fore = Vector3(0.42, 0.58, 0.68).normalized()
			blade_up = Vector3(0.68, 0.62, 0.36).normalized()
			l_arm = Vector3(0.58, -0.35, 0.70)
			spine_rot = Vector3(-0.12 * k, -0.38 * k, -0.08 * k)
			piv_off = Vector3(0, 0, -0.14 * k)
			blend_speed = 34.0
		"dodge_l", "dodge_r":
			var sgn := 1.0 if _pose == "dodge_l" else -1.0
			var k := sin(t * PI)
			piv_off = Vector3(sgn * 0.68 * k, -0.20 * k, -0.14 * k)
			spine_rot = Vector3(0.24 * k, -sgn * 0.30 * k, -sgn * 0.35 * k)
			r_arm = Vector3(-0.55, -0.50, 0.62)
			l_arm = Vector3(0.55, -0.35, 0.75)
			l_leg = Vector3(0.24 * k, -0.88, 0.32)
			r_leg = Vector3(-0.24 * k, -0.88, -0.18)
			blend_speed = 26.0
		"block":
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
			var arc := sin(t * PI)
			piv_off = Vector3(0, 0.42 * arc, -1.15 * ease(t, 0.5))
			spine_rot = Vector3(0.28, -0.25, 0.0)
			r_arm = Vector3(-0.75, 0.35, 0.45).normalized()
			r_fore = Vector3(-0.45, 0.55, 0.65).normalized()
			l_arm = Vector3(0.65, -0.15, 0.72)
			blend_speed = 18.0
		"phase_retreat":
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
			spine_rot = Vector3(-0.08, -0.22, 0.0)
			r_arm = Vector3(-0.25, -0.62, 0.70).normalized()
			r_fore = Vector3(-0.18, -0.45, 0.85).normalized()
			blade_up = Vector3(-0.22, -0.78, 0.55).normalized()
			l_arm = Vector3(0.18, 0.15, 0.96).normalized()
			l_fore = Vector3(0.10, 0.25, 0.96).normalized()
			blend_speed = 10.0
		"exec_stab":
			var lunge := ease(minf(t * 1.6, 1.0), 0.3)
			piv_off = Vector3(0, 0.12 * sin(t * PI), 0.95 * lunge)
			spine_rot = Vector3(0.32 * lunge, 0.42 * lunge, 0.0)
			r_arm = Vector3(-0.05, 0.10, 0.99).normalized()
			r_fore = Vector3(0.0, 0.05, 0.99).normalized()
			blade_up = Vector3(0.0, 0.08, 0.99).normalized()
			l_arm = Vector3(0.62, -0.30, 0.65)
			blend_speed = 20.0
		"death":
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

	_rotate_bone_delta("Spine02", _cur_spine_rot * 0.35)
	_rotate_bone_delta("Spine01", _cur_spine_rot * 0.35)
	_rotate_bone_delta("Spine", _cur_spine_rot * 0.30)
	_rotate_bone_delta("Head", _cur_head_rot)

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
	_skel.set_bone_pose_rotation(idx, (rest_q * Quaternion.from_euler(euler)).normalized())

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
	if d > 0.9999: return Quaternion.IDENTITY
	if d < -0.9999:
		var ortho := a.cross(Vector3.RIGHT)
		if ortho.length_squared() < 0.001: ortho = a.cross(Vector3.FORWARD)
		return Quaternion(ortho.normalized(), PI)
	return Quaternion(a, b)

func _bone_local_xform(bname: String) -> Transform3D:
	if _skel == null or not _bones.has(bname):
		return Transform3D(Basis.IDENTITY, Vector3(0, 1.2 * _body_scale, 0))
	var idx: int = _bones[bname]
	var bp := _skel.get_bone_global_pose(idx)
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
	var cinfo: Dictionary = EBAssetRegistry.CHARACTERS.get(_model_key, {})
	var palm_ratio: float = float(cinfo.get("palm_ratio", 0.34))

	# Right hand weapon socket: proportional palm center past wrist so ALL 11 rigs (1.5m..3.4m) grip dead-center!
	var r_hand := _bone_local_xform("RightHand").origin
	var r_elbow := _bone_local_xform("RightForeArm").origin
	var r_seg := r_hand - r_elbow
	var r_flen := maxf(0.12, r_seg.length())
	var r_fdir := (r_seg / r_flen) if r_seg.length_squared() > 0.0001 else Vector3(0, 0, 1)
	var palm_pos := r_hand + r_fdir * (r_flen * palm_ratio)

	# Keep blade naturally coupled to forearm plane (prevents awkward wrist snapping on windups!)
	var desired_blade_y := (_model_pivot.basis.orthonormalized() * _cur_blade_up).normalized()
	var blade_y := desired_blade_y.lerp((r_fdir * 0.30 + Vector3.UP * 0.95).normalized(), 0.20).normalized()
	var blade_x := r_fdir.cross(blade_y)
	if blade_x.length_squared() < 0.001: blade_x = Vector3.RIGHT
	blade_x = blade_x.normalized()
	var blade_z := blade_x.cross(blade_y).normalized()
	blade_x = blade_y.cross(blade_z).normalized()
	socket_weapon_r.transform = Transform3D(Basis(blade_x, blade_y, blade_z), palm_pos)

	# Left forearm shield (snugly strapped directly onto outer vambrace — ZERO floating gap!) or dual offhand blade
	var l_hand := _bone_local_xform("LeftHand").origin
	var l_elbow := _bone_local_xform("LeftForeArm").origin
	var l_seg := l_hand - l_elbow
	var l_flen := maxf(0.12, l_seg.length())
	var l_fdir := (l_seg / l_flen) if l_seg.length_squared() > 0.0001 else Vector3(0, 0, 1)
	if _has_shield:
		var is_blk := (_pose == "block" or _pose == "block_hit")
		var sh_z := (Vector3(0.14, 0.04, 0.99) if is_blk else Vector3(0.68, 0.05, 0.73)).normalized()
		# Offset cleanly outside left fingers/gauntlet so ZERO fingers ever clip through the shield front face!
		var sh_pos := l_elbow.lerp(l_hand, 0.62) + sh_z * (l_flen * 0.50 + 0.09)
		var sh_y := Vector3.UP
		var sh_x := sh_y.cross(sh_z).normalized()
		sh_y = sh_z.cross(sh_x).normalized()
		socket_shield_l.transform = Transform3D(Basis(sh_x, sh_y, sh_z), sh_pos)
	else:
		var l_palm := l_hand + l_fdir * (l_flen * palm_ratio)
		var lb_y := (_model_pivot.basis.orthonormalized() * Vector3(0.28, 0.85, 0.44).normalized()).normalized()
		var lb_x := l_fdir.cross(lb_y)
		if lb_x.length_squared() < 0.001: lb_x = Vector3.RIGHT
		lb_x = lb_x.normalized()
		var lb_z := lb_x.cross(lb_y).normalized()
		socket_shield_l.transform = Transform3D(Basis(lb_x, lb_y, lb_z), l_palm)

	# Swappable 3D Helmet Socket tracking Head bone cleanly!
	if not _helm_key.is_empty():
		var head_xf := _bone_local_xform("Head")
		socket_helmet.transform = Transform3D(head_xf.basis.orthonormalized(), head_xf.origin)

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
