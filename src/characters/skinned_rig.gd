class_name EBSkinnedRig
extends EBCharacterRig

## A pose drives the arm and wrist bones. Equipment follows the two grip
## frames baked into the skin; it never interpolates separately from the hand.
const Fit = preload("res://src/characters/gear_fit.gd")
const Motion := preload("res://src/core/duel_motion.gd")
const Regroup := preload("res://src/characters/regroup_pose.gd")
const Family := EBTypes.EnemyArchetype
const Spot := Motion.Spot
const PLAYER_HEIGHT := 1.89
const STAB_CONTACT := 0.10
const FOLLOW_THROUGH := 0.15
const BIND_DWELL := 0.14
const RETREAT_DISTANCE := 1.15
const SLAM_LANDING := 1.62 # Multiple of contact time: body first, then floor.
const ATTACK_POSES := {
	EBTypes.AttackKind.SLASH: "swing",
	EBTypes.AttackKind.BASH: "bash",
	EBTypes.AttackKind.KICK: "kick",
	EBTypes.AttackKind.THRUST: "thrust",
	EBTypes.AttackKind.TITAN_SMASH: "smash",
	EBTypes.AttackKind.STEPBACK_CHARGE: "charge",
}

static var _scene_cache: Dictionary = {}

var duel_opponent_height := 0.0
var duel_spacing := 0.0
## Only the turntable shortens the horizontal travel of a charge.
var charge_stride_scale := 1.0
## Presentation only. A raised shield supplies a world-space target until
## impact resolves; an evasion, release or new strike clears the constraint.
var guard_target := Vector3.INF
var _stride := 0.0
## Set before playing an enemy windup. The strike itself is selected by play_pose.
var incoming_kind: int = EBTypes.AttackKind.SLASH
var cutscene_speed := 1.0
var inertia := 0.0
var counter_height := 0.0
var _tail := FOLLOW_THROUGH
var _beat := Motion.Beat.OPEN
var _feint := false
var _left_lead := false
var _lit_left := false
var _hit_strength := 0.5
var _interlude := ""
var _regroup := Regroup.new()
var _stagger_kind := EBTypes.BreakKind.NONE
var _stab_point := Vector3.INF
var speech_accent := 0.0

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
var _edge_to_shaft := Basis.IDENTITY

var _is_player: bool = false
var _body_scale: float = 1.0
var _model_key: String = ""
var _weapon_key: String = "longsword"
var _shield_key: String = "black_knight_shield"
var _helm_key: String = ""
var _is_dual_wield: bool = false
var _has_shield: bool = true
var _wide_guard := false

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
var _cur_kick := Vector2.ZERO
var _cur_staff_aim := 0.0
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
	_telegraph_light.omni_range = 1.65
	_telegraph_light.visible = false
	add_child(_telegraph_light)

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
	_mount_shield(skey, scol, Color.from_string(str(s.get("glow", "")), Color.TRANSPARENT))

	var hkey: String = str(h.get("mesh_key", ""))
	var hcol := Color.from_string(str(h.get("color", "#9aa4b4")), Color(0.85, 0.88, 0.92))
	var hglow := Color.from_string(str(h.get("glow", "")), Color.TRANSPARENT)
	if not hkey.is_empty():
		_mount_helmet(hkey, hcol, hglow, h.crest)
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
	_wide_guard = prof.get("wide_guard", false)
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
		_mount_helmet(prof.helmet, tint, Color.TRANSPARENT, prof.get("crest", ""))
	elif prof.has("crest"):
		# A brow ornament rides the unscaled head. Treating it as a closed
		# helmet would collapse the hood, horns or stone face inside it.
		var size := 0.19 if _model_key == "stone_golem" else 0.15
		Fit.Crest.mount(_helm_holder, {"raw_h": rig_height * size}, prof.crest)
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
	_lead_with_left(false)
	_weapon_key = key
	inertia = Motion.leverage(key) if _is_player else Motion.load_for(rig_height, archetype, key)
	var def: Dictionary = EBAssetRegistry.WEAPONS[key]
	_weapon_length = rig_height * float(def.ratio) * scale_mult
	if _is_dual_wield:
		_weapon_length = minf(_weapon_length, rig_height * 0.48)
	_blade_materials.clear()
	_lit = false
	var inst := _place_weapon(_weapon_holder_r, def, _weapon_length, tint, glow)
	var start: Vector3 = def.get("heel", def.pommel.lerp(def.tip, def.get("head", 0.30)))
	blade_base.position = inst.transform * start
	blade_tip.position = inst.transform * def.tip
	_edge_to_shaft = Basis(Quaternion(blade_tip.position.normalized(), Vector3.UP)) if def.has("heel") else Basis.IDENTITY
	_cache_edge_materials(inst, false)

func _cache_edge_materials(inst: Node3D, left: bool) -> void:
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_surface_override_material(i) as StandardMaterial3D
			if mat:
				_blade_materials.append({"mat": mat, "left": left, "on": mat.emission_enabled, "color": mat.emission, "power": mat.emission_energy_multiplier})

func _mount_offhand_blade(key: String, glow: Color) -> void:
	var inst := _place_weapon(_weapon_holder_l, EBAssetRegistry.WEAPONS[key], _weapon_length, Color.WHITE, glow)
	_cache_edge_materials(inst, true)

func _lead_with_left(left: bool) -> void:
	if left == _left_lead:
		return
	# The two blades have identical socket-local cutting edges. Only the
	# sampling markers switch parents; the weapons never leave their hands.
	_left_lead = left
	var socket := socket_shield_l if left else socket_weapon_r
	blade_base.reparent(socket, false)
	blade_tip.reparent(socket, false)

func _mount_shield(key: String, tint: Color, glow := Color.TRANSPARENT) -> void:
	_clear_holder(_shield_holder_l)
	_shield_key = "black_knight_shield" if key == "black_knight" else key
	var def: Dictionary = EBAssetRegistry.SHIELDS[_shield_key]
	var inst := _load_scene(def.path).instantiate() as Node3D
	var height := rig_height * float(def.ratio)
	inst.transform = Fit.shield(def, height, _palm_width)
	Fit.finish(inst, tint, glow)
	_shield_holder_l.add_child(inst)
	_shield_holder_l.add_child(Fit.shield_grip(def, height, _palm_width))

func _clear_helmet() -> void:
	_helm_key = ""
	_clear_holder(_helm_holder)

func _mount_helmet(key: String, tint: Color, glow: Color, trim := "") -> void:
	_clear_helmet()
	_helm_key = key
	var hdef: Dictionary = EBAssetRegistry.HELMETS[key]
	var body: Dictionary = EBAssetRegistry.CHARACTERS[_model_key]
	var inst := Fit.helmet(hdef, rig_height * float(hdef.ratio) * float(body.get("helm_scale", 1.0)), trim)
	inst.position = body.get("helm_seat", Vector3(0, -0.036, 0.01)) * rig_height
	inst.position.y += rig_height * float(hdef.get("seat_y", 0.0))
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

## Live combat and the isolated move viewer use the same tell, pose and
## follow-through. The viewer has no battle engine and cannot deal damage.
static func tell_color(move: Dictionary) -> Color:
	if not move.blockable:
		return Color("#ff4033")
	return Color("#dcf5ff") if move.parryable else Color("#ffb349")

func begin_windup(move: Dictionary) -> void:
	guard_target = Vector3.INF
	incoming_kind = move.kind
	_lead_with_left(_is_dual_wield and move.get("offhand", false))
	var pose := "stepback" if incoming_kind == EBTypes.AttackKind.STEPBACK_CHARGE else "windup"
	play_pose(pose, move.windup, move.dir, tell_color(move))
	_beat = move.get("beat", Motion.Beat.OPEN)
	_feint = move.get("feint", false)

func begin_strike(move: Dictionary) -> void:
	_lead_with_left(_is_dual_wield and move.get("offhand", false))
	var tail := minf(move.recovery, FOLLOW_THROUGH + 0.18 * inertia)
	play_pose(ATTACK_POSES[move.kind], move.active + tail, move.dir)
	_tail = tail

