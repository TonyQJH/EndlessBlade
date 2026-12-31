@tool
extends EditorScenePostImport

## These skins end at the wrists. Bake a power grip once, in bind space,
## keeping the original fingers, UVs and materials. No CPU skinning in game.
## Measurements in the hand's local axes: finger length (m), thumb direction
## in XZ, four-finger centre and span (fractions of length), fist width (m),
## existing curl to subtract, and (for recessed gloves) a depth correction.
const HANDS := {
	"knight_gothic":              [0.248, Vector2(-0.85, 0.52), -0.06, 0.52, 0.112, 0.07],
	"guard_captain":              [0.176, Vector2(0.22, 0.97), 0.03, 0.47, 0.093, 0.03],
	"inquisitor":                 [0.176, Vector2(0.52, 0.86), 0.04, 0.44, 0.088, -0.03],
	"demon_brute":                [0.399, Vector2(-0.63, -0.77), -0.07, 0.69, 0.225, 0.25],
	"demon_wraith":               [0.214, Vector2(-1, 0), 0.00, 0.47, 0.100, 0.04],
	"man_at_arms":                [0.232, Vector2(-0.99, 0.13), 0.02, 0.50, 0.103, 0.04],
	"skeleton_warrior_rigged":    [0.255, Vector2(-0.87, 0.50), -0.10, 0.51, 0.115, 0.18],
	"stone_golem_rigged":         [0.525, Vector2(-0.91, -0.40), -0.10, 0.71, 0.301, -0.09],
	"dragonkin_rigged":           [0.335, Vector2(-0.14, 0.99), 0.13, 0.39, 0.125, 0.15],
	"robot_mech_rigged":          [0.181, Vector2(-0.75, -0.66), -0.11, 0.73, 0.120, -0.04, 0.075],
	"armored_knight_gold_rigged": [0.214, Vector2(-0.89, -0.45), -0.09, 0.60, 0.106, 0.06, 0.21],
}

# In the grip frame: +Y runs along the handle, +Z wrist to knuckles.
# Mirror only the palm (X) for the left hand; keep both rotations proper.
const CENTRE := Vector3(0.36, 0.0, 0.89)
const HANDLE_RADIUS := 0.19
const ARMOR_BODIES := ["man_at_arms", "guard_captain", "knight_gothic", "armored_knight_gold_rigged"]

func _post_import(scene: Node) -> Object:
	var key := get_source_file().get_file().get_basename()
	var profile: Array = HANDS[key]
	var sk := scene.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var xf := Transform3D.IDENTITY
	var node: Node = sk
	while node != scene:
		if node is Node3D:
			xf = node.transform * xf
		node = node.get_parent()

	var width: float = profile[4]
	sk.set_meta("grip_width", width)
	sk.set_meta("grip_radius", width * HANDLE_RADIUS)
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh or not mi.skin:
			continue
		var skin := mi.skin
		var bind := {}
		for i in skin.get_bind_count():
			var name: StringName = skin.get_bind_name(i)
			if name == &"":
				name = sk.get_bone_name(skin.get_bind_bone(i))
			bind[String(name)] = i
		if key == "demon_wraith":
			_rebind_arms(sk, skin, bind, xf)

		var hands := {}
		for side: int in [1, -1]:
			var name := "RightHand" if side == 1 else "LeftHand"
			var index: int = bind[name]
			var u: Vector2 = profile[1].normalized()
			var thumb := Vector3(u.x * side, 0.0, u.y)
			var axes := Basis(thumb.cross(Vector3.UP), thumb, Vector3.UP)
			var units := (xf * sk.get_bone_global_rest(sk.find_bone(name))).basis.y.length()
			var frame := Transform3D(axes, Vector3.ZERO)
			frame.origin = axes * Vector3(CENTRE.x * side, 0, CENTRE.z) * (width / units)
			sk.set_meta("grip_r" if side == 1 else "grip_l", frame)
			var local := Transform3D(axes.transposed() * units, Vector3.ZERO) * skin.get_bind_pose(index)
			hands[index] = [local, local.affine_inverse(), side]

		var result := ImporterMesh.new()
		var relaxed := []
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			if key == "demon_wraith":
				_separate_wings(arrays, bind)
			elif key == "armored_knight_gold_rigged":
				_bind_crest(arrays, bind["Head"])
			var patch := {}
			if key in ARMOR_BODIES:
				# Preserve only the edited vertices for the unarmed shop mannequin.
				# No second full body or per-frame morph target in combat.
				patch = {"indices": PackedInt32Array(), "positions": PackedVector3Array(),
					"normals": PackedVector3Array(), "tangents": PackedFloat32Array(), "weights": PackedFloat32Array()}
				relaxed.append(patch)
			_curl_surface(arrays, hands, profile, patch)
			result.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mi.mesh.surface_get_material(surface), mi.mesh.surface_get_name(surface))
		# Recompute index LODs *after* changing shape, never reuse open-hand shadows.
		result.generate_lods(25.0, 60.0, [])
		mi.mesh = result.get_mesh()
		if not relaxed.is_empty():
			mi.set_meta("relaxed_hands", relaxed)
	return scene

