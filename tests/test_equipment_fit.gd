extends RefCounted

## Regression against imported geometry, not just asset paths. All positions
## below are relative to the *visible* weapon or hand in the instantiated rig.
const POSES := ["idle", "walk", "run", "block", "block_hit", "parry", "dodge_l",
	"dodge_r", "hit_react", "staggered", "clash", "stepback", "phase_retreat",
	"phase_roar", "phase_kneel", "super_cast", "jump_finisher", "exec_stab", "death"]

static func run(t: RefCounted, stage: Node) -> bool:
	var failures: int = t.failed
	var slots := [EBAssetRegistry.WEAPONS, EBAssetRegistry.SHIELDS, EBAssetRegistry.HELMETS, EBAssetRegistry.CHARACTERS]
	for item in EBItemCatalog.all_items().values():
		if item.slot != EBTypes.EquipSlot.RING:
			t.expect(slots[item.slot].has(item.mesh_key), "%s has a model in the right slot" % item.id)
	var rig := EBSkinnedRig.new()
	rig.apply_player_loadout(EBItemCatalog.starter_loadout())
	stage.add_child(rig)
	for id: String in EBAssetRegistry.WEAPONS:
		rig._mount_weapon(id)
		var inst := rig._weapon_holder_r.get_child(0) as Node3D
		var def: Dictionary = EBAssetRegistry.WEAPONS[id]
		var tip: Vector3 = inst.transform * def.tip
		var pommel: Vector3 = inst.transform * def.pommel
		t.expect(tip.y > 0 and pommel.y < -rig._palm_width * 0.5 and
			absf(tip.distance_to(pommel) / rig.rig_height - def.ratio) < 0.015 and
			tip.distance_to(rig.blade_tip.position) < 0.001, id + ": length, pommel and VFX tip")
		# Intersect triangles, including sparse low-poly grips and multi-surface
		# weapons. A marker can be correct even when there is no shaft underneath!
		var cut := _section(inst, rig.socket_weapon_r)
		var offset := cut.get_center().length()
		var radius := cut.size.length() / sqrt(8.0)
		t.expect(cut.has_area() and offset < 0.0015 and radius > 0.009 and radius < 0.035,
			"%s grip: section centre offset %.2f mm, radius %.2f mm" % [id, offset * 1000.0, radius * 1000.0])
	for id: String in EBAssetRegistry.SHIELDS:
		rig._mount_shield(id, Color.WHITE)
		_check_shield(t, rig, id)
	var bodies := {}
	for item in EBItemCatalog.items_by_slot(EBTypes.EquipSlot.ARMOR):
		rig.apply_player_loadout({EBTypes.EquipSlot.ARMOR: item.id})
		t.expect(rig._model_key == item.mesh_key and rig.socket_armor.get_child_count() == 1,
			item.id + ": equipped body matches the preview")
		if not bodies.has(item.mesh_key):
			bodies[item.mesh_key] = true
			if item.mesh_key == "armored_knight_gold":
				_check_crest(t, rig)
			for key: String in EBAssetRegistry.WEAPONS:
				rig._mount_weapon(key)
				_check_contact(t, rig, item.mesh_key + " / " + key, rig._weapon_holder_r, rig.socket_weapon_r)
	for item in EBItemCatalog.items_by_slot(EBTypes.EquipSlot.HELM):
		rig.apply_player_loadout({EBTypes.EquipSlot.HELM: item.id})
		var inst := rig._helm_holder.get_child(0) as Node3D
		var mi := inst.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var height := (_relative(mi, rig.socket_helmet) * mi.get_aabb()).size.y
		t.expect(rig._helm_holder.get_child_count() == 1 and height > 0.23 and height < 0.46,
			"%s: helmet is head-sized (%.3f m)" % [item.id, height])
	rig.free()

	var seen := {}
	var ids := EBEnemyCatalog.all_standard_enemy_ids() + EBEnemyCatalog.all_boss_ids()
	for id: String in ids:
		var enemy := EBEnemyCatalog.build_enemy(id)
		var style := EBAssetRegistry.enemy_visual_profile(id, enemy.archetype)
		var actor := EBSkinnedRig.new()
		actor.apply_enemy_style(enemy)
		stage.add_child(actor)
		t.expect(enemy.id == id and actor._model_key == style.model and actor._weapon_key == style.weapon and
			actor._shield_key == style.shield and actor._helm_key == style.get("helmet", ""),
			id + ": no silent fallback or duplicate default equipment")
		_check_rig(t, actor, id, seen)
		if id == "iron_warden":
			# Stress every shield with the widest pair of hands.
			for key: String in EBAssetRegistry.SHIELDS:
				actor._mount_shield(key, Color.WHITE)
				_check_shield(t, actor, id + " / " + key)
		actor.free()
	t.expect(seen.size() == EBAssetRegistry.CHARACTERS.size(), "Every imported character is used by an actual loadout")
	if t.failed == failures:
		print("PASS: Equipment geometry (%d skins, %d player bodies x %d weapons, %d enemy loadouts, %d pose/direction cases each)" % [
			seen.size(), bodies.size(), EBAssetRegistry.WEAPONS.size(), ids.size(), POSES.size() + 16])
	return true

