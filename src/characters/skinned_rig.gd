class_name EBSkinnedRig
extends EBCharacterRig

## A pose drives the arm and wrist bones. Equipment follows the two grip
## frames baked into the skin; it never interpolates separately from the hand.
signal landed(combo: int)
signal stepped(weight: float)
## Exploration only. Emitted on the first posed frame of a grounded heel
## strike, not on a timer and never for the separate combat lunge above.
signal foot_planted(left: bool)

const Fit = preload("res://src/characters/gear_fit.gd")
const ArmChain := preload("res://src/characters/arm_chain.gd")
const Motion := preload("res://src/core/duel_motion.gd")
const WeaponProfile := preload("res://src/core/weapon_profile.gd")
const Regroup := preload("res://src/characters/regroup_pose.gd")
const PlayerPose := preload("res://src/characters/player_pose.gd")
const EnemyStroke := preload("res://src/characters/enemy_stroke.gd")
const TitanStroke := preload("res://src/characters/titan_stroke.gd")
const SwordForm := preload("res://src/characters/sword_form.gd")
const Finish := preload("res://src/combat/finish_beat.gd")
const Arrival := preload("res://src/characters/arrival_pose.gd")
const LastStand := preload("res://src/characters/last_stand.gd")
const Exchange := preload("res://src/characters/closing_exchange.gd")
const GearFall := preload("res://src/characters/falling_gear.gd")
const FallSupport := preload("res://src/characters/fall_support.gd")
const Steps := preload("res://src/characters/duel_steps.gd")
const Family := EBTypes.EnemyArchetype
const Zone := EBTypes.HitZone
const Spot := Motion.Spot
const PLAYER_HEIGHT := 1.89
const STAB_CONTACT := 0.10
const FOLLOW_THROUGH := 0.15
const BIND_DWELL := 0.14
const SWEEP_BIND := 0.13
const RETREAT_DISTANCE := 1.15
const SLAM_LANDING := 1.62 # Multiple of contact time: body first, then floor.
const EdgePalette := preload("res://src/combat/edge_palette.gd")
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
## A scheduled contact is a hard stop for this pose only. Physics decides
## when it lands; render frames may be shorter or longer than a physics tick.
var contact_limit := INF
var _stride := 0.0
var opening_kind := EBTypes.BreakKind.NONE
var incoming_draw := 0.0
var strike_connected := false
var _bite := 0.0
var _cut_link := PlayerPose.Link.FIRST
## Set before playing an enemy windup. The strike itself is selected by play_pose.
var incoming_kind: int = EBTypes.AttackKind.SLASH
var cutscene_speed := 1.0
var inertia := 0.0
var _counter_target := Vector3.INF
var _standing_target := Vector3.INF
var hit_zone := Zone.TORSO
var _jolt_age := 0.0
var _jolt_power := 0.0
var _tail := FOLLOW_THROUGH
var _beat := Motion.Beat.OPEN
var _feint := false
var _committed := false
var _finish: Finish
var _support: FallSupport
var _withdraw_start := 0.0
var _last_point := Vector3.INF
var _last_weight := 0.0
var loose_gear: Dictionary[bool, GearFall] = {}
var entrance: Finish.Role
var _steps := Steps.new()
var _motion := preload("res://src/characters/motion_library.gd").new()
var _gait := preload("res://src/characters/travel_cycle.gd").new()
var _travel_speed := 0.0
var _body_twist := 0.0
var _left_lead := false
var _lit_left := false
var _cut_axis := Vector2.ZERO
var _hit_strength := 0.5
var _pressure := 0.0
var _form: SwordForm
var _interlude := ""
var _regroup := Regroup.new()
var _player_pose: PlayerPose
var _stroke: EnemyStroke
var _transfer: EnemyStroke
var _titan: TitanStroke
var _heaving := false
var _breath := preload("res://src/characters/breath_cycle.gd").new()
var _unarmed := false
var _combo_kind: int = EBTypes.ComboKind.NONE
var _bind_goal := 0.0
var _bind_pressure := 0.0
var _bind_travel := 0.0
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
var _right_chain: ArmChain
var _left_chain: ArmChain
var _edge_to_shaft := Basis.IDENTITY

var _is_player: bool = false
var armory_stance := false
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
var _lit_color := Color.TRANSPARENT
var edge_element := EBTypes.Element.NONE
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
	_set_weight_class("")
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
	_skel = EBGlbRigAdapter.find_humanoid(_char_instance)
	if not _skel:
		push_error("Missing humanoid equipment sockets on %s" % key)
		return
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
	_right_chain = ArmChain.new(self, "Right", _right_grip, _grip_offset_r)
	_left_chain = ArmChain.new(self, "Left", _left_grip, _grip_offset_l)
	_gait.fit(self)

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
	_heaving = false
	_titan = null
	_is_player = true
	_unarmed = unarmed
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
	_breath.identify(eid)
	_form = SwordForm.new(Motion.FORMS[eid]) if Motion.FORMS.has(eid) else null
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
	_set_weight_class(eid)
	_apply_pose_immediate()

func _set_weight_class(id: String) -> void:
	_heaving = false
	_titan = TitanStroke.new(id, rig_height, blade_tip.position.length()) if archetype == Family.GIANT_TITAN else null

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
	# GearFit lays out the broad side for the inventory. In the closed
	# hand the cutting plane runs through the knuckles, not the palm.
	# Rotate the entire fitted mesh once, before deriving the real blade
	# markers. The axe bit is on the negative side of its authored X axis.
	var turn := PI * 0.5 if _weapon_key in ["battle_axe", "halberd", "holy_war_halberd"] else -PI * 0.5
	inst.transform = Fit.weapon(def, length, _palm_radius).rotated(Vector3.UP, turn)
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
	_weapon_length = WeaponProfile.fitted_length(rig_height, float(def.ratio) * scale_mult, _is_dual_wield)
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
	var bridge := _transfer
	guard_target = Vector3.INF
	var pose := "stepback" if move.kind == EBTypes.AttackKind.STEPBACK_CHARGE else "windup"
	play_pose(pose, move.windup, move.dir, tell_color(move))
	_transfer = bridge
	_attack_context(move)

func begin_strike(move: Dictionary, following: Dictionary = {}) -> void:
	# Let the exit run up to the next draw. Previously most attacks
	# snapped to a common idle for the last 5–12 frames of recovery.
	var tail: float = move.recovery
	play_pose(ATTACK_POSES[move.kind], move.active + tail, move.dir)
	_attack_context(move)
	edge_element = move.get("element", EBTypes.Element.NONE)
	_tail = tail
	if not following.is_empty():
		_transfer = EnemyStroke.new()
		if _titan:
			_titan.follow(following)
		else:
			_transfer.transfer(archetype, move, following)

func _attack_context(move: Dictionary) -> void:
	# play_pose clears transient state. Both halves of a move must use the
	# same leading hand, beat and commitment, even from a single-move demo.
	incoming_kind = move.kind
	_lead_with_left(_is_dual_wield and move.get("offhand", false))
	_beat = move.get("beat", Motion.Beat.OPEN)
	_feint = move.get("feint", false)
	_committed = move.get("overreach", 0) != 0

func set_locomotion(speed_ratio: float) -> void:
	if _pose not in ["idle", "walk", "run"]:
		return
	super.set_locomotion(speed_ratio)
	if _pose == "idle" and speed_ratio > 0.018:
		# A slight stick deflection still moves the controller. Reserve
		# the dead band for the last few millimetres of deceleration.
		_pose = "walk"
	_travel_speed = 0.0 if _pose == "idle" else clampf(speed_ratio, 0.0, 1.0) * EBPlayerController.SPRINT_SPEED

func play_pose(pose_name: String, duration: float = 0.35, dir: int = EBTypes.Dir8.RIGHT, telegraph: Color = Color.TRANSPARENT) -> void:
	_heaving = false
	if _titan:
		if pose_name in ["windup", "stepback"]:
			_titan.prepare(self, dir)
		elif pose_name in ["smash", "bash", "charge", "deflected"]:
			_titan.release(self)
	# The isolated pose viewer can also ask for either clip without a
	# controller. Never carry exploration pins across a duel/teleport.
	_travel_speed = 1.55 if pose_name == "walk" else (EBPlayerController.SPRINT_SPEED if pose_name == "run" else 0.0)
	if _gait.active and pose_name not in ["walk", "run"]:
		_gait.reset()
	contact_limit = INF
	entrance = null
	edge_element = EBTypes.Element.NONE
	strike_connected = false
	_bite = 0.0
	if _is_player:
		guard_target = Vector3.INF
	_cut_axis = Vector2.ZERO
	_cut_link = PlayerPose.Link.FIRST
	_tail = FOLLOW_THROUGH
	_beat = Motion.Beat.OPEN
	_feint = false
	_committed = false
	_finish = null
	_support = null
	_last_point = Vector3.INF
	_last_weight = 0.0
	loose_gear.clear()
	_combo_kind = EBTypes.ComboKind.HUGE if pose_name == "jump_finisher" else EBTypes.ComboKind.NONE
	_bind_goal = 0.0
	_bind_pressure = 0.0
	_bind_travel = 0.0
	_counter_target = Vector3.INF
	_standing_target = Vector3.INF
	_transfer = null
	_jolt_power = 0.0
	hit_zone = Zone.TORSO
	_hit_strength = 0.5
	_pressure = 0.0
	_stagger_kind = EBTypes.BreakKind.NONE
	_stab_point = Vector3.INF
	speech_accent = 0.0
	_interlude = "roar" if pose_name == "phase_roar" else "retreat"
	if _is_player and pose_name == "swing":
		_steps.start_cut(_cur_pivot_offset.z)
	elif pose_name in ["hit_react", "block_hit"]:
		_steps.start_recoil(_cur_pivot_offset)
	elif not _is_player and (pose_name in ["windup", "swing", "smash", "bash", "thrust"] \
			or ((_titan or archetype == Family.HEAVY_SHIELD) and pose_name in ["stepback", "charge"])):
		_steps.start_attack()
	super.play_pose(pose_name, duration, dir, telegraph)
	if _titan and pose_name == "deflected":
		# Meet the rising blade along the same arc, including on a late read.
		guard_target = clash_contact()

func begin_arrival(role: Finish.Role) -> void:
	play_pose("ready", role.duration)
	entrance = role
	# Start on the approach mark even on a retry from a prone pose.
	advance_pose(0.0)

func begin_interlude(style: String, duration: float) -> void:
	var pose := "phase_roar" if style in ["roar", "fury_roar"] else "phase_retreat"
	play_pose("answer" if _is_player else pose, duration)
	_interlude = style

func begin_cut(dir: int, combo: int, angle := NAN, element := EBTypes.Element.NONE, previous := EBTypes.Dir8.NONE) -> void:
	var finisher := combo != EBTypes.ComboKind.NONE
	play_pose("jump_finisher" if finisher else "swing", swing_duration(finisher), dir)
	_cut_link = PlayerPose.link_from(previous, dir)
	edge_element = element
	_combo_kind = combo
	# Combo recognition uses eight sectors; the visible sword needn't
	# snap to the centre of one. Local X and Y face opposite screen axes.
	if is_finite(angle):
		_cut_axis = -Vector2.from_angle(angle)

func aim_counter(joint: Vector3, zone := Zone.TORSO) -> void:
	var body := to_local(joint)
	var height := duel_opponent_height
	if zone != Zone.TORSO:
		# A recoiling head can be behind the starting line. Follow it with
		# the player's step instead of stopping the blade at the old mark.
		_counter_target = Vector3(
			clampf(body.x, -0.38, 0.38),
			clampf(body.y, 0.53, 2.70),
			clampf(body.z - height * 0.048, duel_spacing - height * 0.34, duel_spacing + height * 0.10))
		return
	var lift := 0.044 if _pose == "jump_finisher" else 0.021
	# The chest can be behind the standing line during a rapid reversal.
	# Let the next step close that gap without stretching the blade.
	_counter_target = Vector3(
		clampf(body.x, -0.16, 0.16),
		clampf(body.y + height * lift, 1.02, 1.84),
		clampf(body.z - height * 0.086, duel_spacing - height * 0.18, duel_spacing + height * 0.025))

func aim_attack(zone: int) -> void:
	# The incoming edge is committed to the original standing line, even
	# if the player has already begun a sidestep. A shield can intercept it.
	var x := 0.0
	var y := 0.68
	match zone:
		Zone.HEAD: y = 0.862
		Zone.LEFT_ARM, Zone.RIGHT_ARM:
			x = -0.095 if zone == Zone.LEFT_ARM else 0.095
			y = 0.735
		Zone.RIBS: y = 0.555
		Zone.LEFT_LEG, Zone.RIGHT_LEG:
			x = -0.052 if zone == Zone.LEFT_LEG else 0.052
			y = 0.39
	_standing_target = Vector3(x * duel_opponent_height, y * duel_opponent_height,
		duel_spacing - duel_opponent_height * 0.105)

