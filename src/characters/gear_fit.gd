extends RefCounted

const Crest := preload("res://src/characters/helm_crest.gd")

## Geometry shared by the live rig and the shop. In socket coordinates the
## handle runs along +Y, the centre of the closed hand is the origin.
static func weapon(def: Dictionary, length: float, palm_radius := 0.0) -> Transform3D:
	var span: Vector3 = def.tip - def.pommel
	var shaft: Vector3 = def.get("axis", span).normalized()
	var edge: Vector3 = def.get("edge", Vector3.RIGHT)
	if absf(shaft.dot(edge)) > 0.97:
		edge = Vector3.UP
	edge = edge.slide(shaft).normalized()
	var rotation := Basis(edge, shaft, edge.cross(shaft)).transposed()
	var along := length / span.length()
	# Preserve overall length and the blade silhouette. Very large hands get
	# a wrapped grip instead of making the entire blade implausibly wide.
	var across := along
	# Stretching a scythe across the grip would move its outboard cutting
	# point. Keep that head rigid and use the leather wrap for large fists.
	if palm_radius > 0 and not def.has("heel"):
		across = clampf(palm_radius / float(def.radius), along * 0.65, along * 1.20)
	var basis := Basis.from_scale(Vector3(across, along, across)) * rotation
	return Transform3D(basis, -(basis * def.grip_pt))

static func _shield_clearance(def: Dictionary, height: float, palm_width: float) -> float:
	if def.has("curvature"):
		return 0.76 * palm_width # The domed buckler has no straps.
	# Only the middle fifth of the back is clear of carrying straps.
	# Stand the plate farther off the grip when the fist overlaps them.
	return 0.76 * palm_width + maxf(0.0, palm_width - 0.20 * height)

static func shield(def: Dictionary, height: float, palm_width: float) -> Transform3D:
	var scale := height / float(def.raw_h)
	var basis := Basis(Vector3.RIGHT, deg_to_rad(def.tilt_x)) * scale
	var seat := Vector3.BACK * (_shield_clearance(def, height, palm_width) - float(def.back) * scale)
	var center: Vector3 = def.get("center", Vector3.UP * float(def.raw_h) * 0.5)
	return Transform3D(basis, seat - basis * center)

static func helmet(def: Dictionary, height: float, trim := "") -> Node3D:
	var shell: Dictionary = EBAssetRegistry.HELMETS[def.shell] if def.has("shell") else def
	var inst := (load(shell.path) as PackedScene).instantiate() as Node3D
	inst.scale = Vector3.ONE * (height / float(shell.raw_h))
	if def.has("shell"):
		# Fit the open nasal cap or cut-down horned crest over a closed shell.
		var crest := (load(def.path) as PackedScene).instantiate() as Node3D
		crest.scale = Vector3.ONE * float(def.crest_scale)
		crest.position = def.crest_position
		inst.add_child(crest)
	Crest.mount(inst, shell, trim)
	return inst

## Only the unarmed armor inspector needs relaxed fingers. Patch a private
## mesh once on selection; the packed scene used by live actors stays closed.
static func relax_hands(body: Node3D) -> void:
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if not mi.has_meta("relaxed_hands"):
			continue
		var patches: Array = mi.get_meta("relaxed_hands")
		var display := ArrayMesh.new()
		for surface in mi.mesh.get_surface_count():
			var patch: Dictionary = patches[surface]
			var arrays := mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var stride := int(weights.size() / verts.size())
			var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
			for k in patch.indices.size():
				var i: int = patch.indices[k]
				verts[i] = patch.positions[k]
				normals[i] = patch.normals[k]
				for j in stride:
					weights[i*stride+j] = patch.weights[k*stride+j]
				if not patch.tangents.is_empty():
					for j in 4:
						tangents[i*4+j] = patch.tangents[k*4+j]
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_WEIGHTS] = weights
			if not tangents.is_empty():
				arrays[Mesh.ARRAY_TANGENT] = tangents
			display.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			display.surface_set_material(surface, mi.mesh.surface_get_material(surface))
		mi.mesh = display

## The bar follows the hand, but the returns must reach the shield itself.
## A fixed length in palm units floats on small hands and pierces thin
## shields on giants. Share meshes between actors with the same proportions.
static var _bails: Dictionary[Vector2, ArrayMesh] = {}