func play_pose(pose_name: String, duration: float = 0.35, dir: int = EBTypes.Dir8.RIGHT, telegraph: Color = Color.TRANSPARENT) -> void:
	_tail = FOLLOW_THROUGH
	_beat = Motion.Beat.OPEN
	_feint = false
	counter_height = 0.0
	_hit_strength = 0.5
	_stagger_kind = EBTypes.BreakKind.NONE
	_stab_point = Vector3.INF
	speech_accent = 0.0
	_interlude = "roar" if pose_name == "phase_roar" else "retreat"
	super.play_pose(pose_name, duration, dir, telegraph)

func begin_interlude(style: String, duration: float) -> void:
	play_pose("phase_roar" if style in ["roar", "fury_roar"] else "phase_retreat", duration)
	_interlude = style

func begin_stagger(kind: int, duration: float) -> void:
	play_pose("staggered", duration)
	_stagger_kind = kind

func stab_at(world_point: Vector3) -> void:
	play_pose("exec_stab", 0.34, EBTypes.Dir8.UP)
	_stab_point = to_local(world_point)

func hold_opening() -> void:
	# Keep the actual joint where the finger found it. Especially on a
	# chambered kick, folding into stagger early pulls the knee off the tip.
	play_pose("exposed", STAB_CONTACT + 0.13)

func receive_blow(dir: int, strength: float, guarding := false) -> void:
	play_pose("block_hit" if guarding else "hit_react", (0.20 if guarding else 0.21) + strength * 0.10, dir)
	_hit_strength = strength

func swing_duration(finisher: bool) -> float:
	return (0.445 if finisher else 0.265) + inertia * 0.075

func contact_delay(finisher: bool) -> float:
	return (0.16 if finisher else 0.095) + inertia * 0.043

func _impact_time() -> float:
	return maxf(0.04, (_pose_duration - _tail) * EBCombatEngine.IMPACT_FRACTION)

func shield_height() -> float:
	return rig_height * float(EBAssetRegistry.SHIELDS[_shield_key].ratio) if _has_shield else 0.0

func shield_contact(rise := 0.16) -> Vector3:
	if not _has_shield:
		return socket_shield_l.global_position
	return socket_shield_l.to_global(Vector3(0, shield_height() * rise, _shield_depth()))

func _shield_depth() -> float:
	var plate: Dictionary = EBAssetRegistry.SHIELDS[_shield_key]
	var height := shield_height()
	return Fit._shield_clearance(plate, height, _palm_width) + height * 0.035

func casting_hand() -> Vector3:
	# The ring hand still grips the hilt. Let the charge emerge just above it,
	# rather than following the tip of a long spear off the screen.
	return socket_weapon_r.to_global(Vector3.UP * (_palm_width * 0.83))

func spell_target() -> Vector3:
	var chest := _bone_local_xform("Spine02").origin if _bones.has("Spine02") else Vector3.UP * rig_height * 0.65
	return to_global(chest - Vector3.UP * rig_height * 0.035)

func ground_contact() -> Vector3:
	# Include the lunge/retreat, but don't lift a floor effect with the torso.
	return to_global(_model_pivot.position.slide(Vector3.UP))

## Even a successful early parry must bring both weapons together before
## the recoil. Share the clash solver just through the contact frame.
func binding_blades() -> bool:
	return duel_spacing > 0.0 and (_pose == "clash" or (_pose in ["parry", "deflected"] and _pose_time <= BIND_DWELL))

# Both rigs face local +Z. Short weapons need a further step than a spear;
# the weapon itself stays at the baked grip throughout the strike.
func _approach(action: String) -> float:
	if duel_spacing <= 0.0:
		return 0.0
	var reach := rig_height * 0.318 + blade_tip.position.length() * 0.94
	match action:
		"bash":
			# An elbow has a much shorter reach than a fist or shield face.
			reach = rig_height * (0.145 if _is_dual_wield else 0.38)
		"kick": reach = rig_height * 0.45
		"charge": return 0.0 # The charge already traverses the full retreat.
		"thrust":
			# The front hand, not the rear grip, runs out of reach first.
			# Reserve the span between hands and let the lead foot close in.
			reach = rig_height * 0.17 + blade_tip.position.y - 0.174 * _weapon_length
		"swing", "jump_finisher":
			# A cut crosses the near shoulder rather than grazing it at the
			# limit of a straight arm. Leave room for the bent elbow.
			reach -= 0.14
			reach -= clampf(counter_height - 1.32, 0.0, 0.55) * 0.36
			if archetype == EBTypes.EnemyArchetype.POLEARM:
				reach -= 0.174 * _weapon_length
	var depth := duel_opponent_height * 0.135
	var limit := 1.56 if action == "bash" and _is_dual_wield else 1.24
	return clampf(duel_spacing - depth - reach, 0.0, limit)

func _process(delta: float) -> void:
	advance_pose(delta)