func stroke_direction() -> Vector2:
	return -_dir_vec(_pose_dir)

func begin_evade(side: int, seconds: float, move: Dictionary) -> void:
	incoming_kind = move.get("kind", EBTypes.AttackKind.SLASH)
	play_pose("dodge_l" if side == EBTypes.DodgeSide.LEFT else "dodge_r", seconds, move.get("dir", EBTypes.Dir8.NONE))

func push_bind(fraction: float) -> void:
	if _pose == "clash":
		_bind_goal = clampf(fraction, 0.0, 1.0)

func airborne_focus() -> float:
	if _pose != "jump_finisher":
		return 0.0
	var amount := 1.0 if _combo_kind == EBTypes.ComboKind.ULTRA else 0.63
	return amount * (1.0 - smoothstep(0.45, 0.90, _pose_time / _pose_duration))

func begin_stagger(kind: int, duration: float, elapsed := 0.0) -> void:
	# Resume the existing loss of balance after each hit, rather than
	# throwing both arms up again between strokes of a combo.
	play_pose("staggered", duration + elapsed)
	_pose_time = elapsed
	_stagger_kind = kind

func stab_at(world_point: Vector3) -> void:
	play_pose("exec_stab", 0.34, EBTypes.Dir8.UP)
	_stab_point = to_local(world_point)

func hold_opening() -> void:
	# Keep the joint where the finger found it until the blade arrives.
	play_pose("exposed", STAB_CONTACT + 0.13)

func fall_after_hit(finish: Finish) -> void:
	play_pose("death", finish.duration - Finish.SETTLE)
	_finish = finish
	_finish.victim = self
	if finish.opponent:
		_support = FallSupport.new(self)
	contact_limit = finish.lead

func withdraw(finish: Finish, duration: float) -> void:
	cutscene_speed = 1.0
	play_pose("withdraw", duration + 0.06, EBTypes.Dir8.NONE if finish.axis.is_zero_approx() else _pose_dir)
	_finish = finish
	_withdraw_start = maxf(finish.lead, finish.duration - duration)

func receive_blow(dir: int, strength: float, guarding := false, stroke := Vector2.ZERO, zone := Zone.TORSO) -> void:
	# Only an uncompleted physical recoil can contribute to the next hit.
	# Never carry momentum into a new break, spell, restart or stance.
	var carry := 0.0
	if _pose == "hit_react" and not _cut_axis.is_zero_approx():
		carry = (0.68 + _pressure * 0.32) * smoothstep(0.0, 0.12, _pose_duration - _pose_time)
	play_pose("block_hit" if guarding else "hit_react", (0.20 if guarding else 0.21) + strength * 0.10, dir)
	_hit_strength = strength
	if guarding:
		return
	jolt(zone, strength)
	if not _is_player:
		_pressure = carry
		_cut_axis = _dir_vec(dir) if stroke.is_zero_approx() else Vector2(stroke.x, -stroke.y)
		_pose_duration += 0.04 + inertia * 0.06
	# Compress on contact without paying an artificial frame of recovery.
	advance_pose(0.0)

func jolt(zone: int, strength: float) -> void:
	hit_zone = zone
	_jolt_age = 0.0
	_jolt_power = strength * (1.0 if _is_player else 1.0 - 0.32 * inertia)

func bite(power: float) -> void:
	strike_connected = true
	if _pose in ["swing", "jump_finisher", "smash", "thrust", "exec_stab"]:
		_bite = clampf(0.40 + 0.33 * power + 0.23 * inertia, 0.0, 0.96)

func _edge_time() -> float:
	if _bite <= 0.0:
		return _pose_time
	var impact := contact_delay(_pose == "jump_finisher") if _is_player else _impact_time()
	if _pose == "exec_stab":
		impact = STAB_CONTACT
	return PlayerPose.loaded_time(_pose_time, impact, _pose_duration, _bite)

func compress_contact(phase: float, power: float, axis: Vector2) -> void:
	if _pose not in ["hit_react", "death"]:
		return
	# An additive pulse on the loaded side, evaluated without advancing
	# the attack. Both hands inherit the chest, so even a pole stays rigid.
	var compression := sin(PI * phase) * power * (1.0 - 0.43 * inertia)
	var recoil := Vector3(-0.063 + 0.11 * axis.y, 0.055 * axis.x, -0.087 * axis.x) * compression
	var neck := Vector3(-0.15 + 0.16 * axis.y, 0.08 * axis.x, -0.13 * axis.x) * compression
	if hit_zone in [Zone.RIBS, Zone.LEFT_LEG, Zone.RIGHT_LEG]:
		recoil.x += 0.16 * compression
		neck *= 0.44
	_rotate_bone_delta("Spine02", _cur_spine_rot * 0.35 + recoil)
	_rotate_bone_delta("Head", _cur_head_rot + neck)
	_sync_equipment_sockets()

func intercept_point() -> Vector3:
	return shield_contact(0.05) if _has_shield else clash_contact()

func turn_aside(dir: int) -> void:
	play_pose("block_hit" if _has_shield else "deflected", 0.19, dir)

func swing_duration(finisher: bool) -> float:
	return (0.445 if finisher else 0.265) + inertia * 0.075

func contact_delay(finisher: bool) -> float:
	return (0.16 if finisher else 0.095) + inertia * 0.043

func _impact_time() -> float:
	if _titan and _pose == "deflected":
		return SWEEP_BIND
	return maxf(0.04, (_pose_duration - _tail) * EBCombatEngine.IMPACT_FRACTION)

func trail_end() -> float:
	# A longer recovery must not paint a second attack as the weapon is
	# lifted. Stop drawing at the end of the cutting or thrusting motion.
	if _is_player:
		return _pose_duration * (0.60 if _pose == "jump_finisher" else 0.65)
	if guard_target.is_finite() or _pose == "thrust":
		return _impact_time() * 1.27
	if _pose == "smash" and _pose_dir == EBTypes.Dir8.DOWN:
		return _impact_time() * SLAM_LANDING
	return _impact_time() * (1.73 if strike_connected else 2.02)

func shield_height() -> float:
	return rig_height * float(EBAssetRegistry.SHIELDS[_shield_key].ratio) if _has_shield else 0.0

func plate_size() -> float:
	# Relative to the bearer, from a buckler to a tower shield.
	return smoothstep(0.27, 0.45, shield_height() / rig_height)

func shield_contact(rise := 0.16) -> Vector3:
	if not _has_shield:
		return socket_shield_l.global_position
	return socket_shield_l.to_global(Vector3(0, shield_height() * rise, _shield_depth()))

func burst_target() -> Vector3:
	# Meet the near side of the torso, below the ribs of a tall opponent.
	var height := clampf(duel_opponent_height * 0.60, 1.12, 1.44)
	return to_global(Vector3(0.04, height, duel_spacing - duel_opponent_height * 0.135))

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

func hit_joint(zone: int) -> Vector3:
	match zone:
		Zone.HEAD:
			return to_global(_bone_local_xform("Head").origin + Vector3.UP * rig_height * 0.041)
		Zone.LEFT_ARM, Zone.RIGHT_ARM:
			var side := "Left" if zone == Zone.LEFT_ARM else "Right"
			var shoulder := _bone_local_xform(side + "Arm").origin
			return to_global(shoulder.lerp(_bone_local_xform(side + "ForeArm").origin, 0.14))
		Zone.RIBS:
			return to_global(_bone_local_xform("Spine01").origin)
		Zone.LEFT_LEG, Zone.RIGHT_LEG:
			var side := "Left" if zone == Zone.LEFT_LEG else "Right"
			var hip := _bone_local_xform(side + "UpLeg").origin
			return to_global(hip.lerp(_bone_local_xform(side + "Leg").origin, 0.81))
	return spell_target()

func ground_contact() -> Vector3:
	# Include the lunge/retreat, but don't lift a floor effect with the torso.
	return to_global(_model_pivot.position.slide(Vector3.UP))

## Even a successful early parry must bring both weapons together before
## the recoil. Share the clash solver just through the contact frame.
func binding_blades() -> bool:
	return duel_spacing > 0.0 and (_pose == "clash" or (_pose == "intercept" and not _has_shield)
		or (_pose in ["parry", "deflected"] and _pose_time <= BIND_DWELL))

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
			var arm_reach := rig_height * 0.17
			if archetype == Family.POLEARM:
				arm_reach = minf(arm_reach, _arm_length("Left") * _body_scale - 0.28 * rig_height)
			reach = arm_reach + blade_tip.position.y - WeaponProfile.STAFF_HAND_SPAN * _weapon_length
		"swing", "jump_finisher":
			# A cut crosses the near shoulder rather than grazing it at the
			# limit of a straight arm. Leave room for the bent elbow.
			reach -= 0.14
			if _counter_target.is_finite():
				reach -= clampf(_counter_target.y - 1.32, 0.0, 0.55) * 0.36
				reach -= 0.41 * smoothstep(1.84, 2.67, _counter_target.y)
				reach -= 0.31 * (1.0 - smoothstep(0.58, 1.02, _counter_target.y))
				reach -= maxf(0.0, absf(_counter_target.x) - 0.16) * 0.54
				# Leave a palm of extra step for the turn through a low
				# target. The shorter the head, the less room to bend the elbow.
				reach -= 0.105 * (1.0 - smoothstep(0.76, 1.03, blade_tip.position.length()))
				if action == "jump_finisher":
					# A hooked edge needs clearance across the line of flight.
					# Take off farther out so the heel doesn't pass the target.
					reach += 0.18 * (blade_tip.position - blade_base.position).slide(Vector3.UP).length()
			if archetype == EBTypes.EnemyArchetype.POLEARM:
				reach -= WeaponProfile.STAFF_HAND_SPAN * _weapon_length
	var target_z := _counter_target.z if _counter_target.is_finite() else duel_spacing - duel_opponent_height * 0.135
	# A short mace can be just as reach-limited as a shield against a
	# giant. Close the distance with the feet, never by scaling the blade.
	var close_in := _counter_target.is_finite() or (action == "bash" and (_is_dual_wield or _is_player))
	var limit := 1.56 if close_in else 1.24
	if _counter_target.is_finite():
		limit += 0.23 * smoothstep(1.85, 2.60, _counter_target.y)
	return clampf(target_z - reach, 0.0, limit)

func _process(delta: float) -> void:
	advance_pose(delta)

func reach_contact(hold := false) -> float:
	if not is_finite(contact_limit):
		return 0.0
	# Several physics ticks can pass without drawing the final part of the
	# approach. Solve that part once before sampling the held blade.
	var remaining := (contact_limit - _pose_time) / cutscene_speed
	if remaining > 0.0:
		advance_pose(remaining)
	if not hold:
		contact_limit = INF
	return remaining

func advance_pose(delta: float) -> void:
	if not _skel or not is_visible_in_tree():
		return
	delta *= cutscene_speed
	if is_finite(contact_limit):
		if _pose_time >= contact_limit:
			return
		delta = minf(delta, contact_limit - _pose_time)
	# A 30 Hz frame can straddle the elbow crossing the torso. Integrate
	# these arcs in short segments but submit only one pose at contact.
	var weighted := _titan != null or (archetype == Family.HEAVY_SHIELD and _pose in ["stepback", "charge"])
	if weighted and delta > 0.0112 and _pose in ["windup", "stepback", "smash", "bash", "charge", "deflected"]:
		var count := mini(90, ceili(delta * 120.0 - 0.00001))
		for i in count:
			_advance_body(delta / count)
	elif delta > 0.017 and delta < 0.1 and _pose in ["windup", "swing", "jump_finisher", "withdraw", "bash"]:
		var count := ceili(delta * 60.0 - 0.00001)
		for i in count:
			_advance_body(delta / count)
	else:
		_advance_body(delta)

