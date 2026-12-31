class_name EBSkinnedRig
extends EBCharacterRig

## A pose drives the arm and wrist bones. Equipment follows the two grip
## frames baked into the skin; it never interpolates separately from the hand.
const Fit = preload("res://src/characters/gear_fit.gd")
const PLAYER_HEIGHT := 1.89

static var _scene_cache: Dictionary = {}

var duel_opponent_height := 0.0

var _model_pivot: Node3D
var _char_instance: Node3D
var _skel: Skeleton3D
var _bones: Dictionary = {}
var _skeleton_to_body := Transform3D.IDENTITY
var _right_grip := Transform3D.IDENTITY
var _left_grip := Transform3D.IDENTITY
var _palm_width: float
var _palm_radius: float
var _grip_offset_r: Vector3
var _grip_offset_l: Vector3
var _weapon_length: float
var _right_frame := Basis.IDENTITY
var _left_frame := Basis.IDENTITY

var _is_player: bool = false
var _body_scale: float = 1.0
var _model_key: String = ""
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
var _blade_materials: Array[Dictionary] = []
var _lit := false
var _crown_aura: Node3D = null
var _clock: float = 0.0

var _cur_r_arm := Vector3(-0.32, -0.89, 0.32)
var _cur_r_fore := Vector3(-0.13, 0.07, 0.98)
var _cur_l_arm := Vector3(0.34, -0.85, 0.39)
var _cur_l_fore := Vector3(-0.17, 0.04, 0.98)
var _cur_r_leg := Vector3(-0.08, -0.96, -0.24)
var _cur_r_shin := Vector3(-0.06, -0.96, -0.26)
var _cur_l_leg := Vector3(0.08, -0.96, 0.24)
var _cur_l_shin := Vector3(0.06, -0.98, 0.14)
var _cur_spine_rot := Vector3.ZERO
var _cur_head_rot := Vector3.ZERO
var _cur_hips_offset := Vector3.ZERO
var _cur_blade_up := Vector3(-0.20, 0.94, 0.28)
var _cur_pivot_offset := Vector3.ZERO
var _cur_pivot_yaw := 0.0
var _cur_pivot_pitch := 0.0

func _ready() -> void:
	# Skeleton3D only evaluates hierarchical pose changes in the scene tree.
	if _skel:
		_apply_pose_immediate()

static func _load_scene(path: String) -> PackedScene:
	if _scene_cache.has(path):
		return _scene_cache[path]
	if ResourceLoader.exists(path):
		var ps := load(path) as PackedScene
		if ps != null:
			_scene_cache[path] = ps
			return ps
	return null

func build(p_archetype: int, primary_hex: String = "#9aa6b8", glow_hex: String = "", is_player: bool = false, model_override: String = "", weapon_override: String = "", shield_override: String = "", scale_override: float = -1.0) -> void:
	_create_sockets()
	archetype = p_archetype
	_is_player = is_player
	var defaults := EBAssetRegistry.enemy_visual_profile("", archetype)
	var model: String = defaults.model if model_override.is_empty() else model_override
	var multiplier: float = scale_override if scale_override > 0 else (1.0 if is_player else defaults.scale)
	_set_body(model, multiplier)
	var tint := Color.from_string(primary_hex, Color.WHITE)
	var glow := Color.from_string(glow_hex, Color.TRANSPARENT)
	_apply_pbr_tint(tint, glow, is_player)
	_equip_hands(defaults.weapon if weapon_override.is_empty() else weapon_override,
		defaults.shield if shield_override.is_empty() else shield_override, tint, glow)
	_apply_pose_immediate()

func _create_sockets() -> void:
	if _model_pivot:
		return
	_model_pivot = Node3D.new()
	add_child(_model_pivot)
	socket_armor = _model_pivot
	socket_weapon_r = Node3D.new()
	add_child(socket_weapon_r)
	_weapon_holder_r = Node3D.new()
	socket_weapon_r.add_child(_weapon_holder_r)

	blade_base = Marker3D.new()
	socket_weapon_r.add_child(blade_base)
	blade_tip = Marker3D.new()
	socket_weapon_r.add_child(blade_tip)

	_telegraph_light = OmniLight3D.new()
	_telegraph_light.light_energy = 0.0
	_telegraph_light.omni_range = 3.2
	_telegraph_light.visible = false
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

