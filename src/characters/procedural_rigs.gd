class_name EBProceduralRig
extends EBCharacterRig

## High-definition stylized dark-fantasy articulated PBR armor rig supporting all
## 5 Infinity Blade I combat archetypes (Sword+Shield, Dual Blade, Polearm,
## Heavy Shield, 15-ft Giant Titan) with Poly Haven forged-metal normal maps,
## glowing eye slits, flowing cape, spiked gothic pauldrons, real-time equipment
## visual swapping, and 3-beat Anticipation -> Snap Swing -> Follow-Through motion!

var _hips: Node3D
var _torso: Node3D
var _head_pivot: Node3D
var _arm_r: Node3D
var _forearm_r: Node3D
var _arm_l: Node3D
var _forearm_l: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _cape: MeshInstance3D
var _telegraph_light: OmniLight3D
var _telegraph_orb: MeshInstance3D

var _armor_mat: StandardMaterial3D
var _trim_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _cape_mat: StandardMaterial3D
var _weapon_mat: StandardMaterial3D
var _shield_mat: StandardMaterial3D

var _weapon_mesh_root: Node3D
var _shield_mesh_root: Node3D
var _helm_mesh_root: Node3D

var _idle_clock: float = 0.0
var _breath := preload("res://src/characters/breath_cycle.gd").new()
var _is_player: bool = false