func advance_pose(delta: float) -> void:
	if not _skel or not is_visible_in_tree():
		return
	delta *= cutscene_speed
	_clock += delta
	_pose_time += delta
	var t := clampf(_pose_time / maxf(0.05, _pose_duration), 0.0, 1.0)
	if _pose == "exposed" and t < 1.0:
		_update_telegraph_vfx(delta)
		return

	# Keep the loaded pose through the render frame that crosses the physics boundary.
	var preparing := _pose == "windup" or _pose == "stepback"
	var expired := _pose_time - delta >= _pose_duration if preparing else t >= 1.0
	if expired and _pose not in ["idle", "walk", "run", "block", "staggered", "clash", "death", "phase_kneel", "channel"]:
		_pose = "idle"
		_pose_time = 0.0
		_telegraph_color = Color.TRANSPARENT
	if _left_lead and _pose not in ["windup", "swing", "deflected", "clash"]:
		_lead_with_left(false)

	var breath_rate := 2.5 if _is_player else lerpf(3.1 if _is_dual_wield else 2.5, 1.45, inertia)
	var breath := sin(_clock * breath_rate) * 0.04
	var r_arm := Vector3(-0.32, -0.89 + breath, 0.32)
	var r_fore := Vector3(-0.13, 0.07 + breath, 0.98)
	var l_arm := Vector3(0.34, -0.85 - breath, 0.39)
	var l_fore := Vector3(-0.17, 0.04, 0.98)
	var r_leg := Vector3(-0.08, -0.96, -0.24)
	var r_shin := Vector3(-0.06, -0.96, -0.26)
	var l_leg := Vector3(0.08, -0.96, 0.24)
	var l_shin := Vector3(0.06, -0.98, 0.14)
	var kick := Vector2.ZERO
	var staff_aim := 0.0
	var advance := 0.0
	var spine_rot := Vector3(0.05, 0.22, 0.0)
	var head_rot := Vector3(-0.03, -0.18, 0.0)
	var hips_off := Vector3(0.0, -0.04 + breath * 0.2, 0.0)
	var blade_up := Vector3(-0.20, 0.94, 0.28)
	if _is_player and duel_opponent_height > 0.0:
		# A giant holds its hammer lower and farther out than a swordsman.
		# Move the point into the space between that hand and the torso.
		var high := smoothstep(2.32, 2.94, duel_opponent_height)
		blade_up = Vector3(0.15, 0.98, 0.06).lerp(Vector3(-0.14, 0.93, 0.25), high)
		# A resting shield hangs beside the hip, clearly different from
		# presenting the face to stop an incoming blade.
		l_arm = Vector3(0.46, -0.91, 0.08)
		l_fore = Vector3(0.14, -0.37, 0.82)
		# Carry a long shaft in a forward guard instead of holding the
		# entire point above the frame. Do not change the striking reach.
		var long := smoothstep(0.92, 1.23, blade_tip.position.length())
		blade_up = blade_up.lerp(Vector3(0.14, 0.40, 0.91), long)
		r_fore.y -= 0.29 * long
		spine_rot.x += 0.09
		head_rot.x += 0.09 * high
	elif archetype == EBTypes.EnemyArchetype.GIANT_TITAN:
		r_arm = Vector3(-0.45, -0.85, 0.24)
		r_fore = Vector3(-0.28, -0.30 + breath, 0.91)
		blade_up = Vector3(-0.66, 0.68, 0.32)
		l_fore = Vector3(0.25, -0.58, 0.80)
		if _model_key == "stone_golem":
			# Keep the hammer above the fist, clear of the closer helmet.
			r_fore = Vector3(-0.15, -0.27 + breath, 0.94)
			blade_up = Vector3(-0.18, 0.97, 0.04)
	elif _is_dual_wield:
		blade_up = Vector3(-0.61, 0.65, 0.45)
		spine_rot.x = 0.21
		hips_off.y -= 0.07
	elif not _is_player and _has_shield:
		# Low guard at rest: see the face and the start of a shield bash.
		# Wide guards present the sword outside the shoulder, not across the eyes.
		l_arm = Vector3(0.49, -0.84 - breath, 0.18)
		l_fore = Vector3(0.17, -0.30, 0.92)
		if _shield_key == "tower_shield":
			l_arm = Vector3(0.57, -0.86 - breath, -0.28)
			l_fore = Vector3(0.48, -0.59, 0.76)
		if _wide_guard:
			r_fore = Vector3(-0.30, 0.06 + breath, 0.93)
			blade_up = Vector3(-0.57, 0.82, 0.05)
	var piv_off := Vector3.ZERO
	var piv_yaw := 0.0
	var piv_pitch := 0.0
	var blend_speed := 15.0

	match "clash" if binding_blades() else _pose:
		"ready":
			# Make use of the existing neutral beat. No time is added to
			# the fight, and any reaction can take over immediately.
			var set_guard := smoothstep(0.03, 0.42, t) * (1.0 - smoothstep(0.57, 0.97, t))
			match archetype:
				Family.DUAL_BLADE:
					r_arm.x -= 0.57 * set_guard
					l_arm.x += 0.57 * set_guard
					blade_up.y -= 0.84 * set_guard
					piv_yaw = -0.44 * set_guard
					hips_off.y -= 0.10 * set_guard
				Family.POLEARM:
					staff_aim = 0.76 * set_guard
					blade_up = blade_up.lerp(Vector3(-0.64, 0.13, 0.89), set_guard)
					spine_rot.y -= 0.54 * set_guard
				Family.HEAVY_SHIELD:
					l_arm = l_arm.lerp(Vector3(0.47, -0.44, 0.87), set_guard)
					l_fore = l_fore.lerp(Vector3(-0.20, -0.06, 0.96), set_guard)
					hips_off.y -= 0.15 * set_guard
				Family.GIANT_TITAN:
					hips_off.y -= 0.22 * set_guard
					spine_rot.x += 0.39 * set_guard
					head_rot.x -= 0.33 * set_guard
					blade_up.x -= 0.56 * set_guard
					l_arm.z += 0.55 * set_guard
				_:
					r_fore = r_fore.lerp(Vector3(0.38, 0.85, 0.53), set_guard)
					blade_up = blade_up.lerp(Vector3(-0.51, 0.88, 0.10), set_guard)
					spine_rot.y += 0.34 * set_guard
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
		"windup", "stepback", "swing", "jump_finisher", "smash", "bash", "kick", "thrust", "charge":
			var action := _pose
			if preparing:
				action = "charge" if _pose == "stepback" else ATTACK_POSES.get(incoming_kind, "swing")
			# Load through the legs, hold the tell and accelerate into contact.
			# Extra shoulder follow-through spends recovery, not active time.
			var impact := _impact_time()
			var elapsed := 0.0 if preparing else _pose_time
			var release := smoothstep(impact + 0.03, _pose_duration, elapsed)
			var drive := smoothstep(0.0, impact * 0.86, elapsed) * (1.0 - release)
			var load := smoothstep(0.03, 0.60 + 0.18 * inertia, t) if preparing else 1.0
			if preparing and _beat == Motion.Beat.RETURN:
				load = smoothstep(0.0, 0.47 + 0.13 * inertia, t)
			elif preparing and _beat == Motion.Beat.FINISH:
				# Two-stage lift: hesitate with the weight still over the back
				# foot, then commit on the same axis the player already saw.
				load = 0.62 * smoothstep(0.0, 0.39, t) + 0.38 * smoothstep(0.50, 0.79, t)
			var coil := sin(load * PI) if preparing else 0.0
			var ground := sin(PI * release)
			blend_speed = 14.0 if preparing else 36.0
			var step := _approach(action)
			if _is_player:
				advance = step * smoothstep(0.0, 0.42, t) * (1.0 - smoothstep(0.54, 1.0, t))
			else:
				# Move the support leg before chambering a kick.
				var load_step := 1.0 if action == "kick" else (0.89 if action == "swing" else 0.56)
				if preparing:
					advance = step * load_step * load
				else:
					advance = step * lerpf(load_step, 1.0, drive) * (1.0 - release)
			match action:
				"swing", "jump_finisher", "smash":
					# Trace the same plane from the loaded side through the
					# opponent. Player input has no preceding windup event.
					var heavy := action == "smash"
					var cut := smoothstep(0.05 * inertia * impact, impact * (1.0 if heavy else 1.35), elapsed)
					if not preparing and (_is_player or action == "jump_finisher"):
						cut = smoothstep(0.14 + 0.06 * inertia, 0.64 + 0.05 * inertia, t)
					var side := 2.0 * cut - 1.0
					var through := 1.0 - side * side
					var sweep := _dir_vec(_pose_dir) * side
					if _left_lead:
						sweep.x = -sweep.x
					if preparing:
						sweep *= lerpf(0.22, 1.0, load)
					# A two-handed cut has to clear the cross-body guard before
					# contact. Otherwise a horizontal cut looks like a thrust.
					staff_aim = 1.0
					if heavy:
						# Even a lateral hammer blow drops from above the shoulder.
						sweep.y -= (0.53 if side < 0 else 0.76) * absf(sweep.x) * side
						var lift := sweep.y * (0.54 - 0.25 * absf(sweep.x)) if sweep.y > 0 else sweep.y
						r_arm = Vector3(-0.30 + 0.74 * sweep.x, -0.08 + 0.49 * lift, 0.72 + 0.24 * through)
						r_fore = Vector3(0.16 + 0.58 * sweep.x, 0.03 + 0.45 * lift, 0.82)
						blade_up = Vector3(-0.12 + 0.94 * sweep.x, 0.73 * lift, 0.85)
						spine_rot = Vector3(lerpf(-0.16, 0.43, cut), 0.12 + 0.61 * sweep.x, 0.16 * sweep.x)
						# Haul the head up with the torso. After the blow the
						# weapon stays low while the hips rise out of the squat.
						spine_rot.x += 0.42 * coil + 0.17 * ground
						head_rot.x -= 0.29 * coil + 0.16 * drive
						hips_off.y = -0.06 - 0.16 * coil - 0.17 * drive - 0.08 * ground
						if not guard_target.is_finite():
							hips_off.y -= 0.16 * smoothstep(1.0, SLAM_LANDING, elapsed / impact) * (1.0 - release)
						blade_up.y -= 0.62 * coil + 0.20 * ground
						r_arm.y -= 0.34 * coil
						l_arm = Vector3(0.86, -0.30 + 0.36 * load, 0.44 - 0.7 * drive)
						l_fore = Vector3(0.29, 0.12, 0.88)
						# Withdraw at knee level before hoisting. Blending back
						# to the end of the original arc fired the hammer head
						# straight at the lens as the contact constraint faded.
						var pull := smoothstep(1.10, SLAM_LANDING, elapsed / impact)
						var hoist := smoothstep(0.54, 0.99, release)
						r_arm = r_arm.lerp(Vector3(-0.49, -0.85, 0.40 - 0.16 * hoist), pull)
						r_fore = r_fore.lerp(Vector3(-0.19, -0.32, 0.89), pull)
						blade_up = blade_up.lerp(Vector3(-0.59, lerpf(-0.78, 0.77, hoist), 0.39), pull)
						spine_rot = spine_rot.lerp(Vector3(0.42 - 0.34 * hoist, 0.18, 0.0), pull)
						l_arm.y -= 0.82 * pull
						l_fore.y -= 0.62 * pull
					else:
						r_arm = Vector3(-0.22 + 0.68 * sweep.x, -0.19 + 0.56 * sweep.y, 0.72 + 0.26 * through)
						r_fore = Vector3(0.23 + 0.53 * sweep.x, 0.07 + 0.54 * sweep.y, 0.82 + 0.15 * through)
						blade_up = Vector3(0.06 + sweep.x, 0.10 + 0.94 * sweep.y, 0.64 + 0.36 * through)
						spine_rot = Vector3(0.05 + 0.24 * through, 0.10 + 0.52 * sweep.x, -0.10 * sweep.x)
						hips_off.y = -0.06 - 0.05 * through
						if not _is_player and duel_opponent_height > 0.0:
							# Carry the blade out to the loaded side before
							# closing. Head-on projection flattens a diagonal
							# into a stab when only the wrist turns.
							var wide := absf(sweep.x)
							piv_off.x = sweep.x * (0.18 + 0.14 * absf(sweep.y)) * (1.0 - drive)
							if duel_spacing > 0.0:
								advance += 0.15 * wide * load * (1.0 - drive) * (1.0 - release)
							blade_up.y -= 0.09 * wide
							# Tall shield bearers otherwise cut above a human's
							# head. Lower the whole attack plane, not just the tip.
							var drop := smoothstep(0.34, 0.85, rig_height - duel_opponent_height) * (1.0 + 0.65 * sweep.y)
							r_arm.y -= 0.18 * drop
							r_fore.y -= 0.20 * drop
							blade_up.y -= 0.18 * drop
							hips_off.y -= 0.12 * drop
						# Lead the cut with a turn of the shoulder. Keep the
						# second blade loaded low instead of floating upright.
						spine_rot.y += sweep.x * (0.19 * coil + 0.12 * ground)
						hips_off.y -= (0.07 + 0.08 * inertia) * coil
						l_arm = Vector3(0.80, -0.49, -0.16 - 0.28 * through)
						l_fore = Vector3(0.34, -0.25, 0.88)
						if _is_dual_wield:
							l_arm = Vector3(0.68, -0.61, -0.27 - 0.32 * drive)
							l_fore = Vector3(0.42, -0.46 + 0.72 * release, 0.82)
							spine_rot.x += 0.15 * coil
						elif archetype == EBTypes.EnemyArchetype.POLEARM:
							staff_aim = 1.0 - 0.46 * coil
							spine_rot.y -= 0.21 * coil * signf(sweep.x)
						elif _has_shield:
							l_arm = l_arm.lerp(Vector3(0.16, -0.39, 0.82), coil * (0.34 + inertia * 0.46))
							l_fore.y += 0.46 * coil
						if preparing and _feint:
							# Sell an early step with the free side. Finish the fake
							# before the 160 ms parry window; only the real edge glows.
							var fake := sin(PI * smoothstep(0.0, _pose_duration - 0.23, _pose_time))
							advance += 0.17 * fake * charge_stride_scale
							hips_off.y -= 0.10 * fake
							spine_rot.y -= 0.55 * fake
							if _is_dual_wield:
								l_arm = l_arm.lerp(Vector3(0.18, 0.02, 1.0), fake)
								l_fore = l_fore.lerp(Vector3(-0.44, 0.39, 0.80), fake)
							elif archetype == Family.POLEARM:
								blade_up = blade_up.lerp(Vector3(0, -0.07, 1.0), fake)
								r_arm.z += 0.58 * fake
							else:
								l_arm = l_arm.lerp(Vector3(0.02, -0.12, 0.91), fake)
								l_fore.x -= 0.61 * fake
						if not _is_player:
							# Pull the blade back towards guard only after the edge clears.
							blade_up = blade_up.lerp(Vector3(-0.40, 0.67, 0.46), 0.45 * release)
							r_arm.y -= 0.29 * release
					if action == "jump_finisher":
						piv_off = Vector3(0, 0.40, 0.08) * sin(t * PI)
				"bash":
					# Lead with the plate, or fold the free arm behind its elbow.
					l_arm = Vector3(0.65, -0.60, -0.35).lerp(Vector3(-0.12, 0.02, 1.0), drive)
					var finish := Vector3(-0.23, 0.02, 0.98) if _has_shield else Vector3(0.68, 0.53, -0.50)
					l_fore = Vector3(-0.44, 0.34, 0.82).lerp(finish, drive)
					r_arm = Vector3(-0.61, -0.55, -0.38)
					r_fore = Vector3(-0.25, 0.24, 0.91)
					blade_up = Vector3(-0.80, 0.55, 0.18)
					spine_rot = Vector3(0.32 * drive, lerpf(0.35, -0.62, drive), 0.10)
					hips_off.y = -0.10 - 0.11 * coil
					l_arm.z += 0.86 * (1.0 - load)
					spine_rot.y += 0.25 * coil
					if archetype == Family.GIANT_TITAN:
						# The free hand comes from above the shoulder, not
						# horizontally over the head of a human-sized target.
						l_arm = Vector3(0.85, 0.28, -0.15).lerp(Vector3(-0.18, -0.52, 0.93), drive)
						l_fore = Vector3(0.13, 0.78, 0.51).lerp(Vector3(-0.16, -0.40, 0.92), drive)
						spine_rot.x += 0.37 * drive
						hips_off.y -= 0.22 * drive
					elif _has_shield:
						# Pull the rim outside the exposed ribs, then drive it
						# back to the centreline only when the bash commits.
						var open := load * (1.0 - drive)
						l_arm = l_arm.lerp(Vector3(0.94, -0.64, -0.68), open)
						l_fore = l_fore.lerp(Vector3(0.64, -0.09, 0.75), open)
						hips_off.y -= 0.18 * drive * smoothstep(2.20, 2.70, rig_height)
				"kick":
					# Chamber the leading knee, then present the sole, not a sword.
					kick = Vector2(0.74 * drive, 0.46 * load + 0.44 * drive) * (1.0 - release)
					spine_rot = Vector3(-0.12 - 0.23 * drive, -0.28, -0.18)
					hips_off.y = -0.07
					r_arm = Vector3(-0.75, -0.31, 0.20)
					r_fore = Vector3(-0.34, 0.34, 0.88)
					l_arm = Vector3(0.83, -0.31, -0.38)
					l_fore = Vector3(0.39, 0.04, 0.86)
					blade_up = Vector3(-0.85, 0.41, 0.30)
				"thrust":
					staff_aim = 0.36 + 0.64 * load
					r_arm = Vector3(-0.32, -0.73, 0.25 - 0.80 * load).lerp(Vector3(-0.06, -0.12, 1.0), drive)
					r_fore = Vector3(0.17, 0.18 - 0.16 * drive, 0.98)
					blade_up = Vector3(0.39 - 0.30 * drive, 0.05 - 0.12 * drive, 1.0)
					l_arm = Vector3(0.72, -0.49, -0.24)
					spine_rot = Vector3(0.34 * drive, lerpf(-0.30, 0.52, drive), 0.0)
					hips_off.y = -0.09 - 0.08 * coil
				"charge":
					# Carry the weapon off to the side and drive the shoulder first.
					if preparing:
						# Reserve the end of windup for landing. Otherwise the
						# joint blend leaves the feet airborne as the strike begins.
						var flight := minf(t / 0.78, 1.0)
						var hop := sin(flight * PI)
						blend_speed = lerpf(14.0, 40.0, smoothstep(0.55, 0.80, t))
						piv_off = Vector3(0, 0.42 * hop, -RETREAT_DISTANCE * charge_stride_scale * ease(flight, 0.5))
						# Tuck the lead knee in flight, then plant both feet for the push.
						l_leg.z += 0.76 * hop
						l_shin.z -= 0.56 * hop
						r_shin.z -= 0.28 * hop
					else:
						var push := clampf(duel_spacing - 0.12 * duel_opponent_height - 0.31 * rig_height, 0.72, 1.40)
						# Do not feed the previous frame's position back into
						# this curve: that made high-refresh charges arrive early.
						var rush := smoothstep(0.0, impact * 0.86, elapsed)
						piv_off.z = lerpf(-RETREAT_DISTANCE, push, rush) * charge_stride_scale * (1.0 - release)
					spine_rot = Vector3(0.29 + 0.28 * drive, -0.35, 0.0)
					head_rot.x = -0.22
					hips_off.y = -0.14
					r_arm = Vector3(-0.65, -0.37, -0.56)
					r_fore = Vector3(-0.48, 0.04, 0.87)
					blade_up = Vector3(-0.80, 0.51, 0.32)
					l_arm = Vector3(0.25, -0.52, 0.80)
					l_fore = Vector3(-0.67, 0.32, 0.68)
		"parry":
			var k := sin(t * PI)
			r_arm = Vector3(-0.10, 0.15, 0.96).normalized()
			r_fore = Vector3(0.42, 0.58, 0.68).normalized()
			blade_up = Vector3(0.68, 0.62, 0.36).normalized()
			l_arm = Vector3(0.58, -0.35, 0.70)
			spine_rot = Vector3(-0.12 * k, -0.38 * k, -0.08 * k)
			piv_off = Vector3(0, 0, -0.14 * k)
			blend_speed = 34.0
		"deflected":
			var side := _dir_vec(_pose_dir).x
			r_arm = Vector3(-0.58, -0.32, 0.66)
			r_fore = Vector3(-0.26 - side * 0.36, 0.51, 0.80)
			blade_up = Vector3(-0.48 - side * 0.35, 0.86, 0.10)
			spine_rot = Vector3(-0.17, 0.24 + side * 0.2, 0.05)
			blend_speed = 20.0
		"dodge_l", "dodge_r":
			var sgn := 1.0 if _pose == "dodge_l" else -1.0
			var k := smoothstep(0.0, 0.29, t) * (1.0 - smoothstep(0.69, 1.0, t))
			var width := lerpf(0.68, 0.88, smoothstep(2.35, 3.14, duel_opponent_height))
			piv_off = Vector3(sgn * width * k, -0.20 * k, -0.14 * k)
			spine_rot = Vector3(0.24 * k, -sgn * 0.30 * k, -sgn * 0.35 * k)
			r_arm = Vector3(-0.55, -0.50, 0.62)
			l_arm = Vector3(0.55, -0.35, 0.75)
			l_leg = Vector3(0.24 * k, -0.88, 0.32)
			r_leg = Vector3(-0.24 * k, -0.88, -0.18)
			blend_speed = 26.0
		"block", "block_hit":
			# Brace out in front of the chest. A tucked-in guard left a fast
			# dual-blade or polearm just short of the plate at wide spacing.
			l_arm = Vector3(0.01, -0.38, 0.96)
			l_fore = Vector3(-0.53, 0.235, 0.87)
			r_arm = Vector3(-0.55, -0.38, 0.68)
			var long := smoothstep(0.92, 1.23, blade_tip.position.length())
			r_fore = Vector3(-0.25, 0.28 - 0.35 * long, 0.90)
			blade_up = Vector3(-0.45, 0.85, 0.24).lerp(Vector3(-0.72, 0.50, 0.45), long)
			spine_rot = Vector3(0.23, 0.36, 0.0)
			hips_off = Vector3(0, -0.12, -0.08)
			blend_speed = 24.0
			if _pose == "block_hit":
				var k := smoothstep(0.0, 0.23, t) * (1.0 - smoothstep(0.30, 1.0, t))
				spine_rot += Vector3(-(0.21 + 0.23 * _hit_strength) * k, 0.08 * k, 0)
				piv_off = Vector3(0, 0, -(0.12 + 0.14 * _hit_strength) * k)
				blend_speed = 30.0
		"clash":
			var vib := sin(_clock * 46.0) * 0.05 if _pose == "clash" else 0.0
			# A long-armed opponent needs to draw the elbow back. Otherwise
			# the fist itself overshoots the bind and the hammer points away.
			var tall := smoothstep(2.33, 2.72, rig_height)
			r_arm = Vector3(-0.18, -0.56, 0.88).lerp(Vector3(-0.5, -0.86, -0.32), tall)
			r_fore = Vector3(0.46 + vib, 0.05, 0.84)
			blade_up = Vector3(0.26, 0.65, 0.68)
			staff_aim = 1.0
			# Draw the shield back beside the hip so the blades, rather than
			# the backs of two shields, meet in the camera's centre.
			l_arm = Vector3(0.74, -0.58, -0.54)
			l_fore = Vector3(0.19, -0.77, -0.51)
			spine_rot = Vector3(0.14, 0.19 + vib, 0.0)
			var close_step := maxf(0.0, 0.72 - blade_tip.position.length()) * smoothstep(2.1, 2.5, duel_opponent_height)
			piv_off = Vector3(0, 0, clampf(duel_spacing * 0.5 - rig_height * 0.32 - 0.30 + close_step, 0.0, 0.46))
			hips_off.y = -0.09
			blend_speed = 44.0 if _pose_time < BIND_DWELL else 30.0
		"hit_react":
			var k := smoothstep(0.0, 0.27, t) * (1.0 - smoothstep(0.32, 1.0, t))
			var recoil := k * (0.72 + _hit_strength * 0.56) * (1.0 - (0.0 if _is_player else inertia * 0.38))
			var line := _dir_vec(_pose_dir)
			spine_rot = Vector3(-0.33 - 0.16 * line.y, 0.40 * line.x, -0.21 * line.x) * recoil
			head_rot = Vector3(-0.39, 0.30 * line.x, -0.15 * line.x) * recoil
			r_arm = Vector3(-0.72, -0.25, 0.55)
			l_arm = Vector3(0.72, -0.25, 0.55)
			piv_off = Vector3(0.06 * line.x, 0, -0.24) * recoil
			hips_off.y -= 0.08 * maxf(0, -line.y) * recoil
			blend_speed = 28.0
		"channel", "cast", "mend", "reforge":
			# Turn from a gathered guard into a short, interruptible release.
			# No weapon is detached; the same two wrist constraints still apply.
			var push := 0.0 if _pose == "channel" else smoothstep(0.0, 0.27, t) * (1.0 - smoothstep(0.57, 1.0, t))
			var strike := push if _pose == "cast" else 0.0
			var ward := push if _pose == "reforge" else 0.0
			var mend := push if _pose == "mend" else 0.0
			spine_rot = Vector3(0.02 + 0.33 * strike - 0.15 * mend, -0.32 + 0.73 * strike, -0.09 * push)
			head_rot = Vector3(0.14 - 0.32 * strike, 0.25 - 0.56 * strike + 0.36 * ward, 0.0)
			r_arm = Vector3(-0.76, -0.58 + 0.52 * strike, 0.18 + 0.84 * strike)
			r_fore = Vector3(0.49 - 0.42 * strike, 0.72 - 0.65 * strike - 0.28 * mend, 0.52 + 0.45 * strike)
			blade_up = Vector3(-0.52 + 0.39 * strike, 0.76 - 0.73 * strike, 0.23 + 0.74 * strike)
			# Present the shield beside the body, even when the lens is on
			# the opposite shoulder. Centering it on the chest hides the mend.
			l_arm = Vector3(0.55 + 0.38 * ward, -0.76 + 0.40 * ward, 0.14 - 0.52 * ward)
			l_fore = Vector3(0.03 + 0.70 * ward, -0.18 + 0.44 * ward, 0.93 - 0.50 * ward)
			hips_off.y -= 0.07 * strike
			piv_off.z = strike * 0.16
			blend_speed = 24.0
		"super_cast":
			var k := sin(t * PI)
			r_arm = Vector3(-0.15, 0.95, 0.25).normalized()
			r_fore = Vector3(-0.08, 0.98, 0.15).normalized()
			blade_up = Vector3(0.0, 1.0, 0.10).normalized()
			l_arm = Vector3(0.65, 0.45, 0.55).normalized()
			spine_rot = Vector3(-0.20 * k, 0.0, 0.0)
			piv_off = Vector3(0, 0.28 * k, 0.35 * k)
			blend_speed = 22.0
		"staggered", "phase_retreat", "phase_roar":
			if _pose == "staggered":
				_regroup.stagger(_stagger_kind, _pose_time, _pose_duration - _pose_time, archetype, inertia)
			else:
				_regroup.sample(_interlude, t, inertia)
			piv_off = _regroup.offset
			piv_yaw = _regroup.turn
			spine_rot = _regroup.spine
			head_rot = _regroup.head
			# The meshes have no face rig. Punctuate a spoken accent with
			# the neck and upper chest, never by moving equipment separately.
			head_rot.x += speech_accent * 0.15
			spine_rot.x += speech_accent * 0.07
			r_arm = _regroup.right
			r_fore = _regroup.right_fore
			l_arm = _regroup.left
			l_fore = _regroup.left_fore
			blade_up = _regroup.blade
			hips_off.y = _regroup.crouch
			staff_aim = _regroup.staff
			r_leg.z += 0.39 * maxf(0.0, _regroup.step)
			l_leg.z -= 0.39 * minf(0.0, _regroup.step)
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
			var lunge := smoothstep(0.02, 0.31, t) * (1.0 - smoothstep(0.57, 0.94, t))
			var reach := rig_height * 0.36 + blade_tip.position.length()
			advance = clampf(duel_spacing - reach, 0.0, 1.28) * lunge
			if _stab_point.is_finite():
				var low := clampf(1.40 - _stab_point.y, 0.0, 0.52)
				# A rising thrust loses horizontal reach. Straighten the lead
				# leg and close the remaining gap before the wrist turns up.
				var rise := maxf(0.0, _stab_point.y - rig_height * 0.76)
				hips_off.y += (minf(0.13, rise * 0.19) - low * 0.60) * lunge
				var across := sqrt(maxf(0.24, reach * reach - rise * rise))
				advance = clampf(_stab_point.z - across + 0.32, 0.0, 1.68) * lunge
				piv_off.x = clampf(_stab_point.x + 0.15, -0.25, 0.25) * lunge
			spine_rot = Vector3(0.30 * lunge, 0.37 * lunge, 0.0)
			r_arm = Vector3(-0.05, -0.27 + 0.15 * lunge, 0.99).normalized()
			r_fore = Vector3(0.0, 0.03, 0.99).normalized()
			var aim := clampf((duel_opponent_height - 2.1) * 0.25, -0.12, 0.28)
			blade_up = Vector3(0.13, aim, 0.99).normalized()
			l_arm = Vector3(0.76, -0.49, -0.19)
			l_fore = Vector3(0.44, -0.34, 0.70)
			blend_speed = 42.0 if _stab_point.is_finite() else 20.0
		"death":
			var buckle := sin(PI * smoothstep(0.10, 0.72, t))
			var fall := smoothstep(0.23 + 0.15 * inertia, 0.91, t)
			piv_pitch = -1.44 * fall
			piv_yaw = (-0.32 if _is_dual_wield else 0.20) * fall
			piv_off = Vector3(0, 0.083 * rig_height * fall, -0.32 * fall - 0.10 * buckle)
			hips_off.y -= (0.12 + 0.26 * inertia) * buckle
			spine_rot = Vector3(-0.06 * fall + 0.35 * buckle, 0.25 * fall, 0.18 * buckle)
			head_rot.x = 0.24 * buckle
			r_arm = Vector3(-0.48 - 0.37 * fall, -0.92 + 0.62 * fall, 0.22)
			r_fore = Vector3(-0.34, -0.48 + 0.51 * fall, 0.65)
			l_arm = Vector3(0.55 + 0.34 * fall, -0.83 + 0.45 * fall, 0.05)
			l_fore = Vector3(0.62, -0.60, 0.41 - 0.69 * fall)
			blade_up = Vector3(-0.86, -0.44 + 0.32 * fall, 0.28)
			match archetype:
				Family.DUAL_BLADE:
					piv_yaw -= 0.63 * buckle
					piv_off.x = 0.21 * buckle
					spine_rot.z -= 0.55 * buckle
					r_fore.y += 0.96 * buckle
				Family.POLEARM:
					# The hands turn the shaft across the collapsing stance.
					staff_aim = 0.54 * buckle
					blade_up = Vector3(0.85, 0.54 * buckle, 0.19)
					spine_rot.y -= 0.62 * buckle
				Family.HEAVY_SHIELD:
					l_arm += Vector3(0.51, 0.16, -0.78) * buckle
					l_fore.x += 0.52 * buckle
					piv_yaw += 0.46 * buckle
				Family.GIANT_TITAN:
					hips_off.y -= 0.21 * buckle
					spine_rot.x += 0.22 * buckle
					l_arm.z += 0.82 * buckle
					l_fore.y += 0.77 * buckle
				_:
					l_arm.y -= 0.42 * buckle
					spine_rot.y += 0.32 * buckle
			blend_speed = 10.0

	if _left_lead:
		var mirror := Vector3(-1, 1, 1)
		var lead := r_arm
		var fore := r_fore
		r_arm = l_arm * mirror
		r_fore = l_fore * mirror
		l_arm = lead * mirror
		l_fore = fore * mirror
		blade_up *= mirror
		piv_off.x = -piv_off.x
		spine_rot *= Vector3(1, -1, -1)
	var k_dt := clampf(delta * blend_speed, 0.0, 1.0)
	_stride = lerpf(_stride, advance, k_dt)
	hips_off.y -= minf(advance * 0.22, 0.13)
	piv_off.z += advance
	_cur_r_arm = _cur_r_arm.lerp(r_arm.normalized(), k_dt).normalized()
	_cur_r_fore = _cur_r_fore.lerp(r_fore.normalized(), k_dt).normalized()
	_cur_l_arm = _cur_l_arm.lerp(l_arm.normalized(), k_dt).normalized()
	_cur_l_fore = _cur_l_fore.lerp(l_fore.normalized(), k_dt).normalized()
	_cur_r_leg = _cur_r_leg.lerp(r_leg.normalized(), k_dt).normalized()
	_cur_r_shin = _cur_r_shin.lerp(r_shin.normalized(), k_dt).normalized()
	_cur_l_leg = _cur_l_leg.lerp(l_leg.normalized(), k_dt).normalized()
	_cur_l_shin = _cur_l_shin.lerp(l_shin.normalized(), k_dt).normalized()
	_cur_kick = _cur_kick.lerp(kick, k_dt)
	_cur_staff_aim = lerpf(_cur_staff_aim, staff_aim, k_dt)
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

	var binding := binding_blades()
	var weight := 1.0 if binding else 0.0
	var contact := _bind_point() if binding else Vector3.ZERO
	if _pose == "exec_stab" and _stab_point.is_finite():
		weight = smoothstep(0.0, STAB_CONTACT * 0.8, _pose_time) * (1.0 - smoothstep(0.14, 0.28, _pose_time))
		contact = _model_pivot.transform.affine_inverse() * _stab_point
	elif _pose == "phase_roar" and _regroup.floor_weight > 0.0:
		# Anchor the head beside the front foot, independent of the turning
		# torso. This is a show of force, well short of the player.
		weight = _regroup.floor_weight
		var floor_hit := Vector3(-0.20, 0.047, 0.37) * rig_height
		contact = _model_pivot.transform.affine_inverse() * floor_hit
	elif duel_spacing > 0.0 and _pose in ["swing", "jump_finisher", "smash", "thrust"]:
		var impact := contact_delay(_pose == "jump_finisher") if _is_player else _impact_time()
		var fraction := _pose_time / impact
		if not _is_player and guard_target.is_finite():
			weight = smoothstep(0.08, 0.78, fraction) * (1.0 - smoothstep(1.35, 2.2, fraction))
			contact = _model_pivot.to_local(guard_target)
		elif duel_opponent_height > 0.0:
			# All unguarded blows pass through the standing line; a successful
			# dodge must actually clear it. A cut travels across this line,
			# a hammer drops through it and a thrust stays on a single point.
			var line := _dir_vec(_pose_dir)
			var height := duel_opponent_height * 0.68
			var travel := clampf((fraction - 1.0) * 0.86, -0.50, 0.65)
			weight = smoothstep(0.08, 0.91, fraction) * (1.0 - smoothstep(1.18, 1.82, fraction))
			if _pose == "smash":
				var plunge := smoothstep(1.0, SLAM_LANDING, fraction)
				height = lerpf(height, 0.14, plunge)
				# The wide arc turns into a vertical drop at the vacated
				# stance. Continuing sideways here swept into the safe lane.
				line.x *= 1.0 - plunge
				line.y = -1.0 + plunge
				weight = smoothstep(0.08, 0.91, fraction) * (1.0 - smoothstep(SLAM_LANDING, 2.25, fraction))
			elif _pose == "thrust":
				line = Vector2.ZERO
			else:
				height = clampf(duel_opponent_height * 0.58, 1.14, 1.82) if _is_player else 0.80 * duel_opponent_height
				if counter_height > 0.0:
					height = counter_height
				var distance := fraction - (1.15 if _is_player else 1.0)
				travel = (0.0 if _is_player else 0.16) + clampf(distance * (0.70 + 3.6 * absf(distance)), -0.95, 0.95)
				weight = smoothstep(0.26, 0.92, fraction) * (1.0 - smoothstep(1.20, 1.66, fraction))
			var target := Vector3(line.x * travel, height + line.y * travel, duel_spacing - duel_opponent_height * 0.12)
			contact = _model_pivot.transform.affine_inverse() * target
	var turn_dt := dt * 1.65 if weight > 0 and _pose_time < 0.18 else dt
	if archetype == EBTypes.EnemyArchetype.POLEARM and not _has_shield:
		_pose_polearm(turn_dt, contact, weight, binding)
	else:
		_aim_bone_dir("RightArm", _cur_r_arm)
		_aim_bone_dir("RightForeArm", _cur_r_fore)
		_aim_bone_dir("LeftArm", _cur_l_arm)
		_aim_bone_dir("LeftForeArm", _cur_l_fore)
		var hand := "Left" if _left_lead else "Right"
		var prior := _left_frame if _left_lead else _right_frame
		var reach := _cur_l_fore if _left_lead else _cur_r_fore
		var grip := _grip_offset_l if _left_lead else _grip_offset_r
		var axis := _cur_blade_up
		if weight > 0:
			if not binding:
				_meet_guard(contact, weight)
			var palm := _body_joint(hand + "Hand") + prior * grip
			axis = axis.lerp(palm.direction_to(contact), weight).normalized()
		# The end of a hooked blade can sit far off its shaft. During a cut
		# steer the cutting point along the swipe, but bind on the haft.
		var aimed: Basis
		if _edge_to_shaft != Basis.IDENTITY and not binding:
			var previous := prior * _edge_to_shaft.transposed()
			aimed = _hand_frame(reach, axis, previous, dt) * _edge_to_shaft
		else:
			aimed = _hand_frame(reach, axis, prior, turn_dt)
		if weight > 0:
			aimed = _align_bind(prior, aimed, turn_dt, contact, weight)
		if _left_lead:
			_left_frame = aimed
		else:
			_right_frame = aimed
		if _is_dual_wield:
			var spare := Vector3(0.52, 0.76, 0.37)
			if _pose in ["windup", "swing"]:
				spare = Vector3(0.75, -0.20 + _cur_l_fore.y * 0.30, 0.68)
			elif _pose in ["phase_retreat", "ready"]:
				spare = _cur_blade_up * Vector3(-1, 1, 1)
			if _left_lead:
				_right_frame = _hand_frame(_cur_r_fore, spare * Vector3(-1, 1, 1), _right_frame, dt)
			else:
				_left_frame = _hand_frame(_cur_l_fore, spare, _left_frame, dt)
		elif _has_shield:
			var forward := Vector3(0.46, 0.05, 0.89)
			if _pose == "block" or _pose == "block_hit" or _pose == "bash":
				forward = Vector3(0.06, 0.04, 1.0)
			elif _pose == "windup" and incoming_kind == EBTypes.AttackKind.BASH:
				forward = Vector3(0.88, -0.10, 0.45)
			elif _pose == "reforge":
				forward = Vector3(-0.19, -0.14, 1.0)
			var normal := (forward + _cur_l_fore * 0.35).normalized()
			_left_frame = _left_frame.slerp(Basis.looking_at(-normal, Vector3.UP), minf(1.0, dt * 24.0))
		else:
			var offhand_axis := _cur_blade_up if _is_player else Vector3.UP
			_left_frame = _hand_frame(_cur_l_fore, offhand_axis, _left_frame, dt)
		if _pose in ["bash", "charge"] and duel_spacing > 0.0 and duel_opponent_height > 0.0:
			_drive_offhand()
	_pose_wrist("RightHand", _right_grip, _right_frame, last_r, dt)
	_pose_wrist("LeftHand", _left_grip, _left_frame, last_l, dt)
	_pose_leg("Right", _cur_r_leg, _cur_r_shin)
	_pose_leg("Left", _cur_l_leg, _cur_l_shin, _cur_kick)