func _curl_surface(arrays: Array, hands: Dictionary, profile: Array, patch: Dictionary) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var stride := int(ids.size() / verts.size())
	var length: float = profile[0]
	var fingers := {}
	for i in verts.size():
		var start := i * stride
		for j in range(start, start + stride):
			if weights[j] < 0.08 or not hands.has(ids[j]):
				continue
			var data: Array = hands[ids[j]]
			var local: Transform3D = data[0]
			var back: Transform3D = data[1]
			var p := local * verts[i]
			if p.z <= 0.0 or p.z > length * 1.18:
				continue
			if not patch.is_empty():
				patch.indices.append(i)
				patch.positions.append(verts[i])
				patch.normals.append(normals[i])
				patch.weights.append_array(weights.slice(start, start + stride))
				if not tangents.is_empty():
					patch.tangents.append_array(tangents.slice(i*4, i*4+4))
			var side: int = data[2]
			var bent := _grasp(p, profile, side)
			verts[i] = back * bent
			if p.z > length * 0.32:
				fingers[i] = ids[j]
			# Keep the palm rigid on the hand bone. Only the wrist blends to the sleeve.
			var lock := smoothstep(0.03, 0.34, p.z / length)
			for wi in range(start, start + stride):
				weights[wi] = lerpf(weights[wi], 1.0 if wi == j else 0.0, lock)
			# Transport the tangent frame too, so knuckle highlights follow the curl.
			var eps := length * 0.0005
			var jac := Basis(
				_grasp(p + Vector3.RIGHT * eps, profile, side) - bent,
				_grasp(p + Vector3.UP * eps, profile, side) - bent,
				_grasp(p + Vector3.BACK * eps, profile, side) - bent
			) * (1.0 / eps)
			jac = back.basis * jac * local.basis
			if absf(jac.determinant()) > 0.0001:
				normals[i] = (jac.inverse().transposed() * normals[i]).normalized()
				if not tangents.is_empty():
					var t := Vector3(tangents[4*i], tangents[4*i+1], tangents[4*i+2])
					t = (jac * t).slide(normals[i]).normalized()
					for k in 3:
						tangents[4*i+k] = t[k]
			break
	_relax_fingers(verts, arrays[Mesh.ARRAY_INDEX], fingers, hands, profile[4], normals, tangents)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_NORMAL] = normals
	if not tangents.is_empty():
		arrays[Mesh.ARRAY_TANGENT] = tangents

