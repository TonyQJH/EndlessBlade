extends RefCounted

## A temporary change of set, never a new checkpoint or a second combat.
## A retry, retreat or rejected save must put both fighters back inside.
const Wings := preload("res://src/world/castle_wings.gd")
const Weapons := preload("res://src/core/weapon_profile.gd")
const LAST_BLADE := "crimson_greatsword"
var _game: Node
var _curtain: ColorRect
var _player: Transform3D
var _foe: Transform3D
var active := false
var pending := false

func _init(game: Node) -> void:
	_game = game
	_curtain = ColorRect.new()
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.hide()
	game.hud.add_child(_curtain)

func begin() -> void:
	if pending or active or not _game._active_enemy_rig:
		return
	_player = _game.player.global_transform
	_foe = _game._active_enemy_rig.global_transform
	pending = true
	_game.sfx.play("gate", -9, 0.0, 0.74)

func advance(fraction: float) -> void:
	if not pending:
		return
	var dip := smoothstep(0.22, 0.42, fraction) * (1.0 - smoothstep(0.5, 0.74, fraction))
	_curtain.color = Color(0.022, 0.032, 0.049, dip)
	_curtain.visible = dip > 0.0
	if not active and fraction >= 0.44:
		_shift(fraction)
	if fraction >= 0.74:
		pending = false

func _shift(fraction: float) -> void:
	active = true
	var foe: EBSkinnedRig = _game._active_enemy_rig
	var hero: EBSkinnedRig = _game.player_rig
	var battle: EBCombatEngine = _game.combat
	var cam: EBCameraDirector = _game.cam_director
	_game.enemy_trail.clear_trail()
	_game.player_trail.clear_trail()
	_game.vfx.clear_effects()
	_game.spell_fx.clear_effects()
	var moved := Wings.ARENA - foe.global_position
	foe.global_position += moved
	_game.player.global_position += moved
	# Draw the second sword in the blackout. Its fitted profile, visible
	# length, contact markers and damage must all refer to the same head.
	var body := EBAssetRegistry.enemy_visual_profile(battle.enemy.id, foe.archetype).duplicate()
	body.weapon = LAST_BLADE
	foe._mount_weapon(LAST_BLADE, Color("#fd7338"), 1.0, Color("#ffe1ab"))
	battle.enemy.weapon_profile = Weapons.from_visual(body, foe.archetype)
	battle.enemy.weight = foe.inertia
	_game.castle.step_torches(0, _game.player.global_position)
	_game.vfx.frame_duel(_game.player.global_position, foe.global_position)
	cam.enter_duel(_game.player.global_position, foe.global_position, foe.rig_height, foe._weapon_length, battle.enemy)
	cam.frame_fighters(battle, hero, foe)
	cam.duel_stage = battle.enemy_stage
	var duration: float = _game._interlude_length
	cam.enter_mid_battle_cutscene(foe.global_position, foe.rig_height, "god_king_arena", duration)
	cam._cutscene_clock = duration * fraction
	cam._place_camera(0, true)
	_game.sfx.play("heavy_land", -5.0)
	_game.hud.set_cutscene_active(true, "断钟台   ·   绯红巨剑")

func restore() -> void:
	pending = false
	_curtain.hide()
	if not active:
		return
	active = false
	var foe: EBSkinnedRig = _game._active_enemy_rig
	_game.player.global_transform = _player
	foe.global_transform = _foe
	foe.play_pose("idle")
	foe.apply_enemy_style(_game._active_encounter.payload.enemy_def)
	_game.castle.step_torches(0, _game.player.global_position)