func _advance_body(delta: float) -> void:
	_clock += delta
	_breath.advance(delta, duel_opponent_height > 0.0, _is_dual_wield, 0.0 if _is_player else inertia, inertia)
	var previous_time := _pose_time
	_pose_time += delta
	var t := clampf(_edge_time() / maxf(0.05, _pose_duration), 0.0, 1.0)
	if (_pose == "exposed" and t < 1.0) or (_pose == "death" and _finish and _pose_time <= _finish.lead):
		_update_telegraph_vfx(delta)
		return

	# Keep the loaded pose through the render frame that crosses the physics boundary.
	var preparing := _pose == "windup" or _pose == "stepback"
	var expired := _pose_time - delta >= _pose_duration if preparing or _transfer else t >= 1.0
	if expired and _pose not in ["idle", "walk", "run", "block", "staggered", "clash", "death", "collapse", "phase_kneel", "channel"]:
		_pose = "idle"
		_pose_time = 0.0
		_bite = 0.0
		entrance = null
		_transfer = null
		_jolt_power = 0.0
		_telegraph_color = Color.TRANSPARENT
	if _left_lead and _pose not in ["windup", "swing", "deflected", "clash"]:
		_lead_with_left(false)

	var r_arm := Vector3(-0.32, -0.89, 0.32)
	var r_fore := Vector3(-0.13, 0.07, 0.98)
	var l_arm := Vector3(0.34, -0.85, 0.39)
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
	# Keep the same bend in a giant's knees. A fixed 4 cm crouch ran
	# longer shins out of reach at the crest of a breath, lifting a boot.
	var hips_off := Vector3(0.0, -0.04 * rig_height / PLAYER_HEIGHT, 0.0)
	var blade_up := Vector3(-0.20, 0.94, 0.28)
	if _unarmed:
		r_arm = Vector3(-0.32, -0.94, -0.04)
		l_arm = Vector3(0.32, -0.94, -0.04)
		r_fore = Vector3(0.06, -0.96, 0.27)
		l_fore = Vector3(-0.06, -0.96, 0.27)
		blade_up = Vector3(0, 0.27, 0.96)
		spine_rot = Vector3(0.03, 0.03, 0.0)
		head_rot = Vector3(-0.03, -0.04, 0.0)
	elif _is_player and armory_stance:
		# Private fitting-room rig only. Lower the shield below the gorget,
		# and carry the weapon clear of the visor at the default camera yaw.
		var reach := smoothstep(0.78, 1.23, blade_tip.position.length())
		r_arm = Vector3(-0.46, -0.87, 0.12)
		r_fore = Vector3(-0.20, 0.04, 0.96)
		l_arm = Vector3(0.42, -0.91, -0.03)
		l_fore = Vector3(0.12, -0.44, 0.87)
		blade_up = Vector3(-0.38, 0.93, 0.08).lerp(Vector3(-0.14, 0.99, 0.04), reach)
		spine_rot = Vector3(0.025, 0.15, -0.035)
		head_rot = Vector3(-0.045, -0.25, 0.015)
	elif _is_player and duel_opponent_height > 0.0:
		# Carry the blade outside the line of sight, below the adversary's
		# face. Keep the elbow free to come across for a backhand.
		var high := smoothstep(2.32, 2.94, duel_opponent_height)
		blade_up = Vector3(-0.29, 0.73, 0.64).lerp(Vector3(-0.34, 0.81, 0.52), high)
		r_arm = Vector3(-0.53, -0.78, 0.13)
		r_fore = Vector3(-0.27, -0.17, 0.90)
		# A resting shield hangs beside the hip, clearly different from
		# presenting the face to stop an incoming blade.
		l_arm = Vector3(0.46, -0.91, 0.08)
		l_fore = Vector3(0.14, -0.37, 0.82)
		# Carry a long shaft in a forward guard instead of holding the
		# entire point above the frame. Do not change the striking reach.
		var long := smoothstep(0.92, 1.23, blade_tip.position.length())
		blade_up = blade_up.lerp(Vector3(-0.56, 0.41, 0.72), long)
		r_fore.y -= 0.14 * long
		hips_off.y -= 0.045 + 0.045 * inertia
		spine_rot.x += 0.15
		head_rot.x += 0.09 * high
	elif archetype == EBTypes.EnemyArchetype.GIANT_TITAN:
		r_arm = Vector3(-0.45, -0.85, 0.24)
		r_fore = Vector3(-0.28, -0.30, 0.91)
		blade_up = Vector3(-0.66, 0.68, 0.32)
		l_fore = Vector3(0.25, -0.58, 0.80)
		if _model_key == "stone_golem":
			# Keep the hammer above the fist, clear of the closer helmet.
			r_fore = Vector3(-0.15, -0.27, 0.94)
			blade_up = Vector3(-0.18, 0.97, 0.04)
	elif _is_dual_wield:
		blade_up = Vector3(-0.61, 0.65, 0.45)
		spine_rot.x = 0.21
		hips_off.y -= 0.07
	elif not _is_player and _has_shield:
		# Low guard at rest: see the face and the start of a shield bash.
		# Wide guards present the sword outside the shoulder, not across the eyes.
		l_arm = Vector3(0.49, -0.84, 0.18)
		l_fore = Vector3(0.17, -0.30, 0.92)
		if _shield_key == "tower_shield":
			l_arm = Vector3(0.57, -0.86, -0.28)
			l_fore = Vector3(0.48, -0.59, 0.76)
		if _wide_guard:
			r_fore = Vector3(-0.30, 0.06, 0.93)
			blade_up = Vector3(-0.57, 0.82, 0.05)
	var piv_off := Vector3.ZERO
	var piv_yaw := 0.0
	var piv_pitch := 0.0
	var long_roll := 0.0
	var blend_speed := 15.0
	_steps.active = false
	_motion.clear()
	if _gait.active or _pose in ["walk", "run"]:
		_gait.advance(self, delta, _travel_speed)
	var guard_depth := 0.0
	if _is_player and opening_kind != EBTypes.BreakKind.NONE and duel_spacing > 0.0:
		# Close part of a short weapon's gap while the rival is exposed.
		# Keep that ground on the return instead of jumping back every cut.
		guard_depth = 0.07 + clampf((duel_spacing - blade_tip.position.length() - rig_height * 0.51) * 0.56, 0.0, 0.49)

	# A parry starts in the shared bind; only the recovery follows the
	# player's stroke. Neither actor has a separate clock for blade contact.
	var state := "clash" if binding_blades() else _pose
	_heaving = _titan != null and (_pose == "deflected" or state in ["smash", "bash", "charge", "stepback"] or \
		(state == "windup" and incoming_kind in [EBTypes.AttackKind.TITAN_SMASH, EBTypes.AttackKind.BASH]))
	if _heaving:
		state = "titan"
	if state == "hit_react" and not _cut_axis.is_zero_approx():
		state = "struck"
	elif _is_player and state == "idle" and opening_kind != EBTypes.BreakKind.NONE:
		state = "player_action"
	elif state == "ready" or (_is_player and state in ["swing", "jump_finisher", "parry", "push_off", "rebound",
			"dodge_l", "dodge_r", "guard_break", "super_cast", "answer", "withdraw"]):
		state = "player_action"
	match state:
		"idle":
			# Track the visible windup from the rear leg. It is still an
			# unguarded stance, immediately replaceable by any input.
			if _is_player and incoming_draw > 0.0:
				var watch := smoothstep(0.02, 0.77, incoming_draw)
				piv_yaw = -0.18 * watch
				hips_off.y -= 0.11 * watch
				spine_rot.x += 0.14 * watch
				head_rot.x -= 0.12 * watch
				l_arm.z += 0.27 * watch
				l_fore.y += 0.26 * watch
				r_arm.z -= 0.37 * watch
				blade_up.x -= 0.48 * watch
				blade_up.y -= 0.18 * watch
				if incoming_kind == EBTypes.AttackKind.KICK:
					# Draw the resting plate back to the hip. Presenting it
					# here hid the knee and suggested the kick was blockable.
					var tuck := smoothstep(0.0, 0.19, incoming_draw)
					blend_speed = 32.0
					l_arm = l_arm.lerp(Vector3(0.24, -0.90, -0.68), tuck)
					l_fore = l_fore.lerp(Vector3(0.03, -0.76, 0.31), tuck)
		"player_action":
			if not _player_pose:
				_player_pose = PlayerPose.new()
			var body := _player_pose
			body.reset()
			match _pose:
				"idle": body.poised(opening_kind, inertia)
				"ready":
					var reach := smoothstep(0.92, 1.23, blade_tip.position.length())
					if entrance:
						if _is_player:
							Arrival.answer(body, entrance, t, reach)
						else:
							staff_aim = Arrival.present(body, entrance, t)
						_steps.arrive(t, entrance, _is_player)
					else:
						body.ready(t, reach)
				"swing", "jump_finisher":
					var at := contact_delay(_pose == "jump_finisher") / _pose_duration
					body.cut(t, _dir_vec(_pose_dir), _combo_kind, inertia, _approach(_pose), _counter_target.y,
						at, _cut_link, blade_tip.position.length())
					var stroke := t / at
					_motion.attack(_pose, archetype, _dir_vec(_pose_dir), body.turn, minf(1.0, stroke / 0.54),
						maxf(0.0, (stroke - 0.54) / 0.46), maxf(0.0, (t - at) / (1.0 - at)), true, false)
					if _counter_target.is_finite():
						# A high outside shoulder is beyond the old wrist-only
						# line. Step diagonally under it and drive off the knee.
						var high := smoothstep(1.65, 2.12, _counter_target.y)
						var plant := smoothstep(0.0, at - 0.04, t) * (1.0 - smoothstep(at, 0.84, t))
						var across := clampf(_counter_target.x + 0.14, -0.36, 0.48)
						var lean := high * plant * smoothstep(1.75, 2.52, _counter_target.z)
						body.offset.x += across * 0.65 * lean
						body.spine.z -= across * 0.23 * lean
						body.crouch += 0.08 * lean
					if _pose == "swing" and duel_spacing > 0.0:
						body.offset.z += _steps.cut(t, at, body.step_span, body.offset.z + body.advance, guard_depth)
				"dodge_l", "dodge_r":
					body.evade(_pose_time, _pose_duration, 1.0 if _pose == "dodge_l" else -1.0,
						incoming_kind, _pose_dir, duel_opponent_height)
				"parry", "push_off": body.deflect(t, _dir_vec(_pose_dir), _pose == "push_off")
				"rebound": body.deflect(t, -_dir_vec(_pose_dir), false)
				"guard_break": body.lose_guard(t, _dir_vec(_pose_dir))
				"super_cast": body.burst(t, _approach("bash"))
				"answer": body.answer(_interlude, t)
				"withdraw":
					if _finish:
						body.withdraw(t, _finish)
						if _finish.opponent:
							var phase := _finish.phase(_withdraw_start + _pose_time)
							# After meeting, follow through on the original line.
							# Never drag the hero along with a falling shoulder.
							if _finish.answer_time(phase) < 0.063:
								var target := _finish.target()
								_last_point = to_local(target) if target.is_finite() else Vector3.INF
							_last_weight = _finish.lock_weight(phase) if _last_point.is_finite() else 0.0
							Exchange.answer(body, _steps, _finish, phase, _last_point, blade_tip.position.length())
			r_arm = body.right
			r_fore = body.right_fore
			l_arm = body.left
			l_fore = body.left_fore
			blade_up = body.blade
			spine_rot = body.spine
			head_rot = body.head
			head_rot.x += speech_accent * 0.15
			spine_rot.x += speech_accent * 0.07
			piv_off = body.offset
			piv_yaw = body.turn
			hips_off.y = body.crouch
			advance = body.advance
			r_leg = body.right_thigh
			r_shin = body.right_shin
			l_leg = body.left_thigh
			l_shin = body.left_shin
			blend_speed = body.speed
		"titan":
			var action := _pose
			if preparing:
				action = "charge" if _pose == "stepback" else ATTACK_POSES[incoming_kind]
			var strike := 0.0 if preparing else _edge_time()
			_titan.sample(self, action, t, preparing, _impact_time(), strike)
			r_arm = _titan.right
			r_fore = _titan.fore
			l_arm = _titan.left
			l_fore = _titan.spare
			blade_up = _titan.blade
			spine_rot = _titan.spine
			head_rot = _titan.head
			piv_off = _titan.offset
			piv_yaw = _titan.turn
			hips_off.y = _titan.hips
			blend_speed = _titan.speed
		"windup", "stepback", "swing", "bash", "kick", "thrust", "charge":
			var action := _pose
			if preparing:
				action = "charge" if _pose == "stepback" else ATTACK_POSES.get(incoming_kind, "swing")
			# Load through the legs, hold the tell and accelerate into contact.
			# Extra shoulder follow-through spends recovery, not active time.
			var impact := _impact_time()
			var elapsed := 0.0 if preparing else _edge_time()
			var release := smoothstep(impact + 0.03, _pose_duration, elapsed)
			var drive := smoothstep(0.0, impact * 0.86, elapsed) * (1.0 - release)
			var load := smoothstep(0.03, 0.60 + 0.18 * inertia, t) if preparing else 1.0
			if preparing and _beat == Motion.Beat.RETURN:
				load = smoothstep(0.0, 0.47 + 0.13 * inertia, t)
			elif preparing and _beat == Motion.Beat.FINISH:
				# Two-stage lift: hesitate with the weight still over the back
				# foot, then commit on the same axis the player already saw.
				load = 0.62 * smoothstep(0.0, 0.39, t) + 0.38 * smoothstep(0.50, 0.79, t)
			if preparing and action == "kick":
				load = smoothstep(0.01, 0.37, t)
			# A readable hold is not a freeze. Let the last few centimetres
			# of the draw settle through the heel until the striking beat.
			if preparing and action != "charge":
				load = 0.93 * load + 0.07 * smoothstep(0.50, 1.0, t)
			var coil := sin(load * PI) if preparing else 0.0
			var ground := sin(PI * release)
			var phase := elapsed / impact
			var wind := load * (1.0 - smoothstep(0.0, 0.78, phase))
			var recoil := sin(PI * smoothstep(1.0, 2.45, phase)) if guard_target.is_finite() else 0.0
			blend_speed = 14.0 if preparing else 36.0
			var step := _approach(action)
			# Move the support leg before chambering a kick.
			var load_step := 1.0 if action == "kick" else (0.89 if action == "swing" else 0.56)
			if preparing:
				advance = step * load_step * load
			else:
				advance = step * lerpf(load_step, 1.0, drive) * (1.0 - release)
			match action:
				"swing":
					if not _stroke:
						_stroke = EnemyStroke.new()
					var line := _dir_vec(_pose_dir)
					_stroke.sample(archetype, _form.form if _form else Motion.Form.COMMON, _beat, inertia,
						line, _left_lead, load, phase, release, guard_target.is_finite(), strike_connected)
					r_arm = _stroke.arm
					r_fore = _stroke.fore
					l_arm = _stroke.other
					l_fore = _stroke.other_fore
					spine_rot = _stroke.spine
					head_rot = _stroke.head
					blade_up = _stroke.blade
					staff_aim = _stroke.staff
					piv_yaw = _stroke.yaw
					piv_off = _stroke.offset
					hips_off.y = _stroke.crouch
					l_leg.z += _stroke.knee
					l_shin.z -= 0.34 * _stroke.knee
					if duel_spacing > 0.0:
						advance += _stroke.stride
					if duel_opponent_height > 0.0:
						# Lower the entire plane of a tall bearer's cut.
						var drop := smoothstep(0.34, 0.85, rig_height - duel_opponent_height)
						if _left_lead and absf(line.x) > 0.95:
							# A high off-hand elbow has less room to descend on a
							# short knife. Match the other fighter's shoulder line.
							drop += 0.26 * wind * smoothstep(0.06, 0.18, rig_height - duel_opponent_height)
						drop *= 1.0 + 0.65 * line.y * (drive - wind)
						r_arm.y -= 0.18 * drop
						r_fore.y -= 0.20 * drop
						blade_up.y -= 0.18 * drop
						hips_off.y -= 0.12 * drop
					if preparing and _feint:
						# Finish the fake before the parry window. Only the real edge glows.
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
							# Sell the false push with the chest, not a shield
							# over the eyes and the hand that is really attacking.
							l_arm = l_arm.lerp(Vector3(0.29, -0.39, 0.91), fake)
							l_fore = l_fore.lerp(Vector3(-0.14, -0.37, 0.89), fake)
				"bash":
					# Lead with the plate, or fold the free arm behind its elbow.
					piv_yaw = 0.56 * coil - 0.44 * ground
					piv_off.x = 0.20 * coil - 0.14 * ground
					l_leg.z += 0.46 * coil
					l_shin.z -= 0.21 * coil
					l_arm = Vector3(0.65, -0.60, -0.35).lerp(Vector3(-0.12, 0.02, 1.0), drive)
					var finish := Vector3(-0.23, 0.02, 0.98) if _has_shield else Vector3(0.68, 0.53, -0.50)
					l_fore = Vector3(-0.44, 0.34, 0.82).lerp(finish, drive)
					r_arm = Vector3(-0.61, -0.55, -0.38)
					r_fore = Vector3(-0.25, 0.24, 0.91)
					blade_up = Vector3(-0.80, 0.55, 0.18)
					spine_rot = Vector3(0.32 * drive, lerpf(0.35, -0.62, drive), 0.10)
					hips_off.y = -0.10 - 0.22 * coil - 0.12 * ground
					head_rot.y -= 0.66 * piv_yaw
					r_fore.y += 0.55 * coil - 0.49 * drive
					l_arm.z += 0.86 * (1.0 - load)
					spine_rot.y += 0.25 * coil
					if _has_shield:
						# Pull the rim outside the exposed ribs, then drive it
						# back to the centreline only when the bash commits.
						piv_yaw -= 0.16 * wind
						var open := load * (1.0 - drive)
						l_arm = l_arm.lerp(Vector3(0.85, -0.64, -0.78), open)
						l_fore = l_fore.lerp(Vector3(0.52, -0.09, 0.78), open)
						hips_off.y -= 0.18 * drive * smoothstep(2.20, 2.70, rig_height)
					if archetype == Family.HEAVY_SHIELD:
						# Draw the elbow in behind the rim. Turn the belt before
						# the plate, then absorb the check on the front thigh.
						var ram := sin(PI * smoothstep(0.0, 1.38, phase))
						l_arm.x -= 0.38 * wind
						l_fore.x -= 0.36 * wind
						r_arm.z -= 0.51 * drive
						blade_up.z -= 0.59 * drive
						piv_yaw += 0.29 * wind - 0.32 * ram
						piv_off.z -= 0.19 * wind
						spine_rot.x += 0.22 * ram - 0.11 * recoil
						hips_off.y -= 0.14 * (wind + ground)
				"kick":
					# Chamber the leading knee, then present the sole, not a sword.
					kick = Vector2(0.74 * drive, 0.46 * load + 0.44 * drive) * (1.0 - release)
					# Shift over the planted foot. Ease back to the original
					# contact line before the sole reaches the standing target.
					var plant := smoothstep(0.0, 0.27, t) if preparing else wind
					piv_off.x -= 0.38 * plant
					if preparing:
						blend_speed = 21.0
					spine_rot = Vector3(0.32 * coil - 0.43 * drive, 0.52 * wind - 0.47 * drive, -0.24 * drive)
					hips_off.y = -0.07 - 0.21 * coil - 0.14 * ground
					r_arm = Vector3(-0.75, -0.31, 0.20)
					r_fore = Vector3(-0.34, 0.34 + 0.41 * wind, 0.88)
					l_arm = Vector3(0.83, -0.31 - 0.40 * drive, -0.38 + 0.84 * wind)
					l_fore = Vector3(0.39, 0.04, 0.86)
					blade_up = Vector3(-0.85, 0.41, 0.30)
				"thrust":
					# Chamber by the rear hip. Drive both hands as the leading
					# foot plants, then either run past the line or rock back.
					piv_yaw = -0.52 * wind + 0.26 * ground
					piv_off.x = -0.19 * wind + 0.09 * ground
					piv_off.z = -0.22 * wind - 0.18 * recoil
					l_leg.z += 0.57 * coil
					l_shin.z -= 0.23 * coil
					staff_aim = 0.36 + 0.64 * load
					r_arm = Vector3(-0.32, -0.73, 0.25 - 0.80 * load).lerp(Vector3(-0.06, -0.12, 1.0), drive)
					r_fore = Vector3(0.17, 0.18 - 0.16 * drive, 0.98)
					blade_up = Vector3(0.39 - 0.30 * drive, 0.05 - 0.12 * drive, 1.0)
					l_arm = Vector3(0.72, -0.49, -0.24)
					spine_rot = Vector3(0.34 * drive + 0.26 * ground, lerpf(-0.30, 0.52, drive), 0.15 * wind)
					head_rot.y -= 0.74 * piv_yaw
					hips_off.y = -0.09 - 0.22 * coil - 0.14 * ground
				"charge":
					# Carry the weapon off to the side and drive the shoulder first.
					var push := clampf(duel_spacing - 0.12 * duel_opponent_height - 0.31 * rig_height, 0.72, 1.40)
					if archetype == Family.HEAVY_SHIELD:
						# Walking the plate back is two separate transfers, not
						# a hop with both feet floating below a stationary guard.
						var recovery := clampf((elapsed - impact) / maxf(_pose_duration - impact, 0.01), 0.0, 1.0)
						var travel := _steps.rush(t if preparing else 1.0, phase, recovery, push, charge_stride_scale)
						piv_off.z = travel * (1.0 - smoothstep(0.45, 1.0, recovery))
						piv_off.x = 0.17 * wind - 0.10 * drive
						piv_yaw = 0.32 * wind - 0.47 * drive
						blend_speed = 24.0 if preparing else 40.0
					elif preparing:
						# Reserve the end of windup for landing. Otherwise the
						# joint blend leaves the feet airborne as the strike begins.
						var flight := minf(t / 0.78, 1.0)
						var hop := sin(flight * PI)
						blend_speed = lerpf(14.0, 40.0, smoothstep(0.55, 0.80, t))
						piv_off = Vector3(-0.22 * hop * charge_stride_scale, 0.42 * hop, -RETREAT_DISTANCE * charge_stride_scale * ease(flight, 0.5))
						piv_yaw -= 0.31 * hop
						# Tuck the lead knee in flight, then plant both feet for the push.
						l_leg.z += 0.76 * hop
						l_shin.z -= 0.56 * hop
						r_shin.z -= 0.28 * hop
					else:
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
					if archetype == Family.HEAVY_SHIELD:
						hips_off.y -= 0.22 * wind + 0.12 * drive
						spine_rot += Vector3(0.27 * wind, 0.46 * wind - 0.20 * drive, -0.14 * drive)
						head_rot.y -= piv_yaw * 0.67
						r_fore.y -= 0.32 * drive
						blade_up.z -= 0.70 * drive
						l_arm.z -= 0.83 * wind
						l_fore.x += 0.42 * drive
			if preparing and _committed and action != "charge":
				# Read commitment in the weight transfer, not a target on a
				# stationary opponent. Return to the authored line before release.
				match archetype:
					Family.SWORD_SHIELD:
						advance += 0.18 * coil
						l_arm.z += 0.56 * coil
						spine_rot.x += 0.19 * coil
					Family.DUAL_BLADE:
						piv_yaw -= 0.74 * coil
						hips_off.y -= 0.21 * coil
						l_fore.y += 0.68 * coil
					Family.POLEARM:
						blade_up.y -= 0.56 * coil
						spine_rot.x += 0.28 * coil
						r_arm.z -= 0.55 * coil
					Family.HEAVY_SHIELD:
						l_arm = l_arm.lerp(Vector3(0.24, -0.32, 0.86), coil)
						r_arm.z -= 0.78 * coil
			if preparing and action == "swing" and _has_shield and not _feint:
				# Open the shield-side elbow as the other hand comes up.
				# In a low view the crest of a large plate otherwise covers
				# the entire visor, especially on the long finishing draw.
				var open := smoothstep(0.03, 0.31, t) * (1.0 - smoothstep(0.62, 0.94, t))
				if archetype == Family.HEAVY_SHIELD:
					open *= 0.66
				l_arm = l_arm.lerp(Vector3(0.71, -0.74, 0.22), open)
				l_fore = l_fore.lerp(Vector3(0.24, -0.36, 0.82), open)
			if action != "charge" and duel_spacing > 0.0:
				if preparing:
					var shift := Steps.chamber(incoming_kind, archetype, _beat, _pose_dir, _pose_time, _pose_duration, inertia)
					piv_off += shift.slide(Vector3.UP)
					hips_off.y += shift.y
					spine_rot.y -= shift.x * 0.57
					head_rot.y += shift.x * 0.42
				elif action in ["swing", "thrust"]:
					# A long reach can otherwise leave the hips stationary.
					piv_off.z += 0.12 * (1.0 - smoothstep(0.0, 0.30, step)) * drive
				if action != "kick":
					_steps.strike(t, phase, preparing, step, load_step, _dir_vec(_pose_dir).x)
			if action in ["swing", "thrust"] or (action == "bash" and _has_shield):
				var line := _dir_vec(_pose_dir)
				if _left_lead:
					line.x = -line.x
				# Finish the imported draw before the player's read. Keep the
				# actual edge on its authored line throughout the parry window.
				var span := maxf(0.12, _pose_duration - EBCombatEngine.PARRY_LEAD)
				var draw := minf(1.0, _pose_time / span) if preparing else 1.0
				var recovery := maxf(0.0, (elapsed - impact) / maxf(0.01, _pose_duration - impact))
				_motion.attack(action, archetype, line, piv_yaw, draw, phase, recovery, false, guard_target.is_finite(), strike_connected)
				if preparing and _is_dual_wield:
					# Bring the newly leading knife clear of the plate before
					# the response window, including on a quick hand change.
					blend_speed = lerpf(blend_speed, 25.0, smoothstep(0.52, 0.95, draw))
		"deflected":
			# The first part of a parry is spent in the shared bind. Only
			# the time remaining after the bind belongs to the release.
			var line := _dir_vec(_pose_dir)
			var side := -line.x if _left_lead else line.x
			var recoil := smoothstep(BIND_DWELL, _pose_duration, _pose_time)
			piv_yaw = -(0.22 + side * 0.23) * recoil
			piv_off = Vector3(-0.15 * side, 0, -0.16) * recoil
			r_arm = Vector3(-0.74, -0.29 + 0.38 * recoil, 0.56)
			r_fore = Vector3(-0.26 - side * 0.46, 0.62 - 0.31 * line.y, 0.68)
			blade_up = Vector3(-0.48 - side * 0.49, 0.86, -0.22 * recoil)
			l_arm.z -= 0.82 * recoil
			spine_rot = Vector3(-0.18 - 0.22 * recoil, 0.24 - side * 0.36, 0.25 * side)
			blend_speed = 32.0
		"block", "block_hit", "intercept":
			# Brace out in front of the chest. A tucked-in guard left a fast
			# dual-blade or polearm just short of the plate at wide spacing.
			l_arm = Vector3(0.01, -0.38, 0.96)
			l_fore = Vector3(-0.53, 0.235, 0.87)
			r_arm = Vector3(-0.55, -0.38, 0.68)
			var long := smoothstep(0.92, 1.23, blade_tip.position.length())
			r_fore = Vector3(-0.25, 0.28 - 0.35 * long, 0.90)
			blade_up = Vector3(-0.45, 0.85, 0.24).lerp(Vector3(-0.72, 0.50, 0.45), long)
			if _is_player:
				# A high sword alongside a raised plate covers the attacking
				# shoulder, especially with a tower shield and a broad blade.
				# Bring the guard past the ribs; keep the edge below the eyes.
				r_arm = Vector3(-0.57, -0.65, 0.38)
				r_fore = Vector3(-0.23, -0.02, 0.94)
				blade_up = Vector3(-0.77, -0.46, 0.28).lerp(Vector3(-0.85, -0.28, -0.31), long)
				l_arm.y -= 0.10 * smoothstep(0.62, 0.87, shield_height())
			spine_rot = Vector3(0.23, 0.36, 0.0)
			hips_off = Vector3(0, -0.12, -0.08)
			blend_speed = 46.0 if _pose == "intercept" else 24.0
			if _pose == "block_hit":
				var k := smoothstep(0.0, 0.23, t) * (1.0 - smoothstep(0.30, 1.0, t))
				var line := _dir_vec(_pose_dir)
				var plate := plate_size()
				var drive := k * (0.55 + 0.45 * _hit_strength) * (1.0 - 0.22 * plate)
				var flex := sin(t * TAU * (2.85 - 0.84 * plate)) * exp(-t * 3.5) * (0.46 + _hit_strength * 0.54)
				spine_rot += Vector3(-0.21 - 0.23 * _hit_strength, 0.08 + 0.21 * line.x, -0.17 * line.x) * drive
				piv_off = Vector3(0.08 * line.x, 0, -(0.12 + 0.14 * _hit_strength)) * drive
				piv_yaw = 0.24 * line.x * drive
				hips_off.y -= (0.09 + 0.12 * maxf(0.0, -line.y)) * drive
				l_arm.x += 0.17 * line.x * drive
				l_fore.y += 0.21 * line.y * drive + 0.26 * flex
				l_fore.z -= 0.24 * drive
				head_rot.x -= 0.22 * drive
				r_leg.z -= 0.23 * drive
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
			if _pose == "clash":
				# Push both bodies AND their shared bind along the same axis.
				# Without taps the opponent gradually forces the player back.
				_bind_pressure = move_toward(_bind_pressure, _bind_goal, delta * 2.2)
				var drive := (_bind_pressure - 0.36 * t) * (1.0 if _is_player else -1.0)
				_bind_travel = drive * minf(0.32, 0.16 * duel_spacing)
				piv_off.z += _bind_travel
				spine_rot.x += 0.30 * drive
				hips_off.y -= 0.07 * drive
				l_leg.z += 0.21 * drive
			blend_speed = 44.0 if _pose_time < BIND_DWELL else 30.0
		"hit_react":
			var k := (0.35 + 0.65 * smoothstep(0.0, 0.27, t)) * (1.0 - smoothstep(0.32, 1.0, t))
			var recoil := k * (0.72 + _hit_strength * 0.56) * (1.0 - (0.0 if _is_player else inertia * 0.38))
			var line := _dir_vec(_pose_dir)
			spine_rot = Vector3(-0.33 - 0.16 * line.y, 0.40 * line.x, -0.21 * line.x) * recoil
			head_rot = Vector3(-0.39, 0.30 * line.x, -0.15 * line.x) * recoil
			r_arm = Vector3(-0.72, -0.25, 0.55)
			l_arm = Vector3(0.72, -0.25, 0.55)
			if not _is_player and _has_shield:
				l_arm = Vector3(0.92, -0.57, -0.43)
				l_fore = Vector3(0.81, -0.58, 0.05)
			piv_off = Vector3(0.06 * line.x, 0, -0.24) * recoil
			hips_off.y -= 0.08 * maxf(0, -line.y) * recoil
			if _is_player:
				# Absorb a chop in the knees; let a crossing cut turn the
				# shield and shoulder before the rear leg catches the body.
				var catch := sin(PI * smoothstep(0.14, 0.92, t)) * (0.47 + 0.53 * _hit_strength)
				var drop := maxf(0.0, -line.y)
				spine_rot.x += 0.59 * drop * recoil + 0.32 * catch
				spine_rot.z -= 0.20 * line.x * recoil
				piv_yaw = line.x * (0.34 * recoil + 0.16 * catch)
				piv_off.x += 0.16 * line.x * catch
				hips_off.y -= (0.15 + 0.17 * drop) * catch
				r_leg.z -= 0.30 * catch
				r_shin.z -= 0.56 * catch
				l_arm.y -= 0.49 * drop * catch
				r_fore.y += 0.55 * line.y * recoil - 0.48 * catch
				blade_up = blade_up.lerp(Vector3(-0.89, -0.38, -0.35), catch)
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
		"death", "struck", "staggered", "phase_retreat", "phase_roar":
			if state == "death":
				var progress := _finish.phase(_pose_time) if _finish else t
				_regroup.fall(progress, _finish, archetype, rig_height, inertia)
				if _finish and _finish.opponent:
					long_roll = LastStand.apply(_regroup, _finish, progress, rig_height)
					if _finish.physical() and _finish.opponent.reply == Finish.Role.Reply.BIND:
						_last_weight = _finish.lock_weight(progress)
						_last_point = to_local(clash_contact())
				piv_pitch = _regroup.pitch
			elif state == "struck":
				_regroup.struck(_cut_axis, _hit_strength, inertia, t, archetype, _pressure)
			elif _pose == "staggered":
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
			blend_speed = 35.0 if state == "struck" else 14.0
			if state == "death":
				blend_speed = 19.0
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
			var attack := _edge_time() / STAB_CONTACT
			_motion.attack(_pose, archetype, Vector2.UP, piv_yaw, minf(1.0, attack / 0.41),
				maxf(0.0, (attack - 0.41) / 0.59), maxf(0, (_edge_time() - STAB_CONTACT) / (_pose_duration - STAB_CONTACT)), true, false)
			blend_speed = 42.0 if _stab_point.is_finite() else 20.0
		"collapse":
			# Recoil, drop onto the rear knee and catch the fall with the
			# shield. Both weapons remain in their existing hand sockets.
			var recoil := sin(PI * smoothstep(0.0, 0.43, t))
			var drop := smoothstep(0.16, 0.61, t)
			var sink := smoothstep(0.47, 0.92, t)
			var side := _dir_vec(_pose_dir).x
			piv_off.z = -0.26 * recoil - 0.22 * drop
			piv_yaw = side * (0.38 * recoil + 0.18 * drop)
			hips_off.y = -0.04 - 0.51 * drop - 0.09 * sink
			spine_rot = Vector3(-0.46 * recoil + 0.83 * sink, 0.25, -0.36 * drop)
			head_rot = Vector3(-0.38 * recoil + 0.43 * sink, 0, 0.10 * sink)
			r_arm = Vector3(-0.59 - 0.37 * recoil, -0.83, 0.10)
			r_fore = Vector3(-0.44, 0.39 * recoil - 0.52 * drop, 0.84)
			blade_up = Vector3(-0.72, 0.84 - 0.95 * drop, 0.76)
			l_arm = Vector3(0.49, -0.61, 0.76)
			l_fore = Vector3(0.16, -0.46 * drop, 0.89)
			l_leg.z += 0.32 * drop
			l_shin.z += 0.32 * drop
			r_leg.z -= 0.37 * drop
			r_shin.z -= 0.37 * drop
			blend_speed = 23.0
	if _gait.active:
		var w := _gait.weight
		piv_off = piv_off.lerp(_gait.hips.slide(Vector3.UP), w)
		piv_yaw = lerpf(piv_yaw, _gait.yaw, w)
		hips_off.y = lerpf(hips_off.y, _gait.hips.y, w)
		spine_rot = spine_rot.lerp(_gait.spine, w)
		head_rot = head_rot.lerp(_gait.head, w)
		r_arm = r_arm.lerp(_gait.arm, w)
		r_fore = r_fore.lerp(_gait.fore, w)
		l_arm = l_arm.lerp(_gait.shield, w)
		l_fore = l_fore.lerp(_gait.shield_fore, w)
		blade_up = blade_up.lerp(_gait.blade, w)
		blend_speed = 23.0
	elif _pose in ["block", "block_hit", "intercept", "hit_react", "dodge_l", "dodge_r"]:
		var side := _cut_axis.x if not _cut_axis.is_zero_approx() else _dir_vec(_pose_dir).x
		_motion.react(_pose, t, _pose_time, _pose_duration, piv_yaw, side)
	if _motion.weight > 0.0:
		# Retarget before the school, two-hand and contact constraints. In
		# particular, mirror a left lead only AFTER solving the source arc.
		var w := _motion.weight
		piv_off += _motion.shift.slide(Vector3.UP) * w
		hips_off.y += _motion.shift.y * w
		piv_yaw += _motion.turn * w
		spine_rot += _motion.spine * w
		head_rot -= (_motion.spine + Vector3.UP * _motion.turn) * (0.62 * w)
		var flip := Vector3(-1, 1, 1) if _left_lead else Vector3.ONE
		var lead := _left_chain if _left_lead else _right_chain
		var spare := _right_chain if _left_lead else _left_chain
		var elbow := lead.tracked_forearm(_motion.arm * flip, _motion.fore * flip,
			_motion.grip * flip, _left_frame if _left_lead else _right_frame)
		var offhand := spare.tracked_forearm(_motion.other * flip, _motion.other_fore * flip,
			_motion.other_grip * flip, _right_frame if _left_lead else _left_frame)
		r_arm = r_arm.normalized().lerp(_motion.arm, w)
		r_fore = r_fore.normalized().lerp(elbow * flip, w)
		blade_up = blade_up.normalized().lerp(_motion.blade, _motion.edge_weight)
		var cover := w * (0.62 if _has_shield and _pose in ["windup", "swing", "jump_finisher"] else 1.0)
		l_arm = l_arm.normalized().lerp(_motion.other, cover)
		l_fore = l_fore.normalized().lerp(offhand * flip, cover)
	if _form and not _is_player and duel_opponent_height > 0.0:
		# A sword school owns the playable guard, not the greeting.
		# Otherwise its ready pose erases every salute after half time.
		var amount := smoothstep(0.845, 0.985, t) if entrance else _form.blend(state, t, _beat)
		if amount > 0.0:
			r_arm = r_arm.lerp(_form.sword_arm, amount)
			r_fore = r_fore.lerp(_form.sword_fore, amount)
			l_arm = l_arm.lerp(_form.guard_arm, amount)
			l_fore = l_fore.lerp(_form.guard_fore, amount)
			blade_up = blade_up.lerp(_form.edge, amount)
			spine_rot = spine_rot.lerp(_form.spine, amount)
			head_rot.y = lerpf(head_rot.y, -_form.turn - _form.spine.y * 0.62, amount)
			hips_off.y = lerpf(hips_off.y, _form.hips, amount)
			piv_yaw = lerpf(piv_yaw, _form.turn, amount)
			# Move thigh and shin together to widen the base. A thigh-only
			# target means "lift this boot" to the step and kick solver.
			var shift := _form.lead * 0.31 * amount
			l_leg.z += shift
			l_shin.z += shift
			r_leg.z -= shift
			r_shin.z -= shift
			# With a light, cross-body guard it must clear the new cutting
			# plane before the parry window, even during the final phase.
			blend_speed = maxf(blend_speed, 23.0)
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
		piv_yaw = -piv_yaw
		spine_rot *= Vector3(1, -1, -1)
		head_rot *= Vector3(1, -1, -1)
	if _transfer and _heaving and not preparing:
		# Save the actual outgoing stance, including a checked swing.
		# A reversal must start where the two palms finished, not at a
		# generic midpoint or the default low guard.
		_titan.carry_into(_transfer)
	elif _transfer:
		# Carry across the phase boundary; release the bridge before the
		# timing-critical part of the next tell, even on a hasted return.
		var mix := smoothstep(0.24, 0.94, 1.0 - (_pose_duration - _pose_time) / _tail)
		if preparing:
			mix = 1.0 - smoothstep(0.0, minf(0.43, 1.0 - 0.16 / _pose_duration), t)
		if mix > 0.0:
			r_arm = r_arm.lerp(_transfer.arm, mix)
			r_fore = r_fore.lerp(_transfer.fore, mix)
			l_arm = l_arm.lerp(_transfer.other, mix)
			l_fore = l_fore.lerp(_transfer.other_fore, mix)
			blade_up = blade_up.lerp(_transfer.blade, mix)
			spine_rot = spine_rot.lerp(_transfer.spine, mix)
			head_rot = head_rot.lerp(_transfer.head, mix)
			hips_off.y = lerpf(hips_off.y, _transfer.crouch, mix)
			piv_off = piv_off.lerp(_transfer.offset, mix)
			piv_yaw = lerpf(piv_yaw, _transfer.yaw, mix)
			staff_aim = lerpf(staff_aim, _transfer.staff, mix)

	if _pose in ["hit_react", "block_hit"] and duel_spacing > 0.0:
		var flank := _cut_axis.x if not _cut_axis.is_zero_approx() else _dir_vec(_pose_dir).x
		_steps.recoil(t, flank, _hit_strength, _pose == "block_hit")
	elif _pose == "idle" and duel_spacing > 0.0 and not armory_stance:
		if guard_depth > 0.0:
			piv_off.z = guard_depth
		var shift := _steps.measure(_pose_time, _is_player, guard_depth, incoming_draw if _is_player else 0.0, inertia)
		if _is_player and incoming_kind == EBTypes.AttackKind.KICK:
			# Rock onto the rear leg before the incoming knee comes up;
			# return to the strike line unless an actual dodge takes over.
			var yield_step := smoothstep(0.0, 0.18, incoming_draw) * (1.0 - smoothstep(0.49, 0.95, incoming_draw))
			shift.z -= 0.21 * yield_step
		piv_off += shift.slide(Vector3.UP)
		hips_off.y += shift.y
		spine_rot.x += shift.z * 0.43
		head_rot.x -= shift.z * 0.34
		r_arm.z += shift.z * 0.65
		l_fore.y += shift.z * 0.36

	# Respiration layers over the guard, including the four authored sword
	# schools. No breathing offset is applied to an aimed or bound edge.
	var breath := 0.0
	match _pose:
		"idle": breath = 1.0 - 0.62 * incoming_draw
		"ready", "walk", "run", "channel", "phase_kneel": breath = 0.48
		"block", "staggered": breath = 0.27
	if breath > 0.0:
		var chest := _breath.chest * breath
		var lift := _breath.shoulder * breath
		var sway := _breath.transfer * breath
		var wrist := _breath.wrist * breath
		var point := _breath.point * breath
		hips_off.y += 0.011 * chest
		spine_rot += Vector3(-0.044 * chest, 0.041 * sway, 0.020 * lift)
		head_rot += Vector3(0.031 * lift, -0.030 * sway, -0.014 * wrist)
		r_arm += Vector3(-0.021 * lift, 0.042 * lift, 0.033 * chest)
		l_arm += Vector3(0.022 * chest, 0.047 * wrist, -0.029 * sway)
		r_fore += Vector3(0.021 * sway, 0.049 * wrist, -0.016 * lift)
		l_fore += Vector3(-0.023 * sway, 0.043 * lift, 0.020 * chest)
		blade_up += Vector3(0.041 * point + 0.016 * sway, 0.054 * point, -0.034 * wrist)

	# A short, local response riding the main recoil. At a knee the hips
	# buckle first; at an arm only that shoulder loses the line of guard.
	if _jolt_power > 0.0:
		_jolt_age += delta
		var impulse := _jolt_power * (1.0 - smoothstep(0.025, 0.192, _jolt_age))
		var catch := _jolt_power * sin(PI * smoothstep(0.02, 0.30, _jolt_age))
		var side := 1.0 if hit_zone in [Zone.LEFT_ARM, Zone.LEFT_LEG] else -1.0
		match hit_zone:
			Zone.HEAD:
				var twist := _dir_vec(_pose_dir).x
				head_rot += Vector3(-0.69 * impulse + 0.42 * catch, 0.45 * twist * impulse, -0.26 * twist * impulse)
				spine_rot.x -= 0.23 * impulse
				hips_off.y -= 0.08 * catch
			Zone.LEFT_ARM, Zone.RIGHT_ARM:
				spine_rot.y += 0.38 * side * impulse
				piv_yaw += 0.32 * side * catch
				if side > 0.0:
					l_arm += Vector3(0.24, -0.72, -0.88) * impulse
					l_fore.y -= 0.74 * catch
				else:
					r_arm += Vector3(-0.24, -0.72, -0.88) * impulse
					r_fore.y -= 0.74 * catch
					blade_up.y -= 0.80 * catch
			Zone.RIBS:
				spine_rot.x += 0.79 * impulse + 0.28 * catch
				head_rot.x += 0.32 * catch
				hips_off.y -= 0.16 * impulse
				l_arm.x -= 0.49 * catch
				r_arm.x += 0.36 * catch
			Zone.LEFT_LEG, Zone.RIGHT_LEG:
				hips_off.y -= 0.26 * impulse + 0.14 * catch
				piv_off.x -= side * 0.16 * catch
				spine_rot.z += 0.27 * side * catch
				if side > 0.0:
					l_leg.z += 0.47 * impulse
					l_shin.z -= 0.48 * catch
				else:
					r_leg.z += 0.47 * impulse
					r_shin.z -= 0.48 * catch
			_:
				spine_rot.x -= 0.18 * impulse
				piv_off.z -= 0.13 * catch
		if _jolt_age >= 0.30:
			_jolt_power = 0.0
	# A fast return can land before the previous recoil has unwound. Let
	# the upper body change direction first, then the arms and planted leg.
	var at_contact := _pose == "hit_react" and _jolt_power > 0.0 and _pose_time == 0.0
	var k_dt := 0.14 if at_contact else clampf(delta * blend_speed, 0.0, 1.0)
	var start := _pose == "ready" and _pose_time == 0.0
	if start:
		k_dt = 1.0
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
	if at_contact:
		# The neck can turn immediately, but straightening the whole back
		# during the hold pulled the skull away from the edge by a head width.
		var roll := lerpf(_cur_spine_rot.z, spine_rot.z, 0.72)
		_cur_spine_rot = _cur_spine_rot.lerp(spine_rot, 0.22 if hit_zone == Zone.HEAD else 0.43)
		_cur_spine_rot.z = roll
	else:
		_cur_spine_rot = _cur_spine_rot.lerp(spine_rot, k_dt)
	_cur_head_rot = _cur_head_rot.lerp(head_rot, 0.52 if at_contact else k_dt)
	_cur_hips_offset = _cur_hips_offset.lerp(hips_off, k_dt)
	_cur_blade_up = _cur_blade_up.lerp(blade_up.normalized(), k_dt).normalized()
	_cur_pivot_offset = _cur_pivot_offset.lerp(piv_off, k_dt)
	_cur_pivot_yaw = lerp_angle(_cur_pivot_yaw, piv_yaw, k_dt)
	_cur_pivot_pitch = lerpf(_cur_pivot_pitch, piv_pitch, k_dt)
	if _gait.active:
		_cur_hips_offset.y = minf(_cur_hips_offset.y, _gait.ground_height(_cur_pivot_offset, _cur_pivot_yaw))
	elif _pose == "swing" and _is_player and not _steps.active:
		# A standing cut has no chase step. Flex the knee under the
		# rotating hip instead of lifting the rear boot at full extension.
		var ceiling := _gait.right.ceiling(_cur_pivot_offset, _cur_pivot_yaw, true)
		_cur_hips_offset.y = minf(_cur_hips_offset.y, ceiling)
	_body_twist = lerpf(_body_twist, long_roll, k_dt)

	_apply_skeleton_pose(1.0 if start else delta)
	_sync_equipment_sockets()
	_update_telegraph_vfx(delta)
	if _is_player and _gait.heel != 0 and duel_spacing <= 0.0:
		foot_planted.emit(_gait.heel > 0)
	elif _is_player and _pose == "jump_finisher":
		# No timer survives a cancelled jump, pause, or crossing into an insert.
		var at := _player_pose.touchdown * _pose_duration
		if previous_time < at and _pose_time >= at:
			landed.emit(_combo_kind)
	elif _is_player and _pose == "swing" and _counter_target.is_finite():
		var plant := contact_delay(false) - 0.05 * _pose_duration
		if previous_time < plant and _pose_time >= plant:
			stepped.emit(inertia)