func _set_body(key: String, multiplier: float) -> void:
	if key == _model_key and is_equal_approx(_body_scale, multiplier):
		return
	var info: Dictionary = EBAssetRegistry.CHARACTERS[key]
	if _char_instance:
		_clear_holder(_model_pivot)
	_model_key = key
	_body_scale = multiplier
	rig_height = float(info.height) * multiplier
	_model_pivot.scale = Vector3.ONE * multiplier
	_char_instance = _load_scene(info.path).instantiate() as Node3D
	_model_pivot.add_child(_char_instance)
	for ap: AnimationPlayer in _char_instance.find_children("*", "AnimationPlayer", true, false):
		ap.stop()
		ap.active = false
	_skel = _char_instance.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_cache_bones()
	_skeleton_to_body = Transform3D.IDENTITY
	var n: Node = _skel
	while n != _model_pivot:
		if n is Node3D:
			_skeleton_to_body = n.transform * _skeleton_to_body
		n = n.get_parent()
	if not _skel.has_meta("grip_r") or not _skel.has_meta("grip_l"):
		push_error("Missing baked hand frames on %s. Reimport the character GLB." % key)
		return
	_right_grip = _skel.get_meta("grip_r")
	_left_grip = _skel.get_meta("grip_l")
	_palm_width = float(_skel.get_meta("grip_width")) * multiplier
	_palm_radius = float(_skel.get_meta("grip_radius")) * multiplier
	var units := _skeleton_to_body.basis.y.length()
	_grip_offset_r = _right_grip.basis.transposed() * _right_grip.origin * units
	_grip_offset_l = _left_grip.basis.transposed() * _left_grip.origin * units
	_right_frame = Basis.IDENTITY
	_left_frame = Basis.IDENTITY

func _equip_hands(weapon: String, shield: String, tint: Color, glow: Color) -> void:
	_is_dual_wield = archetype == EBTypes.EnemyArchetype.DUAL_BLADE
	_has_shield = not shield.is_empty() and not _is_dual_wield
	_clear_holder(_shield_holder_l)
	_clear_holder(_weapon_holder_l)
	_shield_key = ""
	_mount_weapon(weapon, glow)
	if _has_shield:
		_mount_shield(shield, tint)
	elif _is_dual_wield:
		_mount_offhand_blade(weapon, glow)

func _fit_player_body(armor: Dictionary, unarmed := false) -> void:
	_create_sockets()
	_is_player = true
	archetype = EBTypes.EnemyArchetype.SWORD_SHIELD
	var body_key := str(armor.get("mesh_key", "knight"))
	_set_body(body_key, PLAYER_HEIGHT / float(EBAssetRegistry.CHARACTERS[body_key].height))
	if unarmed:
		Fit.relax_hands(_char_instance)
	var tint := Color.from_string(str(armor.get("color", "#b8c6dc")), Color(0.82, 0.88, 0.96))
	var glow := Color.from_string(str(armor.get("glow", "")), Color.TRANSPARENT)
	_apply_pbr_tint(tint, glow, true)

## For a fresh, armor-only shop mannequin. Leave the chest readable and
## keep the hands at rest instead of grasping an invisible sword and shield.
func display_armor(armor: Dictionary) -> void:
	_fit_player_body(armor, true)
	_has_shield = false
	_cur_r_arm = Vector3(-0.32, -0.94, -0.04).normalized()
	_cur_l_arm = Vector3(0.32, -0.94, -0.04).normalized()
	_cur_r_fore = Vector3(0.06, -0.96, 0.27).normalized()
	_cur_l_fore = Vector3(-0.06, -0.96, 0.27).normalized()
	_cur_blade_up = Vector3(0, 0.27, 0.96).normalized()
	set_process(false)
	_apply_pose_immediate()

