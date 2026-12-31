@tool
extends EditorScenePostImport

## Authoring fixes for specific CC0 meshes, before they are shared by the
## equipment viewer and the two in-game hands. The source GLBs stay intact.
## Centre, shaft direction, inner/outer falloff (source units), radius factor,
## optional extra length of straight grip towards the head for the second hand.
const TAPER := {
	"wooden_training_sword": [Vector3(-0.271, 0.131, 0), Vector3(0.602, 0.799, 0), 0.072, 0.122, 0.67],
	"chaos_katana": [Vector3(-0.335, 0.136, 0), Vector3(0.805, 0.594, 0), 0.074, 0.125, 0.66],
	"dragon_fossil_blade": [Vector3(0, 0.053, -0.404), Vector3.BACK, 0.070, 0.120, 0.72],
	"boss_war_hammer": [Vector3(0.001, 0.344, 0.144), Vector3(0, 0.85, -0.526), 0.135, 0.245, 0.62],
	"dark_knight_halberd": [Vector3(0.342, 0.625, 0), Vector3(-0.454, 0.891, 0), 0.180, 0.52, 0.70, 0.34],
	"divine_lightning_spear": [Vector3(0, 0.64, -0.033), Vector3.UP, 0.25, 0.47, 0.72],
	"holy_war_halberd": [Vector3(0.305, 0.553, 0), Vector3(-0.341, 0.940, 0), 0.16, 0.39, 0.64],
}

func _post_import(scene: Node) -> Object:
	var key := get_source_file().get_file().get_basename()
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var result := ImporterMesh.new()
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			if key == "warlord_draconic_helm" or key == "divine_lightning_spear":
				arr = _isolate_part(arr, key)
			if TAPER.has(key):
				_shape_handle(arr, TAPER[key])
			result.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, mi.mesh.surface_get_material(s), mi.mesh.surface_get_name(s))
		result.generate_lods(25.0, 60.0, [])
		mi.mesh = result.get_mesh()
	return scene

func _isolate_part(arr: Array, key: String) -> Array:
	var src: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, idx.size(), 3):
		var center := (src[idx[i]] + src[idx[i+1]] + src[idx[i+2]]) / 3.0
		if key == "warlord_draconic_helm":
			# The distributed mesh includes an entire suit below the gorget.
			if center.y < 0.362 or (center.y < 0.387 and (absf(center.x) > 0.052 or center.z < -0.046)):
				continue
		elif center.y < 1.12 and center.z > 0.029:
			# A crossed display pair. Keep one shaft and the forked crown.
			continue
		for j in 3:
			var vi := idx[i+j]
			var v := src[vi]
			if key == "warlord_draconic_helm":
				v.y = maxf(0.0, v.y - 0.362)
			surface.set_normal(arr[Mesh.ARRAY_NORMAL][vi])
			surface.set_uv(arr[Mesh.ARRAY_TEX_UV][vi])
			surface.add_vertex(v)
	surface.index()
	surface.generate_tangents()
	return surface.commit_to_arrays()

func _shape_handle(arr: Array, fit: Array) -> void:
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
	var axis: Vector3 = fit[1].normalized()
	for i in verts.size():
		var offset: Vector3 = verts[i] - fit[0]
		var h := offset.dot(axis)
		if h > 0.0 and fit.size() > 5:
			h = maxf(0.0, h - float(fit[5]))
		if absf(h) >= fit[3]:
			continue
		var span: float = fit[3] - fit[2]
		var t := clampf((absf(h) - fit[2]) / span, 0, 1)
		var scale := lerpf(fit[4], 1.0, smoothstep(0.0, 1.0, t))
		var slope: float = signf(h) * (1.0 - fit[4]) * 6.0 * t * (1.0 - t) / span
		var radial := offset.slide(axis)
		verts[i] += radial * (scale - 1.0)
		var n := normals[i].slide(axis) / scale
		normals[i] = (n + axis * (normals[i].dot(axis) - slope * n.dot(radial))).normalized()
		var tangent := Vector3(tangents[4*i], tangents[4*i+1], tangents[4*i+2])
		tangent = (tangent.slide(axis) * scale + (axis + radial * slope) * tangent.dot(axis)).normalized()
		for k in 3:
			tangents[4*i+k] = tangent[k]
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TANGENT] = tangents