func _drive_offhand() -> void:
	var t := _pose_time / _impact_time()
	var drive := smoothstep(0.18, 0.88, t) * (1.0 - smoothstep(1.25, 1.94, t))
	if drive <= 0.0:
		return
	var target := Vector3(0.07, duel_opponent_height * 0.75, duel_spacing - duel_opponent_height * 0.10)
	target = _model_pivot.transform.affine_inverse() * target
	if _pose == "charge" and guard_target.is_finite():
		target = _model_pivot.to_local(guard_target)
	if _is_dual_wield and _pose == "bash":
		# The blade stays folded back; it is the elbow that makes contact.
		var arm := _body_joint("LeftArm")
		var elbow := _body_joint("LeftForeArm")
		_aim_bone_dir("LeftArm", arm.direction_to(elbow.lerp(target, drive)))
		return
	var depth := _shield_depth() if _has_shield else 0.0
	var wrist := target - _left_frame * (_grip_offset_l + Vector3.BACK * depth / _body_scale)
	_reach("LeftArm", "LeftForeArm", "LeftHand", _body_joint("LeftHand").lerp(wrist, drive), Vector3(0.8, -1, -0.3))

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

# Both participants derive the same world contact from their opposing +Z axes.
func _bind_point() -> Vector3:
	var height := clampf((rig_height + duel_opponent_height) * 0.407, 1.48, 1.66)
	return _model_pivot.transform.affine_inverse() * Vector3(0, height, duel_spacing * 0.5)