func apply_player_loadout(equipped: Dictionary) -> void:
	var w: Dictionary = EBItemCatalog.get_item(str(equipped.get(EBTypes.EquipSlot.WEAPON, equipped.get("weapon", "wpn_oathborn"))))
	var s: Dictionary = EBItemCatalog.get_item(str(equipped.get(EBTypes.EquipSlot.SHIELD, equipped.get("shield", "shd_wooden"))))
	var h: Dictionary = EBItemCatalog.get_item(str(equipped.get(EBTypes.EquipSlot.HELM, equipped.get("helm", "hlm_steel"))))
	var a: Dictionary = EBItemCatalog.get_item(str(equipped.get(EBTypes.EquipSlot.ARMOR, equipped.get("armor", "arm_leather"))))

	_fit_player_body(a)
	_has_shield = true
	_is_dual_wield = false
	_clear_holder(_weapon_holder_l)
	if _crown_aura:
		_crown_aura.free()
		_crown_aura = null
	var wkey: String = str(w.get("mesh_key", "longsword"))
	if wkey.is_empty(): wkey = "longsword"
	var wglow := Color.from_string(str(w.get("glow", "")), Color.TRANSPARENT)
	var wcol := Color.from_string(str(w.get("color", "#c0cad8")), Color(0.85, 0.88, 0.94))
	_mount_weapon(wkey, wglow, 1.0, wcol)

	var skey: String = str(s.get("mesh_key", "knight_shield"))
	if skey.is_empty(): skey = "knight_shield"
	var scol := Color.from_string(str(s.get("color", "#8a94a6")), Color(0.85, 0.88, 0.92))
	_mount_shield(skey, scol)

	var hkey: String = str(h.get("mesh_key", ""))
	var hcol := Color.from_string(str(h.get("color", "#9aa4b4")), Color(0.85, 0.88, 0.92))
	var hglow := Color.from_string(str(h.get("glow", "")), Color.TRANSPARENT)
	if not hkey.is_empty():
		_mount_helmet(hkey, hcol, hglow)
	else:
		_clear_helmet()

	_apply_pose_immediate()

func apply_enemy_style(enemy_def: Dictionary) -> void:
	_create_sockets()
	_is_player = false
	var eid := str(enemy_def.get("id", ""))
	var arch: int = int(enemy_def.get("archetype", EBTypes.EnemyArchetype.SWORD_SHIELD))
	var prof: Dictionary = EBAssetRegistry.enemy_visual_profile(eid, arch)
	archetype = arch
	_set_body(prof.model, float(prof.scale))
	_clear_helmet()
	if _crown_aura and not enemy_def.get("is_god_king", false):
		_crown_aura.free()
		_crown_aura = null
	var tint := Color.from_string(str(enemy_def.get("color", "#8a94a6")), Color.WHITE).lerp(Color.WHITE, 0.42)
	var glow := _element_color(int(enemy_def.get("element", EBTypes.Element.NONE)))
	if bool(enemy_def.get("is_god_king", false)):
		tint = Color(1.0, 0.84, 0.40)
		glow = Color(0.35, 0.88, 1.0)
		_apply_pbr_tint(tint, glow, false, 0.92, 0.36)
		_add_god_king_crown_aura()
	elif bool(enemy_def.get("is_dark_knight", false)):
		tint = Color(0.32, 0.30, 0.40)
		glow = Color(1.0, 0.20, 0.16)
		_apply_pbr_tint(tint, glow, false, 0.92, 0.36)
	elif eid == "zero_mech":
		tint = Color("223143")
		glow = Color(0.28, 0.92, 1.0)
		_apply_pbr_tint(tint, Color.TRANSPARENT, false, 0.90, 0.39)
	else:
		_apply_pbr_tint(tint, glow, false)
	if prof.has("helmet"):
		_mount_helmet(prof.helmet, tint, Color.TRANSPARENT)
	_equip_hands(prof.weapon, prof.shield, tint, glow)
	_apply_pose_immediate()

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

func _add_god_king_crown_aura() -> void:
	if _crown_aura != null and is_instance_valid(_crown_aura):
		return
	_crown_aura = Node3D.new()
	_crown_aura.position = Vector3(0, rig_height * 0.113, 0)
	socket_helmet.add_child(_crown_aura)
	var halo := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = rig_height * 0.066
	tm.outer_radius = rig_height * 0.074
	halo.mesh = tm
	halo.scale = Vector3(1.0, 1.9, 1.11)
	halo.material_override = EBMaterialsLib.dark_gold()
	_crown_aura.add_child(halo)
	var gl := OmniLight3D.new()
	gl.light_color = Color(1.0, 0.85, 0.48)
	gl.light_energy = 0.4
	gl.omni_range = 1.35
	_crown_aura.add_child(gl)