static func _relative(n: Node, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while n != root:
		if n is Node3D:
			xf = n.transform * xf
		n = n.get_parent()
	return xf

static func _section(root: Node3D, parent: Node3D, height := 0.0) -> Rect2:
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	var bounds := Rect2()
	var started := false
	for mi: MeshInstance3D in meshes:
		var xf := _relative(mi, parent)
		xf.origin.y -= height
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = xf * arr[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var count := verts.size() if indices.is_empty() else indices.size()
			for i in range(0, count, 3):
				for j in 3:
					var a := verts[i+j if indices.is_empty() else indices[i+j]]
					var k := i + (j+1)%3
					var b := verts[k if indices.is_empty() else indices[k]]
					if (a.y > 0) == (b.y > 0): continue
					var hit := a.lerp(b, -a.y / (b.y - a.y))
					var point := Vector2(hit.x, hit.z)
					bounds = bounds.expand(point) if started else Rect2(point, Vector2.ZERO)
					started = true
	return bounds

static func _check_contact(t: RefCounted, rig: EBSkinnedRig, id: String, holder: Node3D, socket: Node3D, height := 0.0) -> void:
	var cut := _section(holder, socket, height)
	var offset := cut.get_center().length()
	var ratio := cut.size.length() / (sqrt(8.0) * rig._palm_radius)
	t.expect(cut.has_area() and offset < 0.003 and ratio > 0.88 and ratio < 1.12,
		"%s: actual handle %.2f mm off centre, diameter %.1f%% of grip" % [id, offset * 1000, ratio * 100])

static func _check_shield(t: RefCounted, rig: EBSkinnedRig, id: String) -> void:
	var socket := rig.socket_shield_l
	var plate := rig._shield_holder_l.get_child(0) as Node3D
	var handle := rig._shield_holder_l.get_child(1) as MeshInstance3D
	_check_contact(t, rig, id, handle, socket)
	# Find the actual end caps. Their positions must lie between the first
	# and last triangle hit, not just inside a bounding box around the boss.
	var ends: Array[AABB] = [AABB(), AABB()]
	var points: PackedVector3Array = _relative(handle, socket) * handle.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for p in points:
		if p.z < rig._palm_width * 0.68:
			continue
		var k := int(p.y > 0)
		ends[k] = ends[k].expand(p) if ends[k].position.z > 0 else AABB(p, Vector3.ZERO)
	var clearance := INF
	var faces := PackedVector3Array()
	for mesh: MeshInstance3D in plate.find_children("*", "MeshInstance3D", true, false):
		faces.append_array(_relative(mesh, socket) * mesh.mesh.get_faces())
	for p in faces:
		if absf(p.x) < rig._palm_width * 0.55 and absf(p.y) < rig._palm_width * 0.55:
			clearance = minf(clearance, p.z)
	t.expect(clearance > rig._palm_width * 0.55 and clearance < rig._palm_width * 1.2,
		"%s: rear face %.1f mm from left hand centre" % [id, clearance * 1000.0])
	for cap in ends:
		var start := Vector3.UP * cap.get_center().y
		var rear := INF
		var front := -INF
		for i in range(0, faces.size(), 3):
			var hit = Geometry3D.segment_intersects_triangle(start, start + Vector3.BACK, faces[i], faces[i+1], faces[i+2])
			if hit != null:
				rear = minf(rear, hit.z)
				front = maxf(front, hit.z)
		t.expect(rear < cap.end.z and cap.end.z < front,
			"%s: bail ends at %.1f mm, plate spans %.1f–%.1f mm" % [id, cap.end.z*1000, rear*1000, front*1000])

static func _check_crest(t: RefCounted, rig: EBSkinnedRig) -> void:
	var mesh := rig._char_instance.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var arr := mesh.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var stride := int(ids.size() / verts.size())
	var plume := 0
	var bound := 0
	for i in verts.size():
		var p := verts[i]
		if p.y > 1.78 and p.z < -0.12 and absf(p.x) < 0.10:
			plume += 1
			for j in range(i*stride, (i+1)*stride):
				if weights[j] > 0.99 and mesh.skin.get_bind_name(ids[j]) == "Head":
					bound += 1
	t.expect(plume > 0 and bound == plume, "An external helmet replaces the built-in crest with the head")

static func _check_rig(t: RefCounted, rig: EBSkinnedRig, id: String, seen: Dictionary) -> void:
	t.expect(rig.is_inside_tree() and rig.is_visible_in_tree(), id + ": live skeleton")
	var sk := rig._skel
	for frame in 20:
		rig._process(1.0 / 60.0)
	_check_contact(t, rig, id, rig._weapon_holder_r, rig.socket_weapon_r)
	if rig._is_dual_wield:
		_check_contact(t, rig, id + " left", rig._weapon_holder_l, rig.socket_shield_l)
	elif rig.archetype == EBTypes.EnemyArchetype.POLEARM and not rig._has_shield:
		# The palm can be perfectly on-axis but rest on the blade or a ferrule.
		var secondary := rig.socket_weapon_r.to_local(rig.socket_shield_l.global_position)
		_check_contact(t, rig, id + " second grip", rig._weapon_holder_r, rig.socket_weapon_r, secondary.y)
	if not seen.has(rig._model_key):
		seen[rig._model_key] = true
		_check_fingers(t, rig, "RightHand", rig.socket_weapon_r)
		_check_fingers(t, rig, "LeftHand", rig.socket_shield_l)
		for foot: String in ["RightFoot", "LeftFoot"]:
			var rest := rig._skeleton_to_body * sk.get_bone_global_rest(sk.find_bone(foot))
			var posed := rig._bone_local_xform(foot)
			t.expect(absf(posed.origin.y - rest.origin.y * rig._body_scale) < 0.01 and
				posed.basis.y.normalized().dot(rest.basis.y.normalized()) > 0.999, id + ": planted " + foot)
		# Recovering from a thrust used to reverse the entire fist in one frame.
		var worst_turn := 0.0
		for pose: String in ["exec_stab", "idle", "windup", "swing", "staggered", "clash", "idle"]:
			rig.play_pose(pose, 0.4)
			for frame in 22:
				var last := rig.socket_weapon_r.quaternion
				rig._process(1.0 / 60.0)
				worst_turn = maxf(worst_turn, last.angle_to(rig.socket_weapon_r.quaternion))
		t.expect(worst_turn < deg_to_rad(32), "%s: fastest wrist turn %.1f° in one 60 Hz frame" % [id, rad_to_deg(worst_turn)])
	var right := sk.find_bone("RightHand")
	var left := sk.find_bone("LeftHand")
	var max_error := 0.0
	var max_staff_error := 0.0
	var travel := 0.0
	var initial := rig.socket_weapon_r.position
	var worst := ""
	var poses := POSES.duplicate()
	for dir in 8:
		poses.append("windup")
		poses.append("swing")
	var step := 0
	for pose: String in poses:
		rig.play_pose(pose, 0.48, 1 + maxi(0, step - POSES.size()) / 2)
		step += 1
		for frame in 8:
			rig._process(0.05)
			var xf := _relative(sk, rig)
			var expected_r := (xf * sk.get_bone_global_pose(right) * rig._right_grip).orthonormalized()
			var expected_l := (xf * sk.get_bone_global_pose(left) * rig._left_grip).orthonormalized()
			var actual_r := rig.socket_weapon_r.transform
			var actual_l := rig.socket_shield_l.transform
			travel = maxf(travel, initial.distance_to(actual_r.origin))
			if not actual_r.is_finite() or not actual_l.is_finite():
				t.expect(false, id + ": non-finite socket in " + pose)
				return
			var error := maxf(actual_r.origin.distance_to(expected_r.origin), actual_l.origin.distance_to(expected_l.origin))
			error = maxf(error, maxf(actual_r.basis.y.distance_to(expected_r.basis.y), actual_l.basis.y.distance_to(expected_l.basis.y)))
			if error > max_error:
				max_error = error
				worst = pose
			if rig.archetype == EBTypes.EnemyArchetype.POLEARM and not rig._has_shield:
				var local: Vector3 = actual_r.affine_inverse() * actual_l.origin
				max_staff_error = maxf(max_staff_error, Vector2(local.x, local.z).length())
				if local.y < rig._palm_width or local.y > rig.blade_tip.position.y:
					t.expect(false, "%s: second hand outside shaft in %s" % [id, pose])
					return
	t.expect(max_error < 0.001, "%s: grip drift %.3f, pose %s" % [id, max_error, worst])
	t.expect(travel > 0.35, id + ": skeleton actually moved")
	t.expect(max_staff_error < 0.004, "%s: offhand missed pole by %.2f mm" % [id, max_staff_error * 1000])

static func _check_fingers(t: RefCounted, rig: EBSkinnedRig, hand: String, socket: Node3D) -> void:
	var sk := rig._skel
	var mi := rig._char_instance.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var bi := sk.find_bone(hand)
	var bind := -1
	for i in mi.skin.get_bind_count():
		if mi.skin.get_bind_name(i) == hand or mi.skin.get_bind_bone(i) == bi:
			bind = i
			break
	if bind == -1 or not sk.has_meta("grip_width"):
		t.expect(false, "Missing imported grip on " + rig._model_key + " " + hand)
		return
	var xf := socket.transform.affine_inverse() * _relative(sk, rig) * sk.get_bone_global_pose(bi) * mi.skin.get_bind_pose(bind)
	var sectors := {}
	var near := 0
	var samples := 0
	for surface in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ids: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var stride := int(ids.size() / verts.size())
		for j in ids.size():
			if ids[j] != bind or weights[j] < 0.98:
				continue
			var p := xf * verts[j / stride]
			if absf(p.y) > rig._palm_width * 0.52:
				continue
			var radial := Vector2(p.x, p.z)
			if radial.length() > rig._palm_width * 0.56:
				continue
			samples += 1
			sectors[floori((radial.angle() + PI) * 8.0 / TAU) % 8] = true
			if radial.length() < rig._palm_radius * 1.32:
				near += 1
	t.expect(near > 2 and sectors.size() >= 6, "%s %s: %d/%d vertices near grip, %d/8 angular sectors" % [rig._model_key, hand, near, samples, sectors.size()])
