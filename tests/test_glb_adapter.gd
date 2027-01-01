extends SceneTree

## Runtime import contract for the existing CC0 skins and alternate bone
## naming conventions. No templates, project editor or player data.
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		push_error(text)
		failed += 1

func _run() -> void:
	var kit := EBGlbRigAdapter.new()
	root.add_child(kit)
	var weapon := MeshInstance3D.new()
	weapon.mesh = BoxMesh.new()
	var marker := Transform3D(Basis(Vector3.UP, 0.1), Vector3(0, 0.38, 0))
	for id: String in EBAssetRegistry.CHARACTERS:
		var path: String = EBAssetRegistry.CHARACTERS[id].path
		if not kit.load_glb(path):
			_check(false, "Missing skeletal mapping for " + id)
			continue
		if not weapon.get_parent():
			kit.socket_weapon_r.add_child(weapon)
			weapon.transform = marker
		await process_frame
		var sk := kit.skeleton
		_check(kit.get_child_count() == 1 and kit.slots.size() == 4 and weapon.get_parent() == kit.socket_weapon_r
			and weapon.transform == marker, id + ": four live sockets, one body and retained equipment")
		for slot in kit.slots:
			var mount: Node3D = kit.slots[slot]
			var anchor := mount.get_parent() as BoneAttachment3D
			var idx := sk.find_bone(anchor.bone_name)
			var grip := Transform3D.IDENTITY
			if slot == "weapon" or slot == "shield":
				grip = sk.get_meta(&"grip_r" if slot == "weapon" else &"grip_l")
			var expected := sk.global_transform * sk.get_bone_global_pose(idx) * grip
			_check(idx >= 0 and anchor.bone_idx == idx and mount.global_position.distance_to(expected.origin) < 0.001
				and mount.global_basis.determinant() > 0.0, id + ": bound " + slot)
		var identity := kit._model_root
		_check(not kit.load_glb(EBAssetRegistry.PROPS.well) and not kit.load_glb("user://unknown.glb")
			and not kit.load_glb(path, {"weapon": Vector3.ZERO}) and not kit.load_glb(path, {}, {"idle": "absent_track"})
			and kit._model_root == identity and weapon.get_parent() == kit.socket_weapon_r, id + ": reject incomplete replacements atomically")
	var test := Skeleton3D.new()
	for name in ["mixamorig_RightHand", "Hand_L", "mixamorigHead", "UpperChest"]:
		test.add_bone(name)
	_check(EBGlbRigAdapter.socket_map(test) == {"weapon": 0, "shield": 1, "helmet": 2, "armor": 3}, "Resolve aliases including index zero")
	test.clear_bones()
	test.add_bone("LeftForeArm")
	_check(EBGlbRigAdapter.socket_map(test).is_empty(), "A forearm is not a grip")
	test.free()
	kit.free()
	print("GLB sockets: %d checks, %d failed" % [checks, failed])
	quit(int(failed > 0))