func build(p_archetype: int, primary_hex: String = "#586274", glow_hex: String = "#69d2ff", is_player: bool = false) -> void:
	archetype = p_archetype
	_is_player = is_player
	var base_col := Color.from_string(primary_hex, Color(0.36, 0.40, 0.48))
	var glow_col := Color.from_string(glow_hex, Color(0.45, 0.80, 1.0)) if not glow_hex.is_empty() else Color(0.95, 0.35, 0.25)

	var body_scale: float = 1.0
	match archetype:
		EBTypes.EnemyArchetype.DUAL_BLADE: body_scale = 0.96
		EBTypes.EnemyArchetype.POLEARM: body_scale = 1.08
		EBTypes.EnemyArchetype.HEAVY_SHIELD: body_scale = 1.18
		EBTypes.EnemyArchetype.GIANT_TITAN: body_scale = 1.58
		_: body_scale = 1.0 if is_player else 1.10
	rig_height = 1.95 * body_scale

	_armor_mat = EBMaterialsLib.armor_metal(base_col)
	_trim_mat = EBMaterialsLib.dark_gold() if (is_player or primary_hex == "#c9a042") else EBMaterialsLib.forged_iron()
	_eye_mat = EBMaterialsLib.emissive_mat(glow_col, 3.2)
	_cape_mat = EBMaterialsLib.cloth_banner(Color(0.24, 0.05, 0.08) if is_player else base_col.darkened(0.55))
	_weapon_mat = EBMaterialsLib.armor_metal(Color(0.76, 0.82, 0.90), glow_col if not glow_hex.is_empty() else Color.BLACK, 1.3 if not glow_hex.is_empty() else 0.0)
	_shield_mat = EBMaterialsLib.armor_metal(base_col.lightened(0.08))

	_hips = Node3D.new()
	_hips.position = Vector3(0, 0.96 * body_scale, 0)
	_hips.scale = Vector3.ONE * body_scale
	add_child(_hips)

	# Legs
	_leg_l = _make_leg(-0.17)
	_leg_r = _make_leg(0.17)
	_hips.add_child(_leg_l)
	_hips.add_child(_leg_r)

	# Waist / Tassets
	_add_box(_hips, Vector3(0.46, 0.16, 0.28), Vector3(0, 0.02, 0), _trim_mat)
	_add_box(_hips, Vector3(0.18, 0.34, 0.06), Vector3(-0.16, -0.14, 0.15), _armor_mat)
	_add_box(_hips, Vector3(0.18, 0.34, 0.06), Vector3(0.16, -0.14, 0.15), _armor_mat)

	# Torso & Layered Gothic Cuirass
	_torso = Node3D.new()
	_torso.position = Vector3(0, 0.10, 0)
	_hips.add_child(_torso)
	socket_armor = _torso

	var chest_w: float = 0.62 if archetype == EBTypes.EnemyArchetype.GIANT_TITAN else (0.54 if archetype == EBTypes.EnemyArchetype.HEAVY_SHIELD else 0.48)
	_add_box(_torso, Vector3(chest_w, 0.56, 0.32), Vector3(0, 0.30, 0), _armor_mat)
	_add_box(_torso, Vector3(chest_w * 0.82, 0.26, 0.36), Vector3(0, 0.38, 0.02), _trim_mat)
	_add_box(_torso, Vector3(0.16, 0.42, 0.37), Vector3(0, 0.30, 0.02), _trim_mat)

	# Flowing dark cape
	_cape = MeshInstance3D.new()
	var cape_mesh := BoxMesh.new()
	cape_mesh.size = Vector3(chest_w * 0.96, 1.12, 0.03)
	_cape.mesh = cape_mesh
	_cape.material_override = _cape_mat
	_cape.position = Vector3(0, -0.02, -0.22)
	_cape.rotation.x = 0.14
	_torso.add_child(_cape)

	# Head & Socketed Helmet
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0, 0.64, 0)
	_torso.add_child(_head_pivot)
	socket_helmet = _head_pivot
	_helm_mesh_root = Node3D.new()
	_head_pivot.add_child(_helm_mesh_root)
	_build_helmet_geometry(archetype == EBTypes.EnemyArchetype.GIANT_TITAN)

	# Right Arm + Weapon Socket
	_arm_r = Node3D.new()
	_arm_r.position = Vector3(chest_w * 0.56, 0.50, 0)
	_torso.add_child(_arm_r)
	_build_pauldron(_arm_r, 1.0)
	_add_cyl(_arm_r, 0.095, 0.08, 0.34, Vector3(0.02, -0.18, 0), _armor_mat)

	_forearm_r = Node3D.new()
	_forearm_r.position = Vector3(0.02, -0.34, 0)
	_arm_r.add_child(_forearm_r)
	_add_cyl(_forearm_r, 0.085, 0.075, 0.32, Vector3(0, -0.16, 0.03), _trim_mat)

	socket_weapon_r = Node3D.new()
	socket_weapon_r.position = Vector3(0, -0.32, 0.08)
	_forearm_r.add_child(socket_weapon_r)
	_weapon_mesh_root = Node3D.new()
	socket_weapon_r.add_child(_weapon_mesh_root)
	_build_weapon_geometry(archetype, false)

	# Telegraph light right on the weapon hand (white = parryable slash, red = unblockable bash/smash!)
	_telegraph_light = OmniLight3D.new()
	_telegraph_light.omni_range = 3.8
	_telegraph_light.light_energy = 0.0
	_telegraph_light.shadow_enabled = false
	socket_weapon_r.add_child(_telegraph_light)

	_telegraph_orb = MeshInstance3D.new()
	var orb := SphereMesh.new()
	orb.radius = 0.14
	orb.height = 0.28
	_telegraph_orb.mesh = orb
	_telegraph_orb.visible = false
	_telegraph_orb.position = Vector3(0, 0.05, 0.45)
	socket_weapon_r.add_child(_telegraph_orb)

	# Left Arm + Shield / Off-hand Blade Socket
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-chest_w * 0.56, 0.50, 0)
	_torso.add_child(_arm_l)
	_build_pauldron(_arm_l, -1.0)
	_add_cyl(_arm_l, 0.095, 0.08, 0.34, Vector3(-0.02, -0.18, 0), _armor_mat)

	_forearm_l = Node3D.new()
	_forearm_l.position = Vector3(-0.02, -0.34, 0)
	_arm_l.add_child(_forearm_l)
	_add_cyl(_forearm_l, 0.085, 0.075, 0.32, Vector3(0, -0.16, 0.03), _trim_mat)

	socket_shield_l = Node3D.new()
	socket_shield_l.position = Vector3(-0.06, -0.22, 0.12)
	_forearm_l.add_child(socket_shield_l)
	_shield_mesh_root = Node3D.new()
	socket_shield_l.add_child(_shield_mesh_root)
	_build_offhand_geometry(archetype)

