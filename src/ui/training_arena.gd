extends EBCharacterPreview3D

## The workshop's private world, lit for two fighters. All pose clocks belong
## to this rehearsal; the castle camera, actors and Engine clock stay put.
signal landed(hit: Dictionary)

const Contact := preload("res://src/combat/blade_contact.gd")
const Phase := EBTypes.CombatPhase
const Slot := EBTypes.EquipSlot
const STEEL := Color("#a8e3ff")
const BRASS := Color("#ffcd7b")

var hero: EBSkinnedRig
var foe := EBSkinnedRig.new()
var _ground := Node2D.new()
var _wash := GradientTexture2D.new()
var _edge := EBBladeTrail.new()
var _incoming := EBBladeTrail.new()
var _flash := EBHitVfx.new()
var _kit := EBItemCatalog.starter_loadout()
var _fitting := false
var _contact := {}

func _ready() -> void:
	super()
	_finish_reveal()
	_auto_spin = false
	_turntable.rotation.y = 0.0
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.gui_disable_input = true
	mouse_filter = MOUSE_FILTER_IGNORE
	focus_mode = FOCUS_NONE
	accessibility_name = ""
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	hero = _rig
	# Mobile MSAA quantizes the transparent plinth into hard concentric
	# discs. Paint contact on the road, behind the actors, in canvas space.
	_plinth.hide()
	_wash.fill = GradientTexture2D.FILL_RADIAL
	_wash.fill_from = Vector2(0.5, 0.5)
	_wash.fill_to = Vector2(1.0, 0.5)
	_wash.gradient = Gradient.new()
	_wash.gradient.colors = PackedColorArray([Color("#010205de"), Color("#01020500")])
	_ground.show_behind_parent = true
	_ground.draw.connect(_feet)
	add_child(_ground)
	for node in [foe, _edge, _incoming, _flash]:
		_turntable.add_child(node)
	hero.set_process(false)
	foe.set_process(false)
	_flash.blood_enabled = false

func mount(opponent: Dictionary) -> void:
	hero.apply_player_loadout(_kit)
	foe.apply_enemy_style(opponent)
	hero.duel_opponent_height = foe.rig_height
	foe.duel_opponent_height = hero.rig_height
	hero.duel_spacing = EBCameraDirector.measure_spacing(hero, foe)
	foe.duel_spacing = hero.duel_spacing

func present(shield: String, fitting: bool) -> void:
	_contact.clear()
	_flash.clear_effects()
	for trail in [_edge, _incoming]:
		trail.emitting = false
		trail.clear_trail()
	_fitting = fitting
	foe.visible = not fitting
	hero.armory_stance = fitting
	hero.duel_opponent_height = 0.0 if fitting else foe.rig_height
	hero.opening_kind = EBTypes.BreakKind.NONE
	hero.incoming_draw = 0.0
	hero.rotation.y = -0.22 if fitting else PI
	hero.position.z = 0.0 if fitting else 0.5 * hero.duel_spacing
	foe.position.z = -0.5 * hero.duel_spacing
	foe.guard_target = Vector3.INF
	if shield != _kit[Slot.SHIELD]:
		_kit[Slot.SHIELD] = shield
		hero.apply_player_loadout(_kit)
	for rig in [hero, foe]:
		rig.play_pose("idle")
		rig.advance_pose(0.30)
	_fit()
	_flash.frame_duel(hero.position, foe.position)

func _fit() -> void:
	if not _cam or not is_inside_tree():
		return
	# Look over the shield shoulder. Both the incoming blade and the
	# defender's feet must stay clear of the central touch target.
	var eye := Vector3(0.0, 1.38, 4.2) if _fitting else Vector3(-3.95, 1.85, 3.8)
	_cam.fov = 34.0 if _fitting else 32.0
	_cam.look_at_from_position(eye, Vector3.UP * 1.02)
	_ground.queue_redraw()

func _feet() -> void:
	for rig: EBSkinnedRig in [hero, foe]:
		if rig.visible:
			var sole := rig.to_global(rig._cur_pivot_offset) * Vector3(1, 0, 1)
			var center := _project(sole)
			var radius := center.distance_to(_project(sole + _cam.global_basis.x * 0.86))
			var half := Vector2(radius, radius * 0.28)
			_ground.draw_texture_rect(_wash, Rect2(center - half, 2.0 * half), false)

func _project(point: Vector3) -> Vector2:
	return _cam.unproject_position(point) * size / Vector2(_viewport.size)

func chest(rig: EBSkinnedRig) -> Vector2:
	return get_global_transform_with_canvas() * _project(rig.spell_target())

func zone(start: Vector2, end: Vector2) -> int:
	var local := get_global_transform_with_canvas().affine_inverse()
	var ratio := Vector2(_viewport.size) / size
	return Contact.swipe_zone(foe, _cam, (local * start) * ratio, (local * end) * ratio)

