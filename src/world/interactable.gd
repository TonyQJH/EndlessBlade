class_name EBInteractable
extends Node3D

## Castle solids also occupy this layer, unlike the player and visual rigs.
const WORLD_MASK := 1 << 1
const Works := preload("res://src/world/journey_works.gd")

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

func _ready() -> void:
	if kind == Kind.PORTAL and not visual_node and payload.get("dest") is Vector3:
		visual_node = Works.install(self, interact_id, payload.dest)

func marker_world_pos() -> Vector3:
	return global_position + marker_offset

func distance_to_player(player_pos: Vector3) -> float:
	var a := Vector2(global_position.x, global_position.z)
	var b := Vector2(player_pos.x, player_pos.z)
	var dy: float = absf(global_position.y - player_pos.y)
	return a.distance_to(b) + dy * 0.65

func is_in_range(player_pos: Vector3) -> bool:
	return not consumed and not locked and absf(global_position.y - player_pos.y) <= 1.5 \
		and distance_to_player(player_pos) <= interact_radius and _has_clear_path(player_pos)

func is_in_guide_range(player_pos: Vector3) -> bool:
	return not consumed and not locked and distance_to_player(player_pos) <= guide_radius \
		and _has_clear_path(player_pos)

func nearby_lock(player_pos: Vector3) -> String:
	if locked and not consumed and distance_to_player(player_pos) <= interact_radius and _has_clear_path(player_pos):
		return str(payload.get("locked_reason", ""))
	return ""

func _has_clear_path(player_pos: Vector3) -> bool:
	# Cast at hand height, not at the marker (which may be above a parapet).
	var hand := Vector3.UP * 1.15
	var ray := PhysicsRayQueryParameters3D.create(player_pos + hand, global_position + hand, WORLD_MASK)
	ray.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	# The well and altar have their own solid bases.
	return hit.is_empty() or hit.collider.get_meta(&"interact_id", "") == interact_id

func mark_consumed() -> void:
	consumed = true
	if visual_node != null and is_instance_valid(visual_node):
		visual_node.visible = false
		# Imported scenes can contain collision shapes independent of visibility.
		for shape in visual_node.find_children("*", "CollisionShape3D", true, false):
			(shape as CollisionShape3D).disabled = true