func clash_contact() -> Vector3:
	return _model_pivot.to_global(_bind_point())

## Move the wrist, never the weapon relative to the grip. The intersection
## of shoulder reach and blade length is a circle around the strike axis.
## Choose its point on the windup side so a blocked swing stops at the plate.
func _meet_guard(target: Vector3, weight: float) -> void:
	var arm := "Left" if _left_lead else "Right"
	var grip := _grip_offset_l if _left_lead else _grip_offset_r
	var shoulder := _body_joint(arm + "Arm")
	var distance := maxf(0.001, shoulder.distance_to(target))
	var axis := shoulder.direction_to(target)
	var length := (grip + blade_tip.position / _body_scale).length()
	var reach := minf(_arm_length(arm), maxf(length * 0.38, absf(distance - length) + 0.08))
	var edge := clampf(length * 0.96, absf(distance - reach), distance + reach)
	var along := (distance * distance + reach * reach - edge * edge) / (2.0 * distance)
	var sweep := _dir_vec(_pose_dir)
	var side := Vector3(-sweep.x, -sweep.y, 0).slide(axis).normalized()
	var wrist := shoulder + axis * along + side * sqrt(maxf(0, reach * reach - along * along))
	_reach(arm + "Arm", arm + "ForeArm", arm + "Hand", _body_joint(arm + "Hand").lerp(wrist, weight),
		Vector3(0.65 if _left_lead else -0.65, -1, -0.25))