func _apply_pbr_tint(tint: Color, glow: Color, boost_hero_sheen: bool, metallic_override: float = -1.0, rough_override: float = -1.0) -> void:
	if _char_instance == null:
		return
	for mi: MeshInstance3D in _char_instance.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for surf_i in range(mi.mesh.get_surface_count()):
			var src_mat := mi.mesh.surface_get_material(surf_i)
			if src_mat is StandardMaterial3D:
				var m := Fit.instance_material(mi, surf_i)
				var grade := tint.lerp(Color.WHITE, 0.28) if boost_hero_sheen else tint
				m.albedo_color = src_mat.albedo_color * grade
				m.metallic = metallic_override if metallic_override >= 0.0 else src_mat.metallic
				m.roughness = rough_override if rough_override >= 0.0 else src_mat.roughness
				m.rim_enabled = true
				m.rim = 0.33 if boost_hero_sheen else 0.28
				m.rim_tint = 0.45
				m.emission = glow if glow.a > 0.1 else src_mat.emission
				m.emission_energy_multiplier = 1.4 if glow.a > 0.1 else src_mat.emission_energy_multiplier

func _clear_holder(holder: Node3D) -> void:
	for part in holder.get_children():
		part.free()

func _place_weapon(holder: Node3D, def: Dictionary, length: float, tint: Color, glow: Color) -> Node3D:
	_clear_holder(holder)
	var inst := _load_scene(def.path).instantiate() as Node3D
	inst.transform = Fit.weapon(def, length, _palm_radius)
	Fit.finish(inst, tint, glow, 0.24 if def.path.ends_with("moonlight_greatsword.glb") else 0.12)
	holder.add_child(inst)
	# The imported X axis can be the blade's *length*. Measure across the
	# shaft in socket space, after rotating the mesh into its grip frame.
	var handle_radius := inst.basis.transposed().x.length() * float(def.radius)
	if handle_radius < 0.91 * _palm_radius:
		var wrap := MeshInstance3D.new()
		wrap.mesh = Fit.grip_wrap()
		wrap.scale = Vector3(_palm_radius, _palm_width, _palm_radius)
		holder.add_child(wrap)
	return inst

func _mount_weapon(key: String, glow: Color = Color.TRANSPARENT, scale_mult: float = 1.0, tint: Color = Color.WHITE) -> void:
	_weapon_key = key
	var def: Dictionary = EBAssetRegistry.WEAPONS[key]
	_weapon_length = rig_height * float(def.ratio) * scale_mult
	if _is_dual_wield:
		_weapon_length = minf(_weapon_length, rig_height * 0.48)
	_blade_materials.clear()
	_lit = false
	var inst := _place_weapon(_weapon_holder_r, def, _weapon_length, tint, glow)
	var start: Vector3 = def.pommel.lerp(def.tip, def.get("head", 0.30))
	blade_base.position = inst.transform * start
	blade_tip.position = inst.transform * def.tip
	_telegraph_light.position = blade_base.position.lerp(blade_tip.position, 0.65)
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_surface_override_material(i) as StandardMaterial3D
			if mat:
				_blade_materials.append({"mat": mat, "on": mat.emission_enabled, "color": mat.emission, "power": mat.emission_energy_multiplier})

func _mount_offhand_blade(key: String, glow: Color) -> void:
	_place_weapon(_weapon_holder_l, EBAssetRegistry.WEAPONS[key], _weapon_length, Color.WHITE, glow)

func _mount_shield(key: String, tint: Color) -> void:
	_clear_holder(_shield_holder_l)
	_shield_key = "black_knight_shield" if key == "black_knight" else key
	var def: Dictionary = EBAssetRegistry.SHIELDS[_shield_key]
	var inst := _load_scene(def.path).instantiate() as Node3D
	var height := rig_height * float(def.ratio)
	inst.transform = Fit.shield(def, height, _palm_width)
	Fit.finish(inst, tint, Color.TRANSPARENT)
	_shield_holder_l.add_child(inst)
	_shield_holder_l.add_child(Fit.shield_grip(def, height, _palm_width))

func _clear_helmet() -> void:
	_helm_key = ""
	_clear_holder(_helm_holder)

func _mount_helmet(key: String, tint: Color, glow: Color) -> void:
	_clear_helmet()
	_helm_key = key
	var hdef: Dictionary = EBAssetRegistry.HELMETS[key]
	var body: Dictionary = EBAssetRegistry.CHARACTERS[_model_key]
	var inst := Fit.helmet(hdef, rig_height * float(hdef.ratio) * float(body.get("helm_scale", 1.0)))
	inst.position = body.get("helm_seat", Vector3(0, -0.036, 0.01)) * rig_height
	Fit.finish(inst, tint, glow)
	_helm_holder.add_child(inst)

