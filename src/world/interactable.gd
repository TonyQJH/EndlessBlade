class_name EBInteractable
extends Node3D

## World-space proximity-gated Infinity Blade pulsing circle interactable.
## Far away: shows subtle guiding glint (not clickable).
## Within interact_radius: pulses bright golden/crimson ring -> tap or press E!

enum Kind { ENEMY, CHEST, GOLD_BAG, POTION, PORTAL, ALTAR }

@export var interact_id: String = ""
@export var kind: int = Kind.GOLD_BAG
@export var label_zh: String = "交互"
@export var interact_radius: float = 3.2
@export var guide_radius: float = 18.0
@export var marker_offset: Vector3 = Vector3(0.0, 1.4, 0.0)
@export var payload: Dictionary = {}

var consumed: bool = false
var locked: bool = false
var visual_node: Node3D = null

func marker_world_pos() -> Vector3:
	return global_position + marker_offset

func distance_to_player(player_pos: Vector3) -> float:
	var a := Vector2(global_position.x, global_position.z)
	var b := Vector2(player_pos.x, player_pos.z)
	var dy: float = absf(global_position.y - player_pos.y)
	return a.distance_to(b) + dy * 0.65

func is_in_range(player_pos: Vector3) -> bool:
	return not consumed and not locked and distance_to_player(player_pos) <= interact_radius

func is_in_guide_range(player_pos: Vector3) -> bool:
	return not consumed and not locked and distance_to_player(player_pos) <= guide_radius

func mark_consumed() -> void:
	consumed = true
	if visual_node != null and is_instance_valid(visual_node):
		visual_node.visible = false