func _align_bind(prior: Basis, aimed: Basis, dt: float, point: Vector3, weight: float) -> Basis:
	# The blade of a curved sword is offset from the shaft. Aim the actual
	# edge at the shared point without changing its length or grip. A long
	# polearm binds on its haft, often below the start of the cutting edge.
	var target := point - _body_joint("LeftHand" if _left_lead else "RightHand")
	var grip := _grip_offset_l if _left_lead else _grip_offset_r
	var start := grip + blade_base.position / _body_scale
	var end := grip + blade_tip.position / _body_scale
	var contact := grip + Vector3.UP * target.length()
	if target.length() >= start.length():
		var factor := inverse_lerp(start.length(), end.length(), target.length())
		contact = start.lerp(end, clampf(factor, 0.0, 1.0))
	var correction := _shortest_arc_quat((aimed * contact).normalized(), target.normalized())
	var goal := Basis(Quaternion.IDENTITY.slerp(correction, weight)) * aimed
	# Limit the change from the previous *finished* pose. Limiting the
	# correction alone loses the same curved-edge offset every fast frame.
	var delta := prior.get_rotation_quaternion().angle_to(goal.get_rotation_quaternion())
	return prior.slerp(goal, minf(1.0, dt * 30.0 / maxf(delta, 0.001)))