func _cache_bones() -> void:
	_bones.clear()
	_skel.reset_bone_poses()
	for i in range(_skel.get_bone_count()):
		_bones[_skel.get_bone_name(i)] = i

func extend_dodge(seconds: float) -> void:
	# Stay off-centre for the same extra time the held input grants in combat.
	if _pose == "dodge_l" or _pose == "dodge_r":
		_pose_duration += seconds

func _process(delta: float) -> void:
	if not _skel or not is_visible_in_tree():
		return
	_clock += delta
	_pose_time += delta
	var t := clampf(_pose_time / maxf(0.05, _pose_duration), 0.0, 1.0)

	if t >= 1.0 and _pose not in ["idle", "walk", "run", "block", "staggered", "clash", "death", "phase_kneel"]:
		_pose = "idle"
		_pose_time = 0.0
		_telegraph_color = Color.TRANSPARENT

	var breath := sin(_clock * 2.5) * 0.04
	var r_arm := Vector3(-0.32, -0.89 + breath, 0.32)
	var r_fore := Vector3(-0.13, 0.07 + breath, 0.98)
	var l_arm := Vector3(0.34, -0.85 - breath, 0.39)
	var l_fore := Vector3(-0.17, 0.04, 0.98)
	var r_leg := Vector3(-0.08, -0.96, -0.24)
	var r_shin := Vector3(-0.06, -0.96, -0.26)
	var l_leg := Vector3(0.08, -0.96, 0.24)
	var l_shin := Vector3(0.06, -0.98, 0.14)
	var spine_rot := Vector3(0.05, 0.22, 0.0)
	var head_rot := Vector3(-0.03, -0.18, 0.0)
	var hips_off := Vector3(0.0, -0.04 + breath * 0.2, 0.0)
	var blade_up := Vector3(-0.20, 0.94, 0.28)
	if _is_player and duel_opponent_height > 0.0:
		# A giant holds its hammer lower and farther out than a swordsman.
		# Move the point into the space between that hand and the torso.
		var high := smoothstep(2.32, 2.94, duel_opponent_height)
		blade_up = Vector3(0.15, 0.98, 0.06).lerp(Vector3(-0.14, 0.93, 0.25), high)
	elif archetype == EBTypes.EnemyArchetype.GIANT_TITAN:
		r_arm = Vector3(-0.45, -0.85, 0.24)
		r_fore = Vector3(-0.28, -0.30 + breath, 0.91)
		blade_up = Vector3(-0.66, 0.68, 0.32)
		l_fore = Vector3(0.25, -0.58, 0.80)
	elif _is_dual_wield:
		blade_up = Vector3(-0.61, 0.65, 0.45)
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
			r_arm = Vector3(-0.68 - dv.x * 0.28, 0.05 + dv.y * 0.35, 0.60 - coil * 0.57).normalized()
			r_fore = Vector3(-dv.x * 0.39, 0.56 + dv.y * 0.21, 0.70).normalized()
			blade_up = Vector3(-dv.x * 0.58, 0.68 + dv.y * 0.20, -0.55).normalized()
			l_arm = Vector3(0.62, -0.62, 0.46)
			l_fore = Vector3(0.25, -0.13, 0.92)
			if archetype == EBTypes.EnemyArchetype.GIANT_TITAN:
				# Open the free arm to counterbalance the hammer, below the face.
				r_arm = Vector3(-0.87, -0.31 + coil * 0.35, 0.36)
				r_fore = Vector3(-0.22, 0.44 + coil * 0.20, 0.76)
				blade_up = Vector3(-0.78, 0.42 + coil * 0.10, 0.17)
				l_arm = Vector3(0.81, -0.43, 0.26)
				l_fore = Vector3(0.36, -0.27, 0.88)
			spine_rot = Vector3(-0.10 * coil, (-0.52 if dv.x <= 0.0 else 0.52) * coil, 0.08 * dv.x * coil)
			hips_off = Vector3(0, -0.09 * coil, -0.10 * coil)
			blend_speed = 18.0
		"swing", "jump_finisher":
			var snap := ease(minf(t * 2.1, 1.0), 0.25)
			var dv := _dir_vec(_pose_dir)
			r_arm = Vector3(lerpf(-0.65, 0.55, snap) * (1.0 if dv.x >= 0.0 else -1.0), lerpf(0.55, -0.35, snap), 0.88).normalized()
			r_fore = Vector3(lerpf(-0.35, 0.65, snap) * (1.0 if dv.x >= 0.0 else -1.0), lerpf(0.45, -0.20, snap), 0.96).normalized()
			blade_up = Vector3(dv.x * 0.78, lerpf(0.85, -0.35, snap), 0.75).normalized()
			if _has_shield:
				# Pull the shield back as the sword crosses the body.
				l_arm = Vector3(0.75, -0.54, 0.25 - 0.60 * snap)
				l_fore = Vector3(0.32, -0.16, 0.88)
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
			l_arm = Vector3(0.01, -0.42, 0.88).normalized()
			l_fore = Vector3(-0.72, 0.22, 0.68).normalized()
			r_arm = Vector3(-0.55, -0.38, 0.68)
			r_fore = Vector3(-0.25, 0.28, 0.90)
			blade_up = Vector3(-0.45, 0.85, 0.24)
			spine_rot = Vector3(0.14, 0.36, 0.0)
			hips_off = Vector3(0, -0.12, -0.08)
			blend_speed = 24.0
		"block_hit":
			var k := sin(t * PI)
			l_arm = Vector3(0.02, -0.40, 0.89).normalized()
			l_fore = Vector3(-0.74, 0.29, 0.66).normalized()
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
			piv_off = Vector3(0, sin(minf(t * 1.4, 1.0) * PI) * 0.35, -0.85 * sin(t * PI))
			piv_yaw = TAU * smoothstep(0.04, 0.88, t)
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
			var fall := smoothstep(0.12, 0.94, t)
			piv_pitch = -1.44 * fall
			piv_off = Vector3(0, 0.083 * rig_height * fall, -0.32 * fall)
			spine_rot = Vector3(-0.06 * fall, 0.25 * fall, 0.0)
			r_arm = Vector3(-0.85, -0.35, 0.30)
			l_arm = Vector3(0.85, -0.35, 0.30)
			blade_up = Vector3(-0.98, -0.12, 0.05)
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
	_cur_pivot_yaw = lerp_angle(_cur_pivot_yaw, piv_yaw, k_dt)
	_cur_pivot_pitch = lerpf(_cur_pivot_pitch, piv_pitch, k_dt)

	_apply_skeleton_pose(delta)
	_sync_equipment_sockets()
	_update_telegraph_vfx(delta)

