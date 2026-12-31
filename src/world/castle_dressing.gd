extends RefCounted

## Static scenery only. All anchors sit on existing masonry or above the player.
static var _sling: ArrayMesh
static var _perch: ArrayMesh
static var _wheel: ArrayMesh
static var _chains: ArrayMesh

static func _mount(parent: Node3D, mesh: Mesh, material: Material, pos: Vector3) -> void:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	piece.position = pos
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(piece)

static func _ring(inner: float, outer: float, sides: int) -> TorusMesh:
	var ring := TorusMesh.new()
	ring.inner_radius = inner
	ring.outer_radius = outer
	ring.rings = sides
	ring.ring_segments = 5
	return ring

# Interlock alternate links in perpendicular planes; one surface per assembly.
static func _chain(tool: SurfaceTool, start: Vector3, end: Vector3) -> void:
	var link := _ring(0.044, 0.078, 8)
	var axis := start.direction_to(end)
	var across := axis.cross(Vector3.FORWARD).normalized()
	var count := ceili(start.distance_to(end) / 0.17)
	var step := (end - start) / count
	for i in count:
		var x := across if i % 2 == 0 else axis.cross(across)
		var basis := Basis(x, axis.cross(x), step / 0.11)
		tool.append_from(link, 0, Transform3D(basis, start + step * (i + 0.5)))

static func suspend(cage: Node3D) -> void:
	# The import omits the six 2K maps. Use the portcullis metal on both the
	# hinged door and the body; the original GLB and its pivot stay intact.
	for mi: MeshInstance3D in cage.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = EBMaterialsLib.forged_iron()
	if not _sling:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for x in [-0.5, 0.5]:
			for z in [-0.5, 0.5]:
				_chain(tool, Vector3(x, 1.84, z), Vector3(0, 2.84, 0))
		_sling = tool.commit()
	_mount(cage, _sling, EBMaterialsLib.forged_iron(), Vector3.ZERO)

# Both the bridge and the high balcony are visible against the sky. Keep
# the piers outside the parapets and carry their shafts down into the mist.
static func watch_pier(parent: Node3D, top: Vector3) -> void:
	if not _perch:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var y := 0.0
		for section: Vector3 in [Vector3(1.04, 1.04, 0.12), Vector3(0.98, 0.78, 0.17),
				Vector3(0.8, 0.8, 0.09), Vector3(0.70, 0.68, 0.49),
				Vector3(0.78, 0.78, 0.14), Vector3(0.72, 0.94, 11.0)]:
			var course := CylinderMesh.new()
			course.radial_segments = 10
			course.top_radius = section.x
			course.bottom_radius = section.y
			course.height = section.z
			tool.append_from(course, 0, Transform3D(Basis.IDENTITY, Vector3.DOWN * (y + course.height * 0.5)))
			y += course.height
		_perch = tool.commit()
	_mount(parent, _perch, EBMaterialsLib.castle_pillar(), top)

# A pair of wall-mounted winding wheels identifies the lift even when its
# portcullis is down. Neither the wheels nor their chains move with the gate.
static func hoist(parent: Node3D, foot: Vector3) -> void:
	const AXLE_HEIGHT := 4.1
	if not _wheel:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var upright := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
		tool.append_from(_ring(0.75, 0.95, 32), 0, upright)
		var hub := CylinderMesh.new()
		hub.bottom_radius = 0.27
		hub.top_radius = 0.2
		hub.height = 0.32
		hub.radial_segments = 8
		tool.append_from(hub, 0, upright)
		var spoke := BoxMesh.new()
		spoke.size = Vector3(1.58, 0.095, 0.1)
		for i in 4:
			tool.append_from(spoke, 0, Transform3D(Basis(Vector3.BACK, i * PI / 4), Vector3.ZERO))
		var tooth := BoxMesh.new()
		tooth.size = Vector3(0.18, 0.16, 0.14)
		for i in 16:
			var rotation := Basis(Vector3.BACK, i * TAU / 16)
			tool.append_from(tooth, 0, Transform3D(rotation, rotation.y * 0.95))
		_wheel = tool.commit()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for x in [-0.96, 0.96]:
			_chain(tool, Vector3(x, -0.05, 0), Vector3(x, -AXLE_HEIGHT, 0))
		_chains = tool.commit()
	var axle := foot + Vector3.UP * AXLE_HEIGHT
	_mount(parent, _chains, EBMaterialsLib.forged_iron(), axle)
	_mount(parent, _wheel, EBMaterialsLib.dark_gold(), axle)