## Place both palms on one line BEFORE posing the arms. The centre is
## constrained to both reach spheres, so neither hand needs to stretch.
func _pose_polearm(dt: float, contact: Vector3, weight: float, binding: bool) -> void:
	# Relax the cross-body guard as the shaft turns towards the opponent.
	var guard := Vector3(0.99, 0.02, 0.10).lerp(Vector3(0.08, 0.02, 0.32), _cur_staff_aim)
	var axis := (guard + _cur_blade_up * 0.90).normalized()
	var half_span := 0.087 * _weapon_length / _body_scale
	var right := _body_joint("RightArm")
	var left := _body_joint("LeftArm")
	var r_limit := _arm_length("Right")
	var l_limit := _arm_length("Left")
	# Draw the rear palm back beside the hip rather than into the torso.
	# The negative part of the arm's travel is the backswing of a thrust.
	var reach := lerpf(0.91, 0.48 + 0.52 * _cur_r_arm.z, _cur_staff_aim)
	var lateral := _cur_r_arm.x * 0.12 - (0.34 - 0.17 * _cur_r_arm.z) * _cur_staff_aim
	var offset := Vector3(lateral, _cur_r_arm.y * 0.5, reach)
	if guard_target.is_finite() and not binding and weight > 0:
		offset = offset.lerp(Vector3(-0.50, -0.20, 0.17), weight)
	var center := right.lerp(left, 0.5) + offset * minf(r_limit, l_limit)
	if not binding and not guard_target.is_finite() and weight > 0:
		# A bare target meets the metal edge. The shorter stance above
		# lets a raised shield catch the haft instead.
		var length := blade_tip.position.y / _body_scale - half_span
		center = center.lerp(contact + contact.direction_to(center) * (length - 0.035), weight)
	# Solve shaft alignment against this frame's constrained midpoint. Using
	# the previous frame's rear hand missed a quick parry by 9 cm at 30 Hz.
	var prior_r := _right_frame
	var prior_l := _left_frame
	var r_offset := Vector3.ZERO
	var l_offset := Vector3.ZERO
	for i in (8 if weight > 0 else 4):
		if i == 0 or weight > 0:
			var aim := axis.lerp(center.direction_to(contact), weight) if weight > 0 else axis
			_right_frame = _hand_frame(Vector3.BACK, aim, prior_r, dt)
			_left_frame = _hand_frame(Vector3.BACK, -_right_frame.y, prior_l, dt)
			r_offset = _right_frame.y * half_span + _right_frame * _grip_offset_r
			l_offset = -_right_frame.y * half_span + _left_frame * _grip_offset_l
		center = right + r_offset + (center - right - r_offset).limit_length(r_limit)
		center = left + l_offset + (center - left - l_offset).limit_length(l_limit)
	_reach("RightArm", "RightForeArm", "RightHand", center - r_offset, Vector3(-0.62, -1, -0.24))
	_reach("LeftArm", "LeftForeArm", "LeftHand", center - l_offset, Vector3(0.62, -1, -0.24))