func _apply_pose_immediate() -> void:
	if not is_inside_tree():
		return
	_apply_skeleton_pose()
	_sync_equipment_sockets()

func _apply_skeleton_pose(dt: float = 1.0) -> void:
	if _model_pivot == null:
		return
	_model_pivot.position = _cur_pivot_offset + Vector3(0, _cur_hips_offset.y, 0)
	_model_pivot.rotation = Vector3(_cur_pivot_pitch, _cur_pivot_yaw, 0.0)
	if _skel == null:
		return
	var last_r := _skel.get_bone_global_pose(_bones["RightForeArm"]).basis.orthonormalized()
	var last_l := _skel.get_bone_global_pose(_bones["LeftForeArm"]).basis.orthonormalized()
	_skel.reset_bone_poses()

	_rotate_bone_delta("Spine02", _cur_spine_rot * 0.35)
	_rotate_bone_delta("Spine01", _cur_spine_rot * 0.35)
	_rotate_bone_delta("Spine", _cur_spine_rot * 0.30)
	_rotate_bone_delta("Head", _cur_head_rot)
	if not _helm_key.is_empty():
		# Closed external helmets replace the embedded head/plume. The original
		# rest scale is restored by reset_bone_poses when the helmet is removed.
		_skel.set_bone_pose_scale(_bones["Head"], Vector3.ONE * 0.16)

	if archetype == EBTypes.EnemyArchetype.POLEARM and not _has_shield:
		_pose_polearm(dt)
	else:
		_aim_bone_dir("RightArm", _cur_r_arm)
		_aim_bone_dir("RightForeArm", _cur_r_fore)
		_aim_bone_dir("LeftArm", _cur_l_arm)
		_aim_bone_dir("LeftForeArm", _cur_l_fore)
		_right_frame = _hand_frame(_cur_r_fore, _cur_blade_up, _right_frame, dt)
		if _has_shield:
			var forward := Vector3(0.46, 0.05, 0.89)
			if _pose == "block" or _pose == "block_hit":
				forward = Vector3(0.06, 0.04, 1.0)
			var normal := (forward + _cur_l_fore * 0.35).normalized()
			_left_frame = _left_frame.slerp(Basis.looking_at(-normal, Vector3.UP), minf(1.0, dt * 24.0))
		else:
			var axis := Vector3(0.52, 0.76, 0.37) if _is_dual_wield else Vector3.UP
			if _is_player:
				axis = _cur_blade_up
			_left_frame = _hand_frame(_cur_l_fore, axis, _left_frame, dt)
	_pose_wrist("RightHand", _right_grip, _right_frame, last_r, dt)
	_pose_wrist("LeftHand", _left_grip, _left_frame, last_l, dt)
	_pose_leg("Right", _cur_r_leg, _cur_r_shin)
	_pose_leg("Left", _cur_l_leg, _cur_l_shin)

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

