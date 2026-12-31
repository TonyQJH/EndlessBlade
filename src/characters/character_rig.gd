class_name EBCharacterRig
extends Node3D

## Model-agnostic 3D character rig interface.
## Both Phase 1 procedural dark-armor PBR rigs AND Phase 2 sculpted .glb/.gltf
## skeletal rigs implement this exact contract so swapping models needs ZERO
## changes to combat, camera, VFX, or progression code.

var socket_weapon_r: Node3D = null
var socket_shield_l: Node3D = null
var socket_helmet: Node3D = null
var socket_armor: Node3D = null
var blade_base: Marker3D = null
var blade_tip: Marker3D = null

var archetype: int = EBTypes.EnemyArchetype.SWORD_SHIELD
var rig_height: float = 2.0

var _pose: String = "idle"
var _pose_time: float = 0.0
var _pose_duration: float = 0.4
var _pose_dir: int = EBTypes.Dir8.RIGHT
var _telegraph_color: Color = Color.TRANSPARENT

func play_pose(pose_name: String, duration: float = 0.35, dir: int = EBTypes.Dir8.RIGHT, telegraph: Color = Color.TRANSPARENT) -> void:
	_pose = pose_name
	_pose_time = 0.0
	_pose_duration = maxf(0.05, duration)
	_pose_dir = dir
	_telegraph_color = telegraph

func set_locomotion(speed_ratio: float) -> void:
	if _pose != "idle" and _pose != "walk" and _pose != "run":
		return
	if speed_ratio > 0.72:
		_pose = "run"
	elif speed_ratio > 0.08:
		_pose = "walk"
	else:
		_pose = "idle"

func apply_player_loadout(_equipped: Dictionary) -> void:
	pass

func apply_enemy_style(_enemy_def: Dictionary) -> void:
	pass

func get_blade_world_segment() -> Array[Vector3]:
	if blade_base != null and blade_tip != null:
		return [blade_base.global_position, blade_tip.global_position]
	return [global_position + Vector3(0, 1.2, 0), global_position + Vector3(0, 2.2, 0)]