func _apply_pose_immediate() -> void:
	if not is_inside_tree():
		return
	_apply_skeleton_pose()
	_sync_equipment_sockets()

func _apply_skeleton_pose(dt: float = 1.0) -> void:
	if _model_pivot == null:
		return
	var prior_body := _model_pivot.quaternion
	_model_pivot.position = _cur_pivot_offset + Vector3(0, _cur_hips_offset.y, 0)
	_model_pivot.rotation = Vector3(_cur_pivot_pitch, _cur_pivot_yaw, 0.0)
	if absf(_body_twist) > 0.0001:
		_model_pivot.rotate_object_local(Vector3.UP, _body_twist)
	if _skel == null:
		return
	# The hand speed limit applies to the sword the player sees. Re-express
	# the previous palms in the new hip frame before solving either arm.
	# Otherwise a sharp pivot is added a second time on top of wrist speed.
	var transport := Basis(_model_pivot.quaternion.inverse() * prior_body)
	_right_frame = (transport * _right_frame).orthonormalized()
	_left_frame = (transport * _left_frame).orthonormalized()
	var staff := archetype == Family.POLEARM and not _has_shield
	var carry := staff and dt == 0.0 and _pose == "hit_react"
	if not carry:
		_skel.reset_bone_poses()

	_rotate_bone_delta("Spine02", _cur_spine_rot * 0.35)
	_rotate_bone_delta("Spine01", _cur_spine_rot * 0.35)
	_rotate_bone_delta("Spine", _cur_spine_rot * 0.30)
	_rotate_bone_delta("Head", _cur_head_rot)
	if _motion.weight > 0.0 or _gait.active or _heaving:
		var move := _motion.weight if not _gait.active else _gait.weight * 0.44
		if _heaving:
			move = _titan.shoulder
		_follow_shoulder("Right", _cur_r_arm, _cur_r_fore, move)
		_follow_shoulder("Left", _cur_l_arm, _cur_l_fore, move)
	if _support:
		_support.align(self)
	if not _helm_key.is_empty():
		# Closed external helmets replace the embedded head/plume. The original
		# rest scale is restored by reset_bone_poses when the helmet is removed.
		_skel.set_bone_pose_scale(_bones["Head"], Vector3.ONE * 0.16)

	var binding := binding_blades()
	# A parry close to the chest needs time to fold the elbow. Arrive
	# with the heavy edge instead of waiting there for half the stroke.
	var catch_time := SWEEP_BIND * 0.91 if _pose == "parry" and duel_opponent_height >= 3.0 else 0.045
	var weight := smoothstep(0.0, catch_time, _pose_time) if binding else 0.0
	var contact := _bind_point() if binding else Vector3.ZERO
	var shield_check := _last_weight > 0.0 and _is_player and _finish.opponent.reply == Finish.Role.Reply.BARGE
	if _last_weight > 0.0:
		contact = _model_pivot.transform.affine_inverse() * _last_point
		if not shield_check:
			weight = _last_weight
	elif entrance and not _is_player and archetype != Family.POLEARM:
		var t := _pose_time / _pose_duration
		weight = Arrival.floor_weight(entrance, t)
		if weight > 0:
			var u := Arrival.sign_time(t, t > 0.5)
			var scrape := (entrance.taunt if t > 0.5 else entrance.greeting) == Finish.Role.Sign.SCRAPE
			var travel := smoothstep(0.25, 0.77, u) if scrape else 0.54
			var mark := Vector3(-0.28, 0.031, -0.19 + 0.55 * travel) * rig_height
			contact = _model_pivot.transform.affine_inverse() * mark
	elif _pose == "exec_stab" and _stab_point.is_finite():
		weight = smoothstep(0.0, STAB_CONTACT * 0.8, _pose_time) * (1.0 - smoothstep(0.14, 0.28, _edge_time()))
		contact = _model_pivot.transform.affine_inverse() * _stab_point
	elif _pose == "phase_roar" and _regroup.floor_weight > 0.0:
		# Anchor the head beside the front foot, independent of the turning
		# torso. This is a show of force, well short of the player.
		weight = _regroup.floor_weight
		var floor_hit := Vector3(-0.20, 0.047, 0.37) * rig_height
		contact = _model_pivot.transform.affine_inverse() * floor_hit
	elif _heaving and not _titan.punching:
		weight = _titan.contact_weight
		contact = _model_pivot.transform.affine_inverse() * _titan.target
	elif duel_spacing > 0.0 and _pose in ["swing", "jump_finisher", "thrust"]:
		var impact := contact_delay(_pose == "jump_finisher") if _is_player else _impact_time()
		var fraction := _edge_time() / impact
		if guard_target.is_finite():
			weight = smoothstep(0.08, 0.78, fraction) * (1.0 - smoothstep(1.35, 2.2, fraction))
			contact = _model_pivot.to_local(guard_target)
		elif duel_opponent_height > 0.0:
			# All unguarded blows pass through the standing line; a successful
			# dodge must actually clear it. A cut travels across this line
			# and a thrust stays on a single point.
			var line := _dir_vec(_pose_dir)
			var height := duel_opponent_height * 0.68
			var travel := clampf((fraction - 1.0) * 0.86, -0.50, 0.65)
			weight = smoothstep(0.08, 0.91, fraction) * (1.0 - smoothstep(1.18, 1.82, fraction))
			if _pose == "thrust":
				line = Vector2.ZERO
			else:
				height = clampf(duel_opponent_height * 0.58, 1.14, 1.82) if _is_player else 0.80 * duel_opponent_height
				var distance := fraction - (1.15 if _is_player and not _counter_target.is_finite() else 1.0)
				# Preserve the full backswing even on a short blade. A narrow
				# start against a low shoulder reads as an uppercut from above.
				if _counter_target.is_finite() and distance < 0.0:
					distance *= 1.0 - distance
				travel = (0.0 if _is_player else 0.16) + clampf(distance * (0.70 + 3.6 * absf(distance)), -0.95, 0.95)
				weight = smoothstep(0.26, 0.92, fraction) * (1.0 - smoothstep(1.20, 1.66, fraction))
			var center := _counter_target if _counter_target.is_finite() else Vector3(0.0, height, duel_spacing - duel_opponent_height * 0.12)
			if _standing_target.is_finite():
				center = _standing_target
				if _pose == "swing":
					travel -= 0.16
			var target := center + Vector3(line.x, line.y, 0.0) * travel
			contact = _model_pivot.transform.affine_inverse() * target
	var turn_dt := dt * 1.65 if weight > 0 and (_pose_time < 0.18 or _last_weight > 0.0) else dt
	if carry:
		# The blade has just landed but the clock is still held. Preserve
		# the arm triangle in chest space; a zero-time IK iteration can
		# pick the other elbow branch before recoil has even begun.
		_right_frame = _right_chain.carried_frame(self)
		_left_frame = _left_chain.carried_frame(self)
	elif staff:
		_right_chain.prepare_staff(transport, dt)
		_left_chain.prepare_staff(transport, dt)
		_pose_polearm(dt * 1.92 if binding else turn_dt, contact, weight, binding)
		_right_chain.finish_staff(self, _right_frame, transport, dt)
		_left_chain.finish_staff(self, _left_frame, transport, dt)
	else:
		_aim_bone_dir("RightArm", _cur_r_arm)
		_aim_bone_dir("RightForeArm", _cur_r_fore)
		_aim_bone_dir("LeftArm", _cur_l_arm)
		_aim_bone_dir("LeftForeArm", _cur_l_fore)
		if entrance and not _is_player and _has_shield:
			var tap := Arrival.rim_weight(entrance, _pose_time / _pose_duration)
			if tap > 0.0:
				# Use the actual moving plate rather than a fixed point in
				# space. Strike on the near half, slightly above the boss.
				weight = tap
				var rim := Vector3(-0.25 * shield_height(), 0.18 * shield_height(), _shield_depth())
				contact = _body_joint("LeftHand") + _left_frame * (_grip_offset_l + rim / _body_scale)
		var hand := "Left" if _left_lead else "Right"
		var prior := _left_frame if _left_lead else _right_frame
		var reach := _cur_l_fore if _left_lead else _cur_r_fore
		var grip := _grip_offset_l if _left_lead else _grip_offset_r
		var axis := _cur_blade_up
		if weight > 0 and not _heaving:
			if not binding:
				_meet_guard(contact, weight)
			reach = _body_joint(hand + "ForeArm").direction_to(_body_joint(hand + "Hand"))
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
		if weight > 0 and not _heaving:
			aimed = _align_bind(prior, aimed, turn_dt, contact, weight)
		if _left_lead:
			_left_frame = aimed
		else:
			_right_frame = aimed
		if _is_dual_wield:
			var spare := Vector3(0.52, 0.76, 0.37)
			if _pose in ["windup", "swing"]:
				spare = Vector3(0.75, -0.20 + _cur_l_fore.y * 0.30, 0.68)
				spare = spare.lerp(_motion.other_blade, _motion.edge_weight)
			elif _pose == "idle":
				spare += Vector3(0.039 * _breath.transfer, 0.049 * _breath.wrist, -0.041 * _breath.point)
			elif entrance:
				spare = Arrival.second_edge(entrance, _pose_time / _pose_duration, _cur_blade_up)
			elif _pose in ["phase_retreat", "ready"]:
				spare = _cur_blade_up * Vector3(-1, 1, 1)
			if _left_lead:
				_right_frame = _hand_frame(_cur_r_fore, spare * Vector3(-1, 1, 1), _right_frame, dt)
			else:
				_left_frame = _hand_frame(_cur_l_fore, spare, _left_frame, dt)
		elif _has_shield:
			var forward := Vector3(0.46, 0.05, 0.89)
			if shield_check or _pose in ["block", "block_hit", "intercept", "bash", "collapse", "super_cast"] \
					or (archetype == Family.HEAVY_SHIELD and _pose == "charge"):
				forward = Vector3(0.06, 0.04, 1.0)
			elif _pose == "staggered":
				forward = Vector3(0.86, -0.08, 0.50)
			elif _pose == "windup" and incoming_kind == EBTypes.AttackKind.BASH:
				forward = Vector3(0.88, -0.10, 0.45)
			elif _pose == "reforge":
				forward = Vector3(-0.19, -0.14, 1.0)
			var normal := (forward + _cur_l_fore * 0.35).normalized()
			_left_frame = _left_frame.slerp(Basis.looking_at(-normal, Vector3.UP), minf(1.0, dt * 24.0))
			if _pose == "collapse":
				_plant_shield()
		else:
			var offhand_axis := _cur_blade_up if _is_player else Vector3.UP
			_left_frame = _hand_frame(_cur_l_fore, offhand_axis, _left_frame, dt)
		if not _heaving and _pose in ["bash", "charge", "super_cast"] and duel_spacing > 0.0 and duel_opponent_height > 0.0:
			_drive_offhand()
		if shield_check:
			var meet := contact - _left_frame * (_grip_offset_l + Vector3.BACK * _shield_depth() / _body_scale)
			_reach("LeftArm", "LeftForeArm", "LeftHand", _body_joint("LeftHand").lerp(meet, _last_weight), Vector3(0.72, -1, -0.26))
		if _support:
			_right_frame = _support.hand(self, "Right", _right_frame)
			_left_frame = _support.hand(self, "Left", _left_frame)
		# These frames describe the weapon's intent. The shoulder, elbow
		# and fist share the correction, even on a dual-wield handoff.
		var left_target := contact
		var left_lock := weight if _left_lead else 0.0
		if _heaving and _titan.punching:
			left_target = _model_pivot.transform.affine_inverse() * _titan.target
			left_lock = _titan.contact_weight
		elif _has_shield:
			var face := _grip_offset_l + Vector3.BACK * _shield_depth() / _body_scale
			left_target = _body_joint("LeftHand") + _left_frame * face
			if _pose == "collapse":
				left_target = _body_joint("LeftHand") + _left_frame * _grip_offset_l
			if _pose in ["block", "intercept", "collapse"]:
				left_lock = 1.0
			elif _pose == "super_cast":
				left_lock = PlayerPose.shield_drive(_pose_time / _pose_duration)
			elif _pose in ["bash", "charge"]:
				var phase := _pose_time / _impact_time()
				left_lock = smoothstep(0.18, 0.88, phase) * (1.0 - smoothstep(1.25, 1.94, phase))
			elif shield_check:
				left_lock = _last_weight
		_right_chain.solve(self, _right_frame, transport, dt, contact, 0.0 if _left_lead else weight, false)
		_left_chain.solve(self, _left_frame, transport, dt, left_target, left_lock, _has_shield)
	_pose_leg("Right", _cur_r_leg, _cur_r_shin)
	_pose_leg("Left", _cur_l_leg, _cur_l_shin, _cur_kick)