func _make_leg(x_off: float) -> Node3D:
	var leg := Node3D.new()
	leg.position = Vector3(x_off, -0.02, 0)
	_add_cyl(leg, 0.115, 0.095, 0.46, Vector3(0, -0.24, 0), _armor_mat)
	_add_box(leg, Vector3(0.14, 0.12, 0.14), Vector3(0, -0.47, 0.04), _trim_mat) # knee guard
	_add_cyl(leg, 0.095, 0.08, 0.44, Vector3(0, -0.70, 0), _armor_mat)
	_add_box(leg, Vector3(0.14, 0.10, 0.28), Vector3(0, -0.92, 0.06), _trim_mat) # greave boot
	return leg

func _build_pauldron(arm: Node3D, side: float) -> void:
	_add_box(arm, Vector3(0.24, 0.20, 0.28), Vector3(side * 0.06, 0.04, 0), _armor_mat, Vector3(0, 0, -side * 0.25))
	# Gothic upward shoulder spike
	var spike := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.01
	cone.bottom_radius = 0.07
	cone.height = 0.24
	spike.mesh = cone
	spike.material_override = _trim_mat
	spike.position = Vector3(side * 0.14, 0.16, 0)
	spike.rotation.z = -side * 0.48
	arm.add_child(spike)

func _build_helmet_geometry(horned: bool) -> void:
	for c in _helm_mesh_root.get_children():
		c.queue_free()
	_add_box(_helm_mesh_root, Vector3(0.27, 0.30, 0.30), Vector3(0, 0.15, 0), _armor_mat)
	# Crown crest
	_add_box(_helm_mesh_root, Vector3(0.06, 0.12, 0.34), Vector3(0, 0.31, -0.02), _trim_mat)
	# Glowing visor eye slit!
	_add_box(_helm_mesh_root, Vector3(0.21, 0.042, 0.04), Vector3(0, 0.16, 0.145), _eye_mat)
	if horned or not _is_player:
		for s in [-1.0, 1.0]:
			var horn := MeshInstance3D.new()
			var m := CylinderMesh.new()
			m.top_radius = 0.008
			m.bottom_radius = 0.04
			m.height = 0.26 if horned else 0.16
			horn.mesh = m
			horn.material_override = _trim_mat
			horn.position = Vector3(s * 0.16, 0.26, 0.02)
			horn.rotation = Vector3(0.25, 0, -s * 0.65)
			_helm_mesh_root.add_child(horn)

func _build_weapon_geometry(arch: int, is_endless_blade: bool) -> void:
	for c in _weapon_mesh_root.get_children():
		c.queue_free()
	# Grip & crossguard
	_add_cyl(_weapon_mesh_root, 0.028, 0.026, 0.28, Vector3(0, 0, 0), _trim_mat, Vector3(PI * 0.5, 0, 0))
	_add_box(_weapon_mesh_root, Vector3(0.32, 0.05, 0.06), Vector3(0, 0, 0.14), _trim_mat)

	var blade_len: float = 1.25
	if arch == EBTypes.EnemyArchetype.GIANT_TITAN:
		blade_len = 1.55
		# Massive gothic executioner great-axe head
		_add_cyl(_weapon_mesh_root, 0.04, 0.04, blade_len, Vector3(0, 0, blade_len * 0.5 + 0.1), _trim_mat, Vector3(PI * 0.5, 0, 0))
		_add_box(_weapon_mesh_root, Vector3(0.06, 0.56, 0.44), Vector3(0, 0.16, blade_len - 0.15), _weapon_mat)
	elif arch == EBTypes.EnemyArchetype.POLEARM:
		blade_len = 1.65
		_add_cyl(_weapon_mesh_root, 0.028, 0.028, blade_len, Vector3(0, 0, blade_len * 0.45), _trim_mat, Vector3(PI * 0.5, 0, 0))
		_add_box(_weapon_mesh_root, Vector3(0.04, 0.22, 0.48), Vector3(0, 0, blade_len - 0.12), _weapon_mat)
	else:
		if is_endless_blade:
			blade_len = 1.38
		_add_box(_weapon_mesh_root, Vector3(0.085, 0.028, blade_len), Vector3(0, 0, 0.16 + blade_len * 0.5), _weapon_mat)
		if is_endless_blade:
			# Iconic glowing blue energy core along the Endless Blade!
			var core_mat := EBMaterialsLib.emissive_mat(Color(0.40, 0.85, 1.0), 3.6)
			_add_box(_weapon_mesh_root, Vector3(0.032, 0.036, blade_len * 0.88), Vector3(0, 0, 0.18 + blade_len * 0.46), core_mat)

	blade_base = Marker3D.new()
	blade_base.position = Vector3(0, 0, 0.18)
	_weapon_mesh_root.add_child(blade_base)

	blade_tip = Marker3D.new()
	blade_tip.position = Vector3(0, 0, 0.18 + blade_len)
	_weapon_mesh_root.add_child(blade_tip)

