class_name EBGlbRigAdapter
extends EBCharacterRig

## Imported humanoid scene adapter. Offsets are in the source bone's
## local coordinates, before removing any centimetre-to-metre scale.
## The four public sockets always exist together, never on bone -1.
const SOCKETS := {
	"weapon": ["RightHand", "Hand_R", "hand.r"],
	"shield": ["LeftHand", "Hand_L", "hand.l"],
	"helmet": ["Head"],
	"armor": ["Spine02", "UpperChest", "Spine2", "Chest", "Spine01", "Spine1", "Spine"],
}

var _model_root: Node3D = null
var _anim_player: AnimationPlayer = null
var _clips := {}
var skeleton: Skeleton3D
var slots := {}

static func bone_index(skel: Skeleton3D, choices: Array) -> int:
	for bone: String in choices:
		for prefix: String in ["", "mixamorig:", "mixamorig_", "mixamorig"]:
			var idx := skel.find_bone(prefix + bone)
			if idx >= 0:
				return idx
	return -1

static func socket_map(skel: Skeleton3D) -> Dictionary:
	var result := {}
	for key in SOCKETS:
		var index := bone_index(skel, SOCKETS[key])
		if index < 0:
			return {}
		result[key] = index
	return result

static func find_humanoid(scene: Node) -> Skeleton3D:
	# A decorative skinned cape may precede the character in an import.
	if scene is Skeleton3D and not socket_map(scene).is_empty():
		return scene
	for candidate: Skeleton3D in scene.find_children("*", "Skeleton3D", true, false):
		if not socket_map(candidate).is_empty():
			return candidate
	return null

func load_glb(res_path: String, offsets := {}, clips := {}) -> bool:
	if not res_path.begins_with("res://") or res_path.get_extension().to_lower() not in ["glb", "gltf"] \
			or not ResourceLoader.exists(res_path, "PackedScene"):
		return false
	var packed := load(res_path) as PackedScene
	if not packed or not packed.can_instantiate():
		return false
	var scene := packed.instantiate()
	var skel := find_humanoid(scene)
	if not scene is Node3D or not skel:
		scene.free()
		return false
	var next := socket_map(skel)
	var animator := _find_anim_player(scene)
	for action in clips:
		if not animator or not (clips[action] is String or clips[action] is StringName) \
				or not animator.has_animation(clips[action]):
			scene.free()
			return false
	for key in offsets:
		if not next.has(key) or not offsets[key] is Transform3D or not offsets[key].is_finite() \
				or offsets[key].basis.determinant() <= 0:
			scene.free()
			return false

	# All validation precedes the swap. Reparenting keeps existing fitted
	# items, trail markers and signal connections alive across skin changes.
	var previous := _model_root
	_model_root = scene
	skeleton = skel
	_anim_player = animator
	_clips = clips.duplicate()
	add_child(scene)
	var defaults := {
		"weapon": skel.get_meta(&"grip_r", Transform3D.IDENTITY),
		"shield": skel.get_meta(&"grip_l", Transform3D.IDENTITY),
	}
	for key in next:
		var socket: Node3D = slots.get(key)
		if not socket:
			socket = Node3D.new()
			socket.name = "Socket_" + key
		var anchor := BoneAttachment3D.new()
		skel.add_child(anchor)
		anchor.bone_name = skel.get_bone_name(next[key])
		if socket.get_parent():
			socket.reparent(anchor, false)
		else:
			anchor.add_child(socket)
		var frame: Transform3D = offsets.get(key, defaults.get(key, Transform3D.IDENTITY))
		var rest := skel.get_bone_global_rest(next[key])
		frame.basis = frame.basis.orthonormalized().scaled(Vector3.ONE / rest.basis.get_scale().abs())
		socket.transform = frame
		slots[key] = socket
	socket_weapon_r = slots.weapon
	socket_shield_l = slots.shield
	socket_helmet = slots.helmet
	socket_armor = slots.armor
	if previous:
		previous.free()
	if not blade_base:
		blade_base = Marker3D.new()
		blade_tip = Marker3D.new()
		socket_weapon_r.add_child(blade_base)
		socket_weapon_r.add_child(blade_tip)
		blade_tip.position.y = 1.0
	play_pose("idle")
	return true

func play_pose(pose_name: String, duration: float = 0.35, dir: int = EBTypes.Dir8.RIGHT, telegraph: Color = Color.TRANSPARENT) -> void:
	super.play_pose(pose_name, duration, dir, telegraph)
	var key := StringName(_clips.get(pose_name, pose_name))
	if _anim_player and _anim_player.has_animation(key):
		var clip := _anim_player.get_animation(key)
		var tempo := 1.0 if clip.loop_mode != Animation.LOOP_NONE else clip.length / _pose_duration
		_anim_player.play(key, minf(0.08, _pose_duration * 0.25), tempo)

func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var hit := _find_anim_player(c)
		if hit != null:
			return hit
	return null