func _plant_shield() -> void:
	# Solve down to the rim of the equipped plate, not a fixed hand height.
	var shoulder := _body_joint("LeftArm")
	var height := (shield_height() * 0.50 + 0.012 - _model_pivot.position.y) / _body_scale
	var down := height - (_left_frame * _grip_offset_l).y - shoulder.y
	var reach := _arm_length("Left")
	# A small buckler on a high shoulder can still hang in the air with
	# the elbow straight. Settle the hips the missing distance, not the grip.
	var settle := smoothstep(0.54, 0.93, _pose_time / _pose_duration)
	var dip := clampf(-down - reach * 0.94, 0.0, 0.15 / _body_scale) * settle
	_model_pivot.position.y -= dip * _body_scale
	down += dip
	var forward := sqrt(maxf(0.0, reach * reach - down * down))
	var target := shoulder + Vector3(0.29 * forward, down, 0.91 * forward)
	var pressure := smoothstep(0.23, 0.64, _pose_time / _pose_duration)
	_reach("LeftArm", "LeftForeArm", "LeftHand", _body_joint("LeftHand").lerp(target, pressure), Vector3(0.75, -0.35, -0.50))

func _drive_offhand() -> void:
	var t := _pose_time / _impact_time()
	var drive := smoothstep(0.18, 0.88, t) * (1.0 - smoothstep(1.25, 1.94, t))
	if _pose == "super_cast":
		drive = PlayerPose.shield_drive(_pose_time / _pose_duration)
	if drive <= 0.0:
		return
	var target := Vector3(0.07, duel_opponent_height * 0.75, duel_spacing - duel_opponent_height * 0.10)
	target = _model_pivot.transform.affine_inverse() * target
	if _pose == "super_cast":
		target = _model_pivot.to_local(burst_target())
	elif _pose == "charge" and guard_target.is_finite():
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