## Transport the previous edge as the shaft turns. Crossing the parallel
## position during a thrust must not flip the wrist or blade by 180 degrees.
func _hand_frame(reach: Vector3, direction: Vector3, previous: Basis, dt: float) -> Basis:
	var y := direction.normalized()
	if y.is_zero_approx():
		return previous
	var turn := _shortest_arc_quat(previous.y, y)
	if turn.get_angle() > 24.0 * dt:
		turn = Quaternion.IDENTITY.slerp(turn, 24.0 * dt / turn.get_angle())
		y = (turn * previous.y).normalized()
	var x := (turn * previous.x).slide(y).normalized()
	var edge := y.cross(reach)
	if edge.length_squared() > 0.01:
		var roll := x.signed_angle_to(edge.normalized(), y)
		var limit := dt * 16.0 * smoothstep(0.01, 0.15, edge.length_squared())
		x = x.rotated(y, clampf(roll, -limit, limit))
	return Basis(x, y, x.cross(y).normalized())

func _pose_wrist(hand: String, grip: Transform3D, target: Basis, previous: Basis, dt: float) -> void:
	var index: int = _bones[hand]
	var parent := _skel.get_bone_parent(index)
	var fore := _skel.get_bone_global_pose(parent).basis.orthonormalized()
	var desired := _skeleton_to_body.basis.orthonormalized().transposed() * target * grip.basis.transposed()
	# Distribute pronation along the forearm instead of pinching the wrist.
	var rest := _skel.get_bone_rest(index).basis.orthonormalized()
	var delta := fore.transposed() * desired * rest.transposed()
	var twist := atan2(delta.z.x - delta.x.z, delta.x.x + delta.z.z)
	# atan2 has a branch cut at +/-PI. Bound the actual change around the
	# elbow, not the raw angle relative to a freshly reset skeleton.
	var prior_x := _shortest_arc_quat(previous.y, fore.y) * previous.x
	var prior_roll := fore.x.signed_angle_to(prior_x, fore.y)
	var change := angle_difference(prior_roll, twist * 0.62)
	var roll := Quaternion(Vector3.UP, prior_roll + clampf(change, -16.0 * dt, 16.0 * dt))
	_skel.set_bone_pose_rotation(parent, (_skel.get_bone_pose_rotation(parent) * roll).normalized())
	_skel.set_bone_pose_rotation(index, ((fore * Basis(roll)).transposed() * desired).get_rotation_quaternion().normalized())

func _body_joint(name: String) -> Vector3:
	return _skeleton_to_body * _skel.get_bone_global_pose(_bones[name]).origin

## Place both palms on one line BEFORE posing the arms. The centre is
## constrained to both reach spheres, so neither hand needs to stretch.
func _pose_polearm(dt: float) -> void:
	var axis := (Vector3(0.99, 0.02, 0.10) + _cur_blade_up * 0.90).normalized()
	_right_frame = _hand_frame(Vector3.BACK, axis, _right_frame, dt)
	axis = _right_frame.y
	_left_frame = _hand_frame(Vector3.BACK, -axis, _left_frame, dt)
	var half_span := 0.087 * _weapon_length / _body_scale
	var right := _body_joint("RightArm")
	var left := _body_joint("LeftArm")
	var r_limit := _arm_length("Right")
	var l_limit := _arm_length("Left")
	var r_offset := axis * half_span + _right_frame * _grip_offset_r
	var l_offset := -axis * half_span + _left_frame * _grip_offset_l
	var center := right.lerp(left, 0.5) + Vector3(_cur_r_arm.x * 0.12, _cur_r_arm.y * 0.5, 0.91) * minf(r_limit, l_limit)
	for i in 4:
		center = right + r_offset + (center - right - r_offset).limit_length(r_limit)
		center = left + l_offset + (center - left - l_offset).limit_length(l_limit)
	_reach("RightArm", "RightForeArm", "RightHand", center - r_offset, Vector3(-0.62, -1, -0.24))
	_reach("LeftArm", "LeftForeArm", "LeftHand", center - l_offset, Vector3(0.62, -1, -0.24))