func _arm_length(side: String) -> float:
	var elbow := _body_joint(side + "ForeArm")
	return (elbow.distance_to(_body_joint(side + "Arm")) + elbow.distance_to(_body_joint(side + "Hand"))) * 0.985

## Retain the original sole height and foot angle on the ground. A bent-knee
## rest pose cannot be straightened like a human leg (notably the brute).
func _pose_leg(side: String, thigh: Vector3, shin: Vector3, kick := Vector2.ZERO) -> void:
	var top := side + "UpLeg"
	var mid := side + "Leg"
	var end := side + "Foot"
	var foot: int = _bones[end]
	var rest := _skel.get_bone_global_rest(foot)
	var hip := _body_joint(top)
	var knee := _body_joint(mid)
	var upper := hip.distance_to(knee)
	var lower := knee.distance_to(_body_joint(end))
	var target := hip + thigh * upper + shin * lower
	var lift := maxf(0.0, thigh.z - shin.z - 0.11) * 0.26
	if _stride > 0.001:
		if side == "Right":
			target.z -= minf(_stride, 0.21) / _body_scale
		elif kick.is_zero_approx():
			lift += minf(_stride, 0.11) * (1.0 - smoothstep(0.15, 0.45, _stride))
	target.y = (_skeleton_to_body * rest).origin.y + lift - (_cur_hips_offset.y + minf(_cur_pivot_offset.y, 0.0)) / _body_scale
	var sole := rest.basis.orthonormalized()
	if not kick.is_zero_approx():
		target += Vector3(0, kick.y, kick.x) * (upper + lower)
		sole = Basis(Vector3.RIGHT, -1.45 * kick.x) * sole
	_reach(top, mid, end, target, Vector3(signf(thigh.x) * 0.17, kick.x, 1))
	var parent := _skel.get_bone_global_pose(_bones[mid]).basis.orthonormalized()
	_skel.set_bone_pose_rotation(foot, (parent.transposed() * sole).get_rotation_quaternion())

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

func stab_target(spot: int) -> Vector3:
	# The reticle, sword and sparks all use the same animated body point.
	var center := Vector3.UP * rig_height * 0.65
	if _bones.has("Spine02"):
		center = _bone_local_xform("Spine02").origin
	var bias := Vector3(0.0, 0.0, 0.07)
	match spot:
		Spot.KNEE:
			center = _bone_local_xform("LeftLeg").origin
			bias = Vector3(0.0, 0.035, 0.035)
		Spot.RIBS:
			center = _bone_local_xform("Spine01").origin
			bias.x = -0.065 if archetype == Family.POLEARM else 0.025
		Spot.CHEST:
			bias.y = 0.075
		Spot.COLLAR:
			bias = Vector3(-0.04, 0.058, 0.065)
		Spot.LEFT_SHOULDER, Spot.RIGHT_SHOULDER:
			var side := -1.0 if spot == Spot.RIGHT_SHOULDER else 1.0
			bias = Vector3(0.06 * side, 0.05 + 0.025 * side, 0.048)
	return to_global(center + bias * rig_height)

func _sync_equipment_sockets() -> void:
	if _skel == null:
		return
	# Apply the bind-space offset before stripping centimetre and body scale.
	socket_weapon_r.transform = (_bone_local_xform("RightHand") * _right_grip).orthonormalized()
	socket_shield_l.transform = (_bone_local_xform("LeftHand") * _left_grip).orthonormalized()
	if _helm_holder.get_child_count() > 0 or _crown_aura:
		var head_xf := _bone_local_xform("Head")
		var rest := _skeleton_to_body * _skel.get_bone_global_rest(_bones["Head"])
		socket_helmet.transform = Transform3D(head_xf.basis.orthonormalized() * rest.basis.orthonormalized().transposed(), head_xf.origin)

func _update_telegraph_vfx(delta: float) -> void:
	var active := _telegraph_color.a > 0.05
	var on_blade := active and incoming_kind in [EBTypes.AttackKind.SLASH, EBTypes.AttackKind.THRUST, EBTypes.AttackKind.TITAN_SMASH]
	if on_blade != _lit or (on_blade and (_lit_left != _left_lead or _telegraph_light.light_color != _telegraph_color)):
		_lit = on_blade
		_lit_left = _left_lead
		for state in _blade_materials:
			var lit: bool = on_blade and state.left == _left_lead
			var mat: StandardMaterial3D = state.mat
			mat.emission_enabled = lit or state.on
			mat.emission = _telegraph_color if lit else state.color
			mat.emission_energy_multiplier = 0.85 if lit else state.power
	if active:
		_telegraph_light.light_color = _telegraph_color
		# Trace the limb that is about to hit. A glowing sword on a kick
		# reads as a parry opportunity even though the attack breaks guard.
		match incoming_kind:
			EBTypes.AttackKind.BASH:
				if _has_shield:
					_telegraph_light.position = socket_shield_l.position + socket_shield_l.basis.z * (_palm_width + 0.15)
				elif archetype == Family.GIANT_TITAN:
					_telegraph_light.position = socket_shield_l.position + Vector3.BACK * 0.12
				else:
					_telegraph_light.position = _bone_local_xform("LeftForeArm").origin + Vector3.BACK * 0.18
			EBTypes.AttackKind.KICK:
				_telegraph_light.position = _bone_local_xform("LeftLeg").origin + Vector3.BACK * 0.21
			EBTypes.AttackKind.STEPBACK_CHARGE:
				_telegraph_light.position = _bone_local_xform("Spine02").origin + Vector3.BACK * rig_height * 0.21
			_:
				var socket := socket_shield_l if _left_lead else socket_weapon_r
				_telegraph_light.position = socket.transform * (blade_tip.position * 0.40)
	var flash := 0.92 + 1.16 * smoothstep(0.60, 0.97, _pose_time / _pose_duration)
	_telegraph_light.light_energy = lerpf(_telegraph_light.light_energy, flash if active else 0.0, minf(1.0, delta * 20.0))
	_telegraph_light.visible = _telegraph_light.light_energy > 0.01

func _dir_vec(dir: int) -> Vector2:
	# Both rigs face local +Z. The duel camera sees the player's back and
	# the enemy's front, independent of the encounter's world yaw.
	var screen := Vector2.from_angle(EBTypes.dir_to_angle(dir))
	return Vector2(-screen.x if _is_player else screen.x, -screen.y)
