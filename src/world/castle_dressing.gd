extends RefCounted

## Static scenery only. All anchors sit on existing masonry or above the player.
static var _sling: ArrayMesh
static var _perch: ArrayMesh
static var _wheel: ArrayMesh
static var _chains: ArrayMesh
static var _pier_bands: ArrayMesh

static func _mount(parent: Node3D, mesh: Mesh, material: Material, pos: Vector3) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	piece.position = pos
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(piece)
	return piece

static func _ring(inner: float, outer: float, sides: int) -> TorusMesh:
	var ring := TorusMesh.new()
	ring.inner_radius = inner
	ring.outer_radius = outer
	ring.rings = sides
	ring.ring_segments = 5
	return ring

## The closed gate is one solid obstacle. A person-sized gap between the
## visible bars suggested a route through it. Batch the denser ironwork
## into one surface and carry its rivets on the same moving body.
static func portcullis(gate: Node3D, width: float, height: float, royal: bool) -> void:
	var iron := SurfaceTool.new()
	iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var studs := SurfaceTool.new()
	studs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := ceili(width / 0.55)
	var shaft := CylinderMesh.new()
	shaft.radial_segments = 8
	shaft.rings = 1
	shaft.top_radius = 0.057
	shaft.bottom_radius = 0.057
	shaft.height = height - 0.2
	var point := CylinderMesh.new()
	point.radial_segments = 4
	point.rings = 1
	point.top_radius = 0.110
	point.bottom_radius = 0.008
	point.height = 0.24
	var rail := BoxMesh.new()
	rail.size = Vector3(width, 0.137, 0.156)
	var stud := BoxMesh.new()
	stud.size = Vector3(0.096, 0.096, 0.20)
	var levels := [0.25, height * 0.25, height * 0.65, height - 0.22]
	for y in levels:
		iron.append_from(rail, 0, Transform3D(Basis.IDENTITY, Vector3.UP * y))
	for i in count:
		var x := width * ((i + 0.5) / count - 0.5)
		iron.append_from(shaft, 0, Transform3D(Basis.IDENTITY, Vector3(x, height * 0.5 + 0.10, 0)))
		iron.append_from(point, 0, Transform3D(Basis.IDENTITY, Vector3(x, 0.12, 0)))
		for y in levels:
			studs.append_from(stud, 0, Transform3D(Basis(Vector3.BACK, PI * 0.25), Vector3(x, y, 0)))
	var grille := MeshInstance3D.new()
	grille.mesh = iron.commit()
	grille.material_override = EBMaterialsLib.forged_iron()
	gate.add_child(grille)
	_mount(gate, studs.commit(), EBMaterialsLib.dark_gold() if royal else EBMaterialsLib.forged_iron(), Vector3.ZERO)

## Keep the masonry core of each plinth visible between narrow bronze bands.
static func pier_bands(parent: Node3D, foot: Vector3) -> void:
	if not _pier_bands:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var band := BoxMesh.new()
		for profile: Vector3 in [Vector3(0.09, 0.16, 1.99), Vector3(0.23, 0.04, 1.94),
				Vector3(1.01, 0.04, 1.94), Vector3(1.15, 0.13, 1.99), Vector3(1.30, 0.06, 1.62)]:
			band.size = Vector3(profile.z, profile.y, profile.z)
			tool.append_from(band, 0, Transform3D(Basis.IDENTITY, Vector3.UP * profile.x))
		band.size = Vector3(0.18, 0.18, 0.055)
		for face in 4:
			var side := Basis(Vector3.UP, face * PI * 0.5)
			for x in [-0.64, 0.0, 0.64]:
				tool.append_from(band, 0, Transform3D(side * Basis(Vector3.BACK, PI * 0.25), side * Vector3(x, 0.62, 0.95)))
		_pier_bands = tool.commit()
	_mount(parent, _pier_bands, EBMaterialsLib.dark_gold(), foot)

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
static func hoist(parent: Node3D, foot: Vector3) -> MeshInstance3D:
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
	return _mount(parent, _wheel, EBMaterialsLib.dark_gold(), axle)