func _arm_length(side: String) -> float:
	var elbow := _body_joint(side + "ForeArm")
	return (elbow.distance_to(_body_joint(side + "Arm")) + elbow.distance_to(_body_joint(side + "Hand"))) * 0.985

## Retain the original sole height and foot angle on the ground. A bent-knee
## rest pose cannot be straightened like a human leg (notably the brute).
func _pose_leg(side: String, thigh: Vector3, shin: Vector3) -> void:
	var top := side + "UpLeg"
	var mid := side + "Leg"
	var end := side + "Foot"
	var foot: int = _bones[end]
	var rest := _skel.get_bone_global_rest(foot)
	var hip := _body_joint(top)
	var knee := _body_joint(mid)
	var target := hip + thigh * hip.distance_to(knee) + shin * knee.distance_to(_body_joint(end))
	var lift := maxf(0.0, thigh.z - shin.z - 0.11) * 0.26
	target.y = (_skeleton_to_body * rest).origin.y + lift - (_cur_hips_offset.y + minf(_cur_pivot_offset.y, 0.0)) / _body_scale
	_reach(top, mid, end, target, Vector3(signf(thigh.x) * 0.17, 0, 1))
	var parent := _skel.get_bone_global_pose(_bones[mid]).basis.orthonormalized()
	_skel.set_bone_pose_rotation(foot, (parent.transposed() * rest.basis.orthonormalized()).get_rotation_quaternion())

func _reach(top: String, mid: String, end: String, target: Vector3, pole_dir: Vector3) -> void:
	var start := _body_joint(top)
	var joint := _body_joint(mid)
	var upper := start.distance_to(joint)
	var lower := joint.distance_to(_body_joint(end))
	var ray := (target - start).normalized()
	var dist := clampf(target.distance_to(start), absf(upper - lower) + 0.0001, upper + lower - 0.0001)
	var along := (upper*upper - lower*lower + dist*dist) / (2.0 * dist)
	var pole := pole_dir.slide(ray).normalized()
	var bend := ray * along + pole * sqrt(maxf(0, upper*upper - along*along))
	_aim_bone_dir(top, bend)
	_aim_bone_dir(mid, ray * dist - bend)

func _bone_local_xform(bname: String) -> Transform3D:
	return _model_pivot.transform * _skeleton_to_body * _skel.get_bone_global_pose(_bones[bname])

func _sync_equipment_sockets() -> void:
	if _skel == null:
		return
	# Apply the bind-space offset before stripping centimetre and body scale.
	socket_weapon_r.transform = (_bone_local_xform("RightHand") * _right_grip).orthonormalized()
	socket_shield_l.transform = (_bone_local_xform("LeftHand") * _left_grip).orthonormalized()
	if not _helm_key.is_empty() or _crown_aura:
		var head_xf := _bone_local_xform("Head")
		var rest := _skeleton_to_body * _skel.get_bone_global_rest(_bones["Head"])
		socket_helmet.transform = Transform3D(head_xf.basis.orthonormalized() * rest.basis.orthonormalized().transposed(), head_xf.origin)

func _update_telegraph_vfx(delta: float) -> void:
	var active := _telegraph_color.a > 0.05
	if active != _lit or (active and _telegraph_light.light_color != _telegraph_color):
		_lit = active
		# Light the actual weapon, never an unrelated fixed-length cylinder.
		for state in _blade_materials:
			var mat: StandardMaterial3D = state.mat
			mat.emission_enabled = active or state.on
			mat.emission = _telegraph_color if active else state.color
			mat.emission_energy_multiplier = 0.85 if active else state.power
	if active:
		_telegraph_light.light_color = _telegraph_color
	_telegraph_light.light_energy = lerpf(_telegraph_light.light_energy, 1.7 if active else 0.0, minf(1.0, delta * 20.0))
	_telegraph_light.visible = _telegraph_light.light_energy > 0.01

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