func guard(held: bool) -> void:
	if held:
		hero.play_pose("block", 0.55)
	elif hero._pose == "block":
		hero.play_pose("idle")

func strike(move: Dictionary) -> void:
	foe.begin_strike(move)
	foe.aim_attack(EBEnemyCatalog.Motion.attack_zone(move))
	foe.contact_limit = move.active * EBCombatEngine.IMPACT_FRACTION
	if move.kind == EBTypes.AttackKind.SLASH:
		_incoming.begin_swing(Color("#ff8050") if move.element else BRASS, 0.82)

func block(hit: Dictionary, warded: bool) -> void:
	foe.reach_contact()
	var point := hero.shield_contact()
	hero.receive_blow(hit.dir, 0.58, true)
	var axis := Vector2.from_angle(EBTypes.dir_to_angle(hit.dir))
	_flash.spawn_sparks(point, STEEL, 18, 6.8, 0, axis, 0.72, hit.element, warded)

func hurt(hit: Dictionary) -> void:
	foe.reach_contact()
	var point := Contact.point(foe, hero, hit.zone, hit.kind)
	hero.receive_blow(hit.dir, 0.52, false, Vector2.ZERO, hit.zone)
	_flash.spawn_sparks(point, BRASS, 13, 5.6)

func busy() -> bool:
	return not _contact.is_empty()

func swing(swipe: Dictionary, result: Dictionary, previous: int) -> void:
	if result.get("parry", false):
		hero.play_pose("parry", 0.34, swipe.dir)
		foe.play_pose("deflected", 0.20, swipe.dir)
		hero.contact_limit = 0.07
		foe.contact_limit = hero.contact_limit
	else:
		var combo: int = result.get("combo", EBTypes.ComboKind.NONE)
		hero.begin_cut(swipe.dir, combo, swipe.angle, EBTypes.Element.NONE, previous)
		hero.aim_counter(foe.hit_joint(swipe.zone), swipe.zone)
		hero.contact_limit = hero.contact_delay(combo != EBTypes.ComboKind.NONE)
	_edge.begin_swing(STEEL, 0.94)
	# A premature scratch must never lock the next, correctly timed parry.
	if result.hit == EBTypes.HitQuality.FULL:
		_contact = swipe.merged(result)
	else:
		hero.contact_limit = INF

func _land() -> void:
	var hit := _contact
	_contact = {}
	hero.reach_contact()
	if hit.get("parry", false):
		foe.reach_contact()
		_flash.spawn_sparks(hero.clash_contact(), BRASS, 20, 8.0, 0.0, Vector2.ZERO, 0.84)
	else:
		var force := 0.9 if hit.combo else 0.54
		var point := Contact.point(hero, foe, hit.zone)
		var axis := Vector2.from_angle(hit.angle)
		foe.receive_blow(hit.dir, force, false, axis, hit.zone)
		hero.bite(force)
		_flash.spawn_sparks(point, STEEL, 16, 7.2, 0.0, axis, force)
	landed.emit(hit)

func advance(battle: EBCombatEngine, dt: float) -> void:
	if _fitting:
		hero.advance_pose(dt)
		return
	hero.incoming_draw = 0.0
	if battle.phase == Phase.ENEMY_WINDUP:
		hero.incoming_kind = battle.current_move.kind
		hero.incoming_draw = 1.0 - battle.phase_timer / battle.current_move.windup
	if battle.is_blocking and hero._pose == "idle":
		guard(true)
	hero.opening_kind = battle.break_kind
	hero.advance_pose(dt)
	foe.guard_target = hero.shield_contact() if battle.is_blocking and battle.current_move.get("blockable", false) else Vector3.INF
	if battle.phase == Phase.BREAK_WINDOW and foe._pose == "idle":
		foe.begin_stagger(battle.break_kind, battle.phase_timer)
	foe.advance_pose(dt)
	if busy() and hero._pose_time >= hero.contact_limit:
		_land()
	_ground.queue_redraw()
	_ribbon(_edge, hero, dt)
	if foe._pose == "windup" and battle.current_move.get("element", 0):
		var blade := foe.get_blade_world_segment()
		_incoming.prime(blade[0], blade[1], battle.current_move.element, hero.incoming_draw)
	else:
		_ribbon(_incoming, foe, dt)

func _ribbon(trail: EBBladeTrail, rig: EBSkinnedRig, dt: float) -> void:
	if trail.emitting:
		if rig._pose in ["swing", "jump_finisher", "parry"] and rig._pose_time < rig.trail_end():
			var blade := rig.get_blade_world_segment()
			trail.push_segment(blade[0], blade[1], rig != hero or rig._pose_time > 0.15 * rig._pose_duration)
		else:
			trail.emitting = false
	trail.update_ribbon(dt)