func _follow_shoulder(side: String, upper: Vector3, lower: Vector3, amount: float) -> void:
	# Let the clavicle slide forward with the reaching elbow and raise the
	# shoulder beneath a high hand. Never translate an individual joint.
	var bone := side + "Shoulder"
	if not _bones.has(bone):
		return
	var rest := _body_joint(bone).direction_to(_body_joint(side + "Arm"))
	var shrug := (upper.y + 0.61) * 0.29 + lower.y * 0.17
	var reach := upper.z * 0.33 + lower.z * 0.10
	_aim_bone_dir(bone, rest + Vector3(0.0, shrug, reach) * amount)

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
	# Keep sub-degree corrections: a 0.8° dead zone at the shoulder
	# can separate a closed fist from a shared shaft by several mm.
	if a.is_zero_approx() or b.is_zero_approx():
		return Quaternion.IDENTITY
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

func _body_joint(name: String) -> Vector3:
	return _skeleton_to_body * _skel.get_bone_global_pose(_bones[name]).origin

# Both participants derive the same world contact from their opposing +Z axes.
func _bind_point() -> Vector3:
	var height := clampf((rig_height + duel_opponent_height) * 0.407, 1.48, 1.66)
	var travel := _bind_travel
	if _pose in ["parry", "deflected"]:
		# Catch the edge of a giant's sweep closer to the defender.
		# The midpoint would put the elbow behind the giant's shoulder.
		var high := smoothstep(2.88, 3.10, maxf(rig_height, duel_opponent_height))
		travel += (-0.46 if _is_player else 0.46) * high
	return _model_pivot.transform.affine_inverse() * Vector3(0, height, duel_spacing * 0.5 + travel)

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
	var half_span := 0.5 * WeaponProfile.STAFF_HAND_SPAN * _weapon_length / _body_scale
	var right := _body_joint("RightArm")
	var left := _body_joint("LeftArm")
	var r_limit := _arm_length("Right")
	var l_limit := _arm_length("Left")
	# Draw the rear palm back beside the hip rather than into the torso.
	# The negative part of the arm's travel is the backswing of a thrust.
	var reach := lerpf(0.91, 0.57 + 0.39 * _cur_r_arm.z, _cur_staff_aim)
	var lateral := _cur_r_arm.x * 0.12 - (0.34 - 0.17 * _cur_r_arm.z) * _cur_staff_aim
	var offset := Vector3(lateral, _cur_r_arm.y * 0.5 - 0.13 * _cur_staff_aim, reach)
	if _pose == "death":
		# As the back meets the ground, rest the shaft across the hips
		# instead of keeping both arms extended in the standing guard.
		offset = offset.lerp(Vector3(0.0, -0.68, 0.12), smoothstep(0.2, 1.4, -_cur_pivot_pitch))
	if guard_target.is_finite() and not binding and weight > 0:
		offset = offset.lerp(Vector3(-0.43, -0.31, 0.37), weight)
	if _motion.weight > 0.0 and _pose in ["windup", "swing", "thrust"]:
		# Only one shaft: the two source hand slots steer its centre.
		# The coupled solve below still owns the fitted span and both palms.
		var midpoint := (_motion.grip + _motion.other_grip) * 0.50
		offset = offset.lerp(midpoint, _motion.weight * (1.0 - weight) * 0.64)
	var center := right.lerp(left, 0.5) + offset * minf(r_limit, l_limit)
	var drawing := _pose in ["windup", "hit_react", "block_hit"] and _pose_time < 0.18
	var returning := _pose in ["swing", "thrust"] and _pose_time > _impact_time()
	if (drawing or returning) and dt < 0.1 and weight < 0.6:
		# A long haft unwinds around its rear palm. Carry its midpoint and
		# direction through a reversal (also when the bearer is struck),
		# then ease off before the next contact.
		var held := _model_pivot.transform.affine_inverse() * socket_weapon_r.position
		var previous := held + _right_frame.y * half_span
		var pace := 1.0 - smoothstep(0.0, 0.6, weight)
		if drawing:
			pace *= 1.0 - smoothstep(0.065, 0.18, _pose_time)
		var shift := (center - previous).limit_length(dt * 5.6 / _body_scale)
		center = center.lerp(previous + shift, pace)
		axis = axis.lerp(ArmChain._limit(_right_frame.y, axis.normalized(), dt * 12.0), pace).normalized()
	if entrance and not _is_player and entrance.opening == Finish.Role.Call.PLANT:
		# Plant the butt at a fixed spot beside the boot, then lift the
		# entire shaft free. The rear grip is different on each halberd.
		var plant := Arrival.plant_weight(_pose_time / _pose_duration)
		var foot := Vector3(-0.15, 0.012, 0.15) * rig_height
		var butt := (_weapon_length - blade_tip.position.y) / _body_scale
		axis = axis.lerp(Vector3(-0.055, 0.99, 0.12), plant).normalized()
		var planted := _model_pivot.transform.affine_inverse() * foot + axis * (butt + half_span)
		center = center.lerp(planted, plant)
	if _support:
		# Lower one continuous shaft, not the two wrists independently.
		# The head props up a stumbling bearer before sliding sideways.
		var reach_to_tip := blade_tip.position.y / _body_scale - half_span
		var delta := _support.floor_y + 0.028 * _support.height - _support.up.dot(center)
		var prop := _support.press if _support.role.loss == Finish.Role.Loss.PROP else 0.0
		axis = _support.incline(axis, delta / reach_to_tip, maxf(prop, _support.tilt))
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
	for i in ArmChain.STAFF_PASSES:
		if i == 0 or weight > 0:
			var aim := axis.lerp(center.direction_to(contact), weight) if weight > 0 else axis
			# The rear hand drives from under the haft, never by lifting
			# the elbow over it when the shaft lines up with the forearm.
			var thrust := smoothstep(0.68, 0.93, aim.normalized().z)
			var rear := (center - right).normalized() + Vector3(0.47, 0.55, 0.52)
			var lead := (center - left).normalized() + Vector3(-0.42, 0.56, 0.65)
			rear = rear.lerp((center - right) * 0.68 + Vector3(0.62, 0.70, 0.84), thrust)
			lead = lead.lerp((center - left) * 0.91 + Vector3(-0.54, 0.48, 0.83), thrust)
			_right_frame = _hand_frame(rear, aim, prior_r, dt)
			# Both thumbs face the spearhead; opposite sides of the shaft
			# are obtained by rolling the palms, never by reversing a wrist.
			_left_frame = _hand_frame(lead, _right_frame.y, prior_l, dt)
			r_offset = _right_frame.y * half_span + _right_frame * _grip_offset_r
			l_offset = -_right_frame.y * half_span + _left_frame * _grip_offset_l
		var previous := center
		# At a hard bind or when the hands disagree, trade the soft
		# velocity preference for reach. Bone lengths and the wrist cone
		# stay fixed throughout; never slide a palm off the weapon.
		var rear_center := _right_chain.staff_wrist(right, center - r_offset, _right_frame, weight, i) + r_offset
		center = _left_chain.staff_wrist(left, rear_center - l_offset, _left_frame, weight, i) + l_offset
		if i >= 22 and i + 1 < ArmChain.STAFF_PASSES and weight == 0.0 and center.distance_squared_to(rear_center) > 0.00000001:
			# During recovery the rear elbow can be fully folded while the
			# front one is extended. Translation alone cannot close that gap.
			# Let the haft turn with the two grips, keeping both wrists seated.
			var actual := _right_frame.y * (2.0 * half_span) + center - rear_center
			var limited := ArmChain._limit(prior_r.y, actual.normalized(), 26.0 * dt)
			var tilt := Basis(_shortest_arc_quat(_right_frame.y, limited))
			_right_frame = tilt * _right_frame
			_left_frame = tilt * _left_frame
			r_offset = tilt * r_offset
			l_offset = tilt * l_offset
		if i < 12 and weight > 0.0 and not binding and not guard_target.is_finite():
			var extension := blade_tip.position.y / _body_scale - half_span - 0.028
			var through := contact + contact.direction_to(center) * extension
			center = center.lerp(through, weight * (1.0 - smoothstep(6.0, 12.0, i)))
		if _support:
			var floor_y := _support.floor_y + 0.046 * _support.height
			var handle := _support.up.dot(center) - maxf(_support.up.dot(r_offset), _support.up.dot(l_offset))
			var tip := center - r_offset + _right_frame * (_grip_offset_r + blade_tip.position / _body_scale)
			var elbow := minf(_support.up.dot(_right_chain.staff_elbow(right)), _support.up.dot(_left_chain.staff_elbow(left)))
			center += _support.up * maxf(0.0, floor_y - minf(minf(handle, elbow), _support.up.dot(tip) + 0.035))
		if i < 15 and weight >= 0.99 and not binding and not guard_target.is_finite() \
				and center.distance_to(contact) > blade_tip.position.y / _body_scale - half_span:
			continue
		if i > 0 and center.distance_squared_to(previous) < 0.00000001 and center.distance_squared_to(rear_center) < 0.00000001:
			break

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
	if _support:
		_support.leg(self, side, hip, target, upper, lower)
		var parent := _skel.get_bone_global_pose(_bones[mid]).basis.orthonormalized()
		var roll := -1.04 if _support.role.prone() else 0.15
		var sole := Basis(Vector3.RIGHT, roll * _support.tilt) * rest.basis.orthonormalized()
		_skel.set_bone_pose_rotation(foot, (parent.transposed() * sole).get_rotation_quaternion())
		return
	var lift := maxf(0.0, thigh.z - shin.z - 0.11) * 0.26
	if (_pose == "dodge_l" and side == "Right") or (_pose == "dodge_r" and side == "Left"):
		# Resist the lateral motion with the trailing leg, within its reach.
		target.x -= clampf(_cur_pivot_offset.x, -0.52, 0.52) / _body_scale
	if _stride > 0.001:
		if side == "Right":
			target.z -= minf(_stride, 0.21) / _body_scale
		elif kick.is_zero_approx():
			lift += minf(_stride, 0.11) * (1.0 - smoothstep(0.15, 0.45, _stride))
	if side == "Right" and (_pose in ["swing", "windup", "smash", "thrust", "bash"]
			or (_is_player and _pose == "idle" and opening_kind != EBTypes.BreakKind.NONE)):
		# Pivot around the rear boot, not the centre of the character. The
		# reach step above already absorbs the forward part of the lunge.
		var shift := Vector3(_cur_pivot_offset.x, 0, _cur_pivot_offset.z - _stride)
		target = (target - shift.limit_length(0.36) / _body_scale).rotated(Vector3.UP, -_cur_pivot_yaw)
	var braced := _heaving or (archetype == Family.HEAVY_SHIELD and _pose in ["stepback", "charge"])
	if _steps.active:
		var mark := _steps.lead if side == "Left" else _steps.trail
		var sign_x := 1.0 if side == "Left" else -1.0
		var stance := hip + Vector3(0.07, 0, 0.20 if sign_x > 0 else 0.25) * sign_x * (upper + lower)
		var compensate := (mark - _cur_pivot_offset).slide(Vector3.UP)
		if not braced:
			compensate = compensate.limit_length(0.36)
		target = (stance + compensate / _body_scale).rotated(Vector3.UP, -_cur_pivot_yaw)
		lift = mark.y / _body_scale
	var crouch := _model_pivot.position.y - maxf(_cur_pivot_offset.y, 0.0)
	target.y = (_skeleton_to_body * rest).origin.y + lift - crouch / _body_scale
	if _steps.active and (braced or _pose in ["idle", "ready", "withdraw"]):
		# When the hips overtake a planted foot the reachable floor disc
		# shrinks. Draw in the heel instead of lifting the entire stance.
		var dy := target.y - hip.y
		var radius := sqrt(maxf(0.0, pow(upper + lower - 0.0002, 2) - dy * dy))
		target = hip + Vector3.UP * dy + (target - hip).slide(Vector3.UP).limit_length(radius)
	var sole := rest.basis.orthonormalized()
	if braced:
		sole = Basis(Vector3.UP, -_cur_pivot_yaw) * sole
	if not kick.is_zero_approx():
		target += Vector3(0, kick.y, kick.x) * (upper + lower)
		sole = Basis(Vector3.RIGHT, -1.45 * kick.x) * sole
	var pole := Vector3(signf(thigh.x) * 0.17, kick.x, 1)
	if _gait.active:
		var shoe := _gait.left if side == "Left" else _gait.right
		target = _model_pivot.transform.affine_inverse() * shoe.mark
		pole = shoe.knee.rotated(Vector3.UP, -_cur_pivot_yaw)
		# Heel/toe roll in the travel frame, not around the turning hips.
		sole = Basis(Vector3.UP, shoe.yaw - _cur_pivot_yaw) * Basis(Vector3.RIGHT, shoe.pitch) * sole
	elif _pose == "collapse" and side == "Right":
		# In a deep kneel a planted ankle alone lets the knee pass through
		# the floor. Construct the bent leg from both segment lengths.
		var settle := smoothstep(0.16, 0.50, _pose_time / _pose_duration)
		var floor_y := (0.10 - _model_pivot.position.y) / _body_scale
		var dy := clampf(floor_y - hip.y, -upper, 0.0)
		var kneecap := hip + Vector3(-0.24, 0.0, 0.97).normalized() * sqrt(maxf(0, upper * upper - dy * dy)) + Vector3.UP * dy
		var ankle_y := clampf(target.y - kneecap.y, -lower, lower)
		var ankle := kneecap + Vector3.FORWARD * sqrt(maxf(0, lower * lower - ankle_y * ankle_y)) + Vector3.UP * ankle_y
		target = target.lerp(ankle, settle)
		pole = pole.lerp((kneecap - hip).normalized(), settle)
	_reach(top, mid, end, target, pole)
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
	var radius := sqrt(maxf(0, upper*upper - along*along))
	if _support:
		pole = _support.clear_hinge(ray, start + ray * along, pole, radius)
	var bend := ray * along + pole * radius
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
	if _support:
		var t := _finish.phase(_pose_time)
		for left in [false, true]:
			if not GearFall.released(_finish, left):
				continue
			var seconds := GearFall.since_release(_finish, t, left)
			if seconds < 0.0:
				continue
			var grip := socket_shield_l if left else socket_weapon_r
			if not loose_gear.has(left):
				loose_gear[left] = GearFall.new(self, left, grip.transform)
			grip.transform = loose_gear[left].sample(seconds)
	if _helm_holder.get_child_count() > 0 or _crown_aura:
		var head_xf := _bone_local_xform("Head")
		var rest := _skeleton_to_body * _skel.get_bone_global_rest(_bones["Head"])
		socket_helmet.transform = Transform3D(head_xf.basis.orthonormalized() * rest.basis.orthonormalized().transposed(), head_xf.origin)