static func shield_grip(def: Dictionary, height: float, palm_width: float) -> MeshInstance3D:
	var plane: Vector2 = def.mount
	# Larger gauntlets put the bail further down the dome, not just further
	# apart. Use the actual return radius from _build_bail in shield heights.
	var radius := 0.68 * palm_width / height
	plane.x -= float(def.get("curvature", 0.0)) * radius * radius
	plane.x = (_shield_clearance(def, height, palm_width) + plane.x * height) / palm_width
	if not _bails.has(plane):
		_bails[plane] = _build_bail(plane)
	var handle := MeshInstance3D.new()
	handle.mesh = _bails[plane]
	handle.scale = Vector3.ONE * palm_width
	handle.material_override = EBMaterialsLib.forged_iron()
	return handle

static func _build_bail(plane: Vector2) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rod := CylinderMesh.new()
	rod.radial_segments = 16
	rod.rings = 1
	rod.top_radius = 0.19
	rod.bottom_radius = 0.19
	rod.height = 1.56
	tool.append_from(rod, 0, Transform3D.IDENTITY)
	rod.top_radius = 0.15
	rod.bottom_radius = 0.17
	for y: float in [-0.68, 0.68]:
		var end := plane.x + y * plane.y
		rod.height = end + 0.07
		tool.append_from(rod, 0, Transform3D(Basis(Vector3.RIGHT, PI/2), Vector3(0, y, (end - 0.07) * 0.5)))
	return tool.commit()

static var _wrap: ArrayMesh

## A leather winding for giant fists. Only the bore changes size, never the
## blade or hammer head. Tuck the tapered ends into the original handle.
static func grip_wrap() -> ArrayMesh:
	if _wrap:
		return _wrap
	const SIDES := 20
	const ROWS := 54
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color("543320")
	leather.vertex_color_use_as_albedo = true
	leather.roughness = 0.71
	tool.set_material(leather)
	for row in ROWS + 1:
		var t := row / float(ROWS)
		var taper := smoothstep(0.0, 0.092, minf(t, 1.0 - t))
		for i in SIDES:
			var a := TAU * i / SIDES
			var seam := pow(0.5 + 0.5 * cos(t * TAU * 9.0 - a), 4.0)
			var r := lerpf(0.54, 1.04 - 0.06 * seam, taper)
			tool.set_color(Color.WHITE.darkened(0.45 * seam))
			tool.add_vertex(Vector3(r * cos(a), (t - 0.5) * 1.20, r * sin(a)))
			if row > 0:
				var b := (row - 1) * SIDES + i
				var c := (row - 1) * SIDES + (i + 1) % SIDES
				for idx in [b, c, b + SIDES, c, c + SIDES, b + SIDES]:
					tool.add_index(idx)
	tool.generate_normals()
	_wrap = tool.commit()
	return _wrap

static func instance_material(mi: MeshInstance3D, surface: int) -> StandardMaterial3D:
	# In 4.8, MeshInstance3D releases surface overrides before VisualInstance3D
	# finishes updating renderer dependencies. Keep each private material alive
	# for exactly the lifetime of its owning node, including same-frame swaps.
	var key := StringName("_eb_finish_%d" % surface)
	if mi.has_meta(key):
		return mi.get_meta(key) as StandardMaterial3D
	var source := mi.mesh.surface_get_material(surface) as StandardMaterial3D
	if not source:
		return null
	var mat := source.duplicate() as StandardMaterial3D
	mi.set_meta(key, mat)
	mi.set_surface_override_material(surface, mat)
	return mat

static func finish(item: Node3D, tint: Color, glow: Color, intensity := 0.14) -> void:
	for mi: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh:
			continue
		for surface in mi.mesh.get_surface_count():
			var source := mi.mesh.surface_get_material(surface) as StandardMaterial3D
			if not source:
				continue
			var mat := instance_material(mi, surface)
			mat.albedo_color = source.albedo_color * tint.lerp(Color.WHITE, 0.43)
			mat.roughness = maxf(0.34, source.roughness)
			mat.rim_enabled = true
			mat.rim = 0.30
			mat.rim_tint = 0.55
			mat.emission_enabled = glow.a > 0.0 or source.emission_enabled
			mat.emission = glow if glow.a > 0.0 else source.emission
			mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			mat.emission_energy_multiplier = intensity if glow.a > 0.0 else source.emission_energy_multiplier