## Smooth the knuckle-to-thumb transition across triangles, welding UV seam
## duplicates for the calculation only. Keep the handle bore open afterwards.
func _relax_fingers(verts: PackedVector3Array, indices: PackedInt32Array, fingers: Dictionary, hands: Dictionary, width: float, normals: PackedVector3Array, tangents: PackedFloat32Array) -> void:
	var weld := {}
	var group := {}
	var edges := {}
	var faces := PackedInt32Array()
	for i: int in fingers:
		var key := verts[i].snappedf(0.00001)
		if not weld.has(key):
			weld[key] = i
			edges[i] = []
		group[i] = weld[key]
	for j in range(0, indices.size(), 3):
		if not (fingers.has(indices[j]) or fingers.has(indices[j+1]) or fingers.has(indices[j+2])):
			continue
		faces.append(j)
		for k in 3:
			var a := indices[j+k]
			var b := indices[j+(k+1)%3]
			if group.has(a) and group.has(b):
				edges[group[a]].append(group[b])
				edges[group[b]].append(group[a])
	for pass_id in 3:
		var relaxed := {}
		for i: int in edges:
			var neighbours: Array = edges[i]
			if neighbours.is_empty():
				continue
			var sum := Vector3.ZERO
			for n: int in neighbours:
				sum += verts[n]
			var data: Array = hands[fingers[i]]
			var p: Vector3 = data[0] * verts[i].lerp(sum / neighbours.size(), 0.42)
			var anchor := Vector2(CENTRE.x * float(data[2]), CENTRE.z) * width
			var v := Vector2(p.x, p.z) - anchor
			if v.length() < HANDLE_RADIUS * width * 0.96:
				v = anchor + v.normalized() * (HANDLE_RADIUS * width * 0.96)
				p.x = v.x
				p.z = v.y
			relaxed[i] = data[1] * p
		for i: int in group:
			verts[i] = relaxed.get(group[i], verts[i])

	# The nonlinear curl changes the planes of the small, often very thin
	# finger triangles. Rebuild their shading frame after the final relaxation.
	var summed := {}
	for j in faces:
		var a := verts[indices[j]]
		var face := (verts[indices[j+2]] - a).cross(verts[indices[j+1]] - a)
		for k in 3:
			var idx := indices[j+k]
			if group.has(idx):
				var key: int = group[idx]
				summed[key] = summed.get(key, Vector3.ZERO) + face
	for i: int in group:
		var normal: Vector3 = summed.get(group[i], Vector3.ZERO).normalized()
		if normal.is_zero_approx():
			continue
		normals[i] = normal
		if not tangents.is_empty():
			var axis := Vector3(tangents[4*i], tangents[4*i+1], tangents[4*i+2]).slide(normal).normalized()
			for k in 3:
				tangents[4*i+k] = axis[k]

func _grasp(p: Vector3, profile: Array, side: int) -> Vector3:
	var length: float = profile[0]
	var width: float = profile[4]
	var t := p.z / length
	var lateral: float = (p.y / length - profile[2]) / profile[3]
	var depth: float = (p.x * side / length - profile[5] * smoothstep(0.38, 0.96, t)) / profile[3]
	if profile.size() > 6:
		depth += profile[6] * smoothstep(0.2, 0.45, t)
	var angle := maxf(0.0, t - 0.43) * 7.05
	var radius := CENTRE.x - 0.183 * tanh(depth * 6.2)
	var thumb := smoothstep(0.47, 0.68, lateral) * (1.0 - smoothstep(0.61, 0.76, t))
	if profile == HANDS.stone_golem_rigged:
		# This hand has four separate stone digits. The little finger ends
		# at 81% of the middle finger's reach; curl it sooner. Keep the
		# index knuckle out of the thumb blend and preserve the chunky pads.
		var distal := smoothstep(0.52, 0.76, t)
		angle += distal * (0.31 + 0.83 * (1.0 - smoothstep(-0.34, -0.26, lateral)))
		thumb = smoothstep(0.575, 0.70, lateral)
		lateral -= distal * 0.026 * sin(lateral * TAU / 0.28)
		radius = 0.37 - 0.20 * tanh(depth * 8.8)
	var q := Vector3(
		CENTRE.x - radius * cos(angle),
		lateral * (1.0 - 0.13 * smoothstep(0.54, 0.94, t)),
		CENTRE.z * minf(1.0, t / 0.43) + radius * sin(angle)
	)
	# The thumb opposes the four fingers. Sweep from the wrist over the index.
	var wrap := smoothstep(0.18, 0.77, t)
	var opposed := Vector3(0.04 + 0.74 * wrap + 0.12 * tanh(depth * 4.0),
		0.40 + (lateral - 0.60) * 0.63 - 0.29 * wrap,
		0.18 + 0.92 * wrap + 0.10 * tanh(depth * 4.0))
	if thumb > 0:
		# Keep the thumb web on the wrist side. Shortest-arc interpolation
		# switches sides at PI and produces long spikes through the shaft.
		var a := Vector2(q.x - CENTRE.x, q.z - CENTRE.z)
		var b := Vector2(opposed.x - CENTRE.x, opposed.z - CENTRE.z)
		var start := a.angle() if t < 0.43 else -PI - angle
		var arc := Vector2.from_angle(lerpf(start, b.angle(), thumb)) * lerpf(a.length(), b.length(), thumb)
		q = Vector3(CENTRE.x + arc.x, lerpf(q.y, opposed.y, thumb), CENTRE.z + arc.y)
	# Keep skin outside the grip bore, except for a small contact allowance.
	var radial := Vector2(q.x - CENTRE.x, q.z - CENTRE.z)
	if radial.length() < HANDLE_RADIUS * 0.94:
		radial = radial.normalized() * HANDLE_RADIUS * 0.94
		q.x = radial.x + CENTRE.x
		q.z = radial.y + CENTRE.z
	q.x *= side
	return p.lerp(q * width, smoothstep(0.0, 0.32, t))