func _update_telegraph_vfx(delta: float) -> void:
	var active := _telegraph_color.a > 0.05
	# Windup colour always describes the defense. Reveal the enchantment
	# when the striking hand moves, without changing a kick's warning.
	var edge := _telegraph_color
	if not active and edge_element and _pose in ["swing", "jump_finisher", "thrust", "smash", "charge", "exec_stab"]:
		edge = EdgePalette.EDGE[edge_element]
	var on_blade := edge.a > 0.05 and (not active or incoming_kind in [
		EBTypes.AttackKind.SLASH, EBTypes.AttackKind.THRUST, EBTypes.AttackKind.TITAN_SMASH])
	if on_blade != _lit or (on_blade and (_lit_left != _left_lead or _lit_color != edge)):
		_lit = on_blade
		_lit_left = _left_lead
		_lit_color = edge
		for state in _blade_materials:
			var lit: bool = on_blade and state.left == _left_lead
			var mat: StandardMaterial3D = state.mat
			mat.emission_enabled = lit or state.on
			mat.emission = edge if lit else state.color
			mat.emission_energy_multiplier = (0.85 if active else 1.12) if lit else state.power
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
	if _is_player and _pose in ["swing", "jump_finisher"] and not _cut_axis.is_zero_approx():
		return _cut_axis
	var screen := Vector2.from_angle(EBTypes.dir_to_angle(dir))
	return Vector2(-screen.x if _is_player else screen.x, -screen.y)