func _build_offhand_geometry(arch: int) -> void:
	for c in _shield_mesh_root.get_children():
		c.queue_free()
	if arch == EBTypes.EnemyArchetype.DUAL_BLADE:
		_add_box(_shield_mesh_root, Vector3(0.07, 0.025, 0.95), Vector3(0, 0, 0.45), _weapon_mat)
	elif arch == EBTypes.EnemyArchetype.SWORD_SHIELD or arch == EBTypes.EnemyArchetype.HEAVY_SHIELD:
		var sw: float = 0.68 if arch == EBTypes.EnemyArchetype.HEAVY_SHIELD else 0.54
		var sh: float = 0.96 if arch == EBTypes.EnemyArchetype.HEAVY_SHIELD else 0.78
		_add_box(_shield_mesh_root, Vector3(sw, sh, 0.07), Vector3(-0.08, -0.02, 0.08), _shield_mat, Vector3(0, -0.35, 0))
		_add_box(_shield_mesh_root, Vector3(sw * 0.78, sh * 0.82, 0.085), Vector3(-0.08, -0.02, 0.085), _trim_mat, Vector3(0, -0.35, 0))
		_add_box(_shield_mesh_root, Vector3(0.18, 0.18, 0.12), Vector3(-0.08, 0.02, 0.11), _armor_mat, Vector3(0, -0.35, 0))

func apply_player_loadout(equipped: Dictionary) -> void:
	var wpn: Dictionary = EBItemCatalog.get_item(String(equipped.get(EBTypes.EquipSlot.WEAPON, "")))
	var shd: Dictionary = EBItemCatalog.get_item(String(equipped.get(EBTypes.EquipSlot.SHIELD, "")))
	var arm: Dictionary = EBItemCatalog.get_item(String(equipped.get(EBTypes.EquipSlot.ARMOR, "")))
	var hlm: Dictionary = EBItemCatalog.get_item(String(equipped.get(EBTypes.EquipSlot.HELM, "")))

	if not arm.is_empty():
		_armor_mat.albedo_color = Color.from_string(String(arm["color"]), Color(0.45, 0.48, 0.56))
	if not shd.is_empty():
		_shield_mat.albedo_color = Color.from_string(String(shd["color"]), Color(0.55, 0.58, 0.66))
	if not wpn.is_empty():
		var w_col := Color.from_string(String(wpn["color"]), Color(0.8, 0.84, 0.9))
		var g_hex: String = String(wpn.get("glow", ""))
		var g_col := Color.from_string(g_hex, Color.BLACK) if not g_hex.is_empty() else Color.BLACK
		_weapon_mat = EBMaterialsLib.armor_metal(w_col, g_col, 2.2 if not g_hex.is_empty() else 0.0)
		_build_weapon_geometry(archetype, String(wpn["id"]) == "wpn_endless_blade")
	if not hlm.is_empty():
		var hg: String = String(hlm.get("glow", ""))
		if not hg.is_empty():
			_eye_mat.emission = Color.from_string(hg, Color(0.45, 0.85, 1.0))

func apply_enemy_style(enemy_def: Dictionary) -> void:
	var col_hex: String = String(enemy_def.get("color", "#565d6e"))
	var el: int = int(enemy_def.get("element", EBTypes.Element.NONE))
	var glow_hex: String = ""
	match el:
		EBTypes.Element.FIRE: glow_hex = "#ff6824"
		EBTypes.Element.ICE: glow_hex = "#69d8ff"
		EBTypes.Element.SHOCK: glow_hex = "#879eff"
		EBTypes.Element.POISON: glow_hex = "#6ce868"
		EBTypes.Element.LIGHT: glow_hex = "#ffe787"
		EBTypes.Element.DARK: glow_hex = "#b845ff"
		EBTypes.Element.DRAIN: glow_hex = "#ff2b6b"
	build(int(enemy_def.get("archetype", EBTypes.EnemyArchetype.SWORD_SHIELD)), col_hex, glow_hex, false)
	if bool(enemy_def.get("is_god_king", false)):
		_build_weapon_geometry(archetype, true) # God King wields the glowing Endless Blade!