# The gold knight's built-in plume was skinned to the neck. Its long tail
# survived a helmet swap and stuck through the new shell. Follow the head
# down the back of the plume, fading out over the collar and pauldrons.
func _bind_crest(arrays: Array, head: int) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride := int(ids.size() / verts.size())
	for i in verts.size():
		var p := verts[i]
		if p.y < 1.50 or absf(p.x) > 0.17:
			continue
		var tail := smoothstep(0.142, 0.181, -p.z) * smoothstep(1.50, 1.535, p.y)
		var lock := maxf(tail, smoothstep(1.655, 1.73, p.y)) * (1.0 - smoothstep(0.125, 0.17, absf(p.x)))
		if lock <= 0.0:
			continue
		var start := i * stride
		var target := start
		for j in range(start, start + stride):
			if ids[j] == head:
				target = j
				break
			if weights[j] < weights[target]:
				target = j
		ids[target] = head
		for j in range(start, start + stride):
			weights[j] = lerpf(weights[j], 1.0 if j == target else 0.0, lock)
	arrays[Mesh.ARRAY_BONES] = ids
	arrays[Mesh.ARRAY_WEIGHTS] = weights

# This particular winged source has the right wrist on the opposite shoulder
# and the left palm weighted to the wing. Restore the chain and its inverse binds
# in model space before applying the same hand treatment as the other skins.
func _rebind_arms(sk: Skeleton3D, skin: Skin, bind: Dictionary, xf: Transform3D) -> void:
	for side: int in [-1, 1]:
		var prefix := "Right" if side < 0 else "Left"
		var joints := [Vector3(0.155 * side, 1.355, 0.045), Vector3(0.336 * side, 1.202, 0.068),
			Vector3(0.526 * side, 1.102, 0.166), Vector3(0.644 * side, 0.931, 0.224)]
		for k in 3:
			var name: String = prefix + ["Arm", "ForeArm", "Hand"][k]
			var idx := sk.find_bone(name)
			var dir: Vector3 = (joints[k+1] - joints[k]).normalized()
			var x := (Vector3.BACK * side).slide(dir).normalized()
			var rest := Transform3D(Basis(x, dir, x.cross(dir)), xf.affine_inverse() * joints[k])
			sk.set_bone_rest(idx, sk.get_bone_global_rest(sk.get_bone_parent(idx)).affine_inverse() * rest)
			skin.set_bind_pose(bind[name], (xf * rest).affine_inverse())
	sk.reset_bone_poses()

func _separate_wings(arrays: Array, bind: Dictionary) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride := int(ids.size() / verts.size())
	var arm_joints := []
	for prefix: String in ["Right", "Left"]:
		for part: String in ["Arm", "ForeArm", "Hand"]:
			arm_joints.append(bind[prefix + part])
	for i in verts.size():
		var p := verts[i]
		var x := absf(p.x)
		var prefix := "Right" if p.x < 0 else "Left"
		var start := i * stride
		if x < 0.135 or p.y < 0.82 or p.y > 1.43 or p.z < 0.018 or x > 0.68:
			for j in range(start, start + stride):
				if ids[j] in arm_joints:
					ids[j] = bind["Spine"]
			continue
		var joint := "ForeArm" if x >= 0.42 else "Arm"
		var end := "Hand" if x >= 0.42 else "ForeArm"
		var t := smoothstep(0.49, 0.55, x) if x >= 0.42 else smoothstep(0.29, 0.38, x)
		if x < 0.195:
			joint = "Spine"
			end = "Arm"
			t = smoothstep(0.135, 0.195, x)
		ids[start] = bind[prefix + joint] if joint != "Spine" else bind[joint]
		ids[start+1] = bind[prefix + end]
		weights[start] = 1.0 - t
		weights[start+1] = t
		for j in range(start + 2, start + stride):
			weights[j] = 0.0
	arrays[Mesh.ARRAY_BONES] = ids
	arrays[Mesh.ARRAY_WEIGHTS] = weights
