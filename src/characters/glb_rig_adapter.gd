class_name EBGlbRigAdapter
extends EBCharacterRig

## Future-proof adapter for swapping sculpted CC0/original .glb/.gltf skeletal
## character models into EndlessBlade with zero combat code changes.
## Automatically binds standard Mixamo / Godot Humanoid BoneAttachment3D sockets
## and routes standard pose verbs to AnimationPlayer clips when present.

var _model_root: Node3D = null
var _anim_player: AnimationPlayer = null

func load_glb(res_path: String) -> bool:
	if not ResourceLoader.exists(res_path):
		return false
	var packed := load(res_path) as PackedScene
	if packed == null:
		return false
	_model_root = packed.instantiate() as Node3D
	add_child(_model_root)
	_anim_player = _find_anim_player(_model_root)
	var skel: Skeleton3D = _find_skeleton(_model_root)
	if skel != null:
		socket_weapon_r = _attach_bone(skel, ["RightHand", "mixamorig:RightHand", "Hand_R"])
		socket_shield_l = _attach_bone(skel, ["LeftForeArm", "mixamorig:LeftForeArm", "Hand_L"])
		socket_helmet = _attach_bone(skel, ["Head", "mixamorig:Head"])
		socket_armor = _attach_bone(skel, ["Spine2", "Chest", "mixamorig:Spine2"])
	return true

func play_pose(pose_name: String, duration: float = 0.35, dir: int = EBTypes.Dir8.RIGHT, telegraph: Color = Color.TRANSPARENT) -> void:
	super.play_pose(pose_name, duration, dir, telegraph)
	if _anim_player != null and _anim_player.has_animation(pose_name):
		_anim_player.play(pose_name, 0.08)

func _attach_bone(skel: Skeleton3D, candidates: Array[String]) -> BoneAttachment3D:
	var att := BoneAttachment3D.new()
	for bname in candidates:
		var idx: int = skel.find_bone(bname)
		if idx >= 0:
			att.bone_idx = idx
			break
	skel.add_child(att)
	return att

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var hit := _find_skeleton(c)
		if hit != null:
			return hit
	return null

func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var hit := _find_anim_player(c)
		if hit != null:
			return hit
	return null