func _process(dt: float) -> void:
	_idle_clock += dt
	var load := 1.0 if archetype == EBTypes.EnemyArchetype.GIANT_TITAN else 0.25
	_breath.advance(dt, false, archetype == EBTypes.EnemyArchetype.DUAL_BLADE, load, load)
	_pose_time += dt
	var t: float = clampf(_pose_time / _pose_duration, 0.0, 1.0)

	# Telegraph orb & glow only during enemy windup
	var show_tele: bool = (_pose == "windup" and _telegraph_color.a > 0.05)
	_telegraph_light.light_energy = (2.8 * (0.4 + 0.6 * sin(_idle_clock * 24.0))) if show_tele else 0.0
	_telegraph_light.light_color = _telegraph_color
	_telegraph_orb.visible = show_tele
	if show_tele:
		_telegraph_orb.material_override = EBMaterialsLib.emissive_mat(_telegraph_color, 3.8)

	# Reset base offsets smoothly
	var torso_rot := Vector3.ZERO
	var arm_r_rot := Vector3(-0.35, -0.15, -0.12)
	var forearm_r_rot := Vector3(-0.55, 0, 0)
	var arm_l_rot := Vector3(-0.55, 0.35, 0.15)
	var leg_l_rot := Vector3.ZERO
	var leg_r_rot := Vector3.ZERO
	var hip_offset := Vector3.ZERO

	match _pose:
		"idle":
			hip_offset.y = _breath.chest * 0.011
			torso_rot = Vector3(-0.038 * _breath.chest, 0.029 * _breath.transfer, 0)
			arm_r_rot.x -= 0.04 * _breath.shoulder
			arm_l_rot.x -= 0.033 * _breath.wrist
			forearm_r_rot.x += 0.052 * _breath.point
			_cape.rotation.x = 0.14 + sin(_idle_clock * 1.9) * 0.05
		"walk", "run":
			var spd: float = 11.0 if _pose == "run" else 6.8
			var amp: float = 0.65 if _pose == "run" else 0.38
			var stride: float = sin(_idle_clock * spd)
			leg_l_rot.x = stride * amp
			leg_r_rot.x = -stride * amp
			arm_r_rot.x = -0.35 - stride * amp * 0.55
			arm_l_rot.x = -0.45 + stride * amp * 0.45
			hip_offset.y = absf(cos(_idle_clock * spd)) * 0.06
			torso_rot.x = 0.14 if _pose == "run" else 0.06
			_cape.rotation.x = (0.48 if _pose == "run" else 0.28) + sin(_idle_clock * spd) * 0.08
		"windup":
			# Anticipation pull-back matching exact attack direction!
			var ease_p: float = 1.0 - pow(1.0 - t, 2.2)
			match _pose_dir:
				EBTypes.Dir8.RIGHT, EBTypes.Dir8.DOWN_RIGHT, EBTypes.Dir8.UP_RIGHT:
					torso_rot.y = -0.68 * ease_p
					arm_r_rot = Vector3(-0.6 * ease_p, -1.05 * ease_p, -0.7 * ease_p)
				EBTypes.Dir8.LEFT, EBTypes.Dir8.DOWN_LEFT, EBTypes.Dir8.UP_LEFT:
					torso_rot.y = 0.65 * ease_p
					arm_r_rot = Vector3(-0.9 * ease_p, 0.85 * ease_p, 0.4 * ease_p)
				_:
					torso_rot.x = -0.22 * ease_p
					arm_r_rot = Vector3(-2.35 * ease_p, 0.0, -0.15 * ease_p)
			hip_offset.z = -0.18 * ease_p
		"swing":
			# Explosive 3-frame snap slash with follow-through!
			var snap: float = 1.0 - pow(1.0 - minf(1.0, t * 2.2), 3.0)
			match _pose_dir:
				EBTypes.Dir8.RIGHT, EBTypes.Dir8.DOWN_RIGHT, EBTypes.Dir8.UP_RIGHT:
					torso_rot.y = lerpf(-0.68, 0.78, snap)
					arm_r_rot = Vector3(-0.85, lerpf(-1.05, 1.15, snap), lerpf(-0.7, 0.35, snap))
				EBTypes.Dir8.LEFT, EBTypes.Dir8.DOWN_LEFT, EBTypes.Dir8.UP_LEFT:
					torso_rot.y = lerpf(0.65, -0.72, snap)
					arm_r_rot = Vector3(-0.85, lerpf(0.85, -1.0, snap), lerpf(0.4, -0.5, snap))
				_:
					torso_rot.x = lerpf(-0.22, 0.32, snap)
					arm_r_rot = Vector3(lerpf(-2.35, 0.35, snap), 0.0, 0.0)
			hip_offset.z = 0.28 * sin(snap * PI * 0.8)
		"jump_finisher":
			# Iconic IB1 Huge / Mega / Ultra leaping overhead slam!
			var arc: float = sin(t * PI)
			hip_offset.y = arc * 0.95
			hip_offset.z = arc * 0.38
			torso_rot.x = lerpf(-0.35, 0.45, t)
			arm_r_rot = Vector3(lerpf(-2.6, 0.45, t), 0.0, 0.0)
		"block":
			torso_rot.y = 0.22
			arm_l_rot = Vector3(-1.35, 0.78, 0.10)
			arm_r_rot = Vector3(-0.55, -0.35, -0.15)
			hip_offset.y = -0.08
		"dodge_left":
			var d_arc: float = sin(t * PI)
			hip_offset.x = -0.78 * d_arc
			hip_offset.y = -0.16 * d_arc
			torso_rot.z = 0.34 * d_arc
		"dodge_right":
			var d_arc: float = sin(t * PI)
			hip_offset.x = 0.78 * d_arc
			hip_offset.y = -0.16 * d_arc
			torso_rot.z = -0.34 * d_arc
		"parry":
			var rec: float = sin(t * PI)
			torso_rot.y = -0.42 * rec
			arm_r_rot = Vector3(-1.15, 0.45 * rec, -0.45)
			hip_offset.z = -0.14 * rec
		"clash":
			var jitter: float = sin(_idle_clock * 48.0) * 0.05
			torso_rot.x = 0.24
			arm_r_rot = Vector3(-1.35 + jitter, 0.32, -0.12)
			arm_l_rot = Vector3(-1.15 - jitter, 0.55, 0.15)
			hip_offset.z = 0.26
		"staggered":
			var sway: float = sin(_idle_clock * 5.2)
			torso_rot = Vector3(-0.18, sway * 0.26, sway * 0.16)
			arm_r_rot = Vector3(-0.25, -0.65, -0.55)
			arm_l_rot = Vector3(-0.20, 0.55, 0.45)
			hip_offset.y = -0.10
		"hit":
			var recoil: float = sin(t * PI)
			torso_rot.x = -0.38 * recoil
			torso_rot.y = 0.28 * recoil
			hip_offset.z = -0.24 * recoil
		"death":
			var fall: float = minf(1.0, t)
			torso_rot.x = 1.38 * fall
			hip_offset.y = -0.78 * fall
			hip_offset.z = -0.45 * fall

	var k: float = minf(1.0, dt * 22.0)
	_torso.rotation = _torso.rotation.lerp(torso_rot, k)
	_arm_r.rotation = _arm_r.rotation.lerp(arm_r_rot, k)
	_forearm_r.rotation = _forearm_r.rotation.lerp(forearm_r_rot, k)
	_arm_l.rotation = _arm_l.rotation.lerp(arm_l_rot, k)
	_leg_l.rotation = _leg_l.rotation.lerp(leg_l_rot, k)
	_leg_r.rotation = _leg_r.rotation.lerp(leg_r_rot, k)
	var base_hip_y: float = 0.96 * _hips.scale.y
	_hips.position = _hips.position.lerp(Vector3(hip_offset.x, base_hip_y + hip_offset.y, hip_offset.z), k)

func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _add_cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = 12
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi
