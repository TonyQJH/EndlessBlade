extends RefCounted

## The same castings appear on the two landings and on the moving car.
## None of this metalwork is a second floor or a physics obstacle.
const Dressing := preload("res://src/world/castle_dressing.gd")
enum Route { CROWN, SHRINE, CELLS, SLUICE, WELL, PASSAGE }

static var _decks: Dictionary[int, ArrayMesh] = {}
static var _rails: Dictionary[int, ArrayMesh] = {}
static var _yokes: Dictionary[int, ArrayMesh] = {}
static var _bays: Dictionary[int, ArrayMesh] = {}

static func route(id: String) -> int:
	match id:
		"portal_elevator_up", "portal_return": return Route.CROWN
		"portal_to_altar", "portal_altar_up": return Route.SHRINE
		"portal_dungeon_up": return Route.CELLS
		"portal_waterlift", "portal_waterlift_back": return Route.SLUICE
		"portal_well": return Route.WELL
		_: return Route.PASSAGE

static func bearing(id: String) -> float:
	match id:
		"portal_to_altar", "portal_return": return PI * 0.5
		"portal_waterlift_back": return -0.22
		"portal_altar_up": return PI
		_: return 0.0

const RETURN_TRIP := {
	"portal_to_altar": "portal_altar_up", "portal_altar_up": "portal_to_altar",
	"portal_elevator_up": "portal_return", "portal_return": "portal_elevator_up",
	"portal_waterlift": "portal_waterlift_back", "portal_waterlift_back": "portal_waterlift",
}

static func landing(id: String, destination: Vector3) -> Vector3:
	return destination + Vector3.BACK * 1.16 if id == "portal_dungeon_up" else destination

static func mount(parent: Node3D, mesh: Mesh, at := Vector3.ZERO) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	obj.mesh = mesh
	obj.position = at
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(obj)
	return obj

static func install(parent: Node3D, id: String, destination: Vector3) -> Node3D:
	var kind := route(id)
	if kind in [Route.WELL, Route.PASSAGE]:
		return null
	var root := Node3D.new()
	root.name = "Landing"
	parent.add_child(root)
	var floor_y := -0.30 if id == "portal_elevator_up" else -0.20
	var car := mount(root, deck(kind), Vector3.UP * floor_y)
	car.rotation.y = bearing(id)
	mount(car, rails(kind))
	if kind == Route.CELLS:
		# The receiving sill sits below the follow camera, with no bars
		# between the viewer and the character walking off the platform.
		var foot := landing(id, destination) - Vector3.UP * 0.1
		var sill := mount(root, deck(kind), root.to_local(foot))
		sill.scale = Vector3(0.82, 1.0, 0.82)
	return root

## Bake by material, not by bolt, bar or chain link. Only mechanical parts
## with independent motion get a transform of their own.
class Casting:
	var tools: Dictionary[Material, SurfaceTool] = {}

	func surface(mat: Material) -> SurfaceTool:
		if not tools.has(mat):
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[mat] = tool
		return tools[mat]

	func box(mat: Material, at: Vector3, size: Vector3, axes := Basis.IDENTITY) -> void:
		var part := BoxMesh.new()
		part.size = size
		surface(mat).append_from(part, 0, Transform3D(axes, at))

	func drum(mat: Material, at: Vector3, radius: float, high: float, sides := 12) -> void:
		var part := CylinderMesh.new()
		part.radial_segments = sides
		part.rings = 0
		part.top_radius = radius
		part.bottom_radius = radius
		part.height = high
		surface(mat).append_from(part, 0, Transform3D(Basis.IDENTITY, at))

	func ring(mat: Material, y: float, radius: float, gauge: float, sides := 48) -> void:
		var part := TorusMesh.new()
		part.rings = sides
		part.ring_segments = 6
		part.inner_radius = radius - gauge
		part.outer_radius = radius + gauge
		surface(mat).append_from(part, 0, Transform3D(Basis.IDENTITY, Vector3.UP * y))

	func finish() -> ArrayMesh:
		var result := ArrayMesh.new()
		for mat: Material in tools:
			tools[mat].commit(result)
			result.surface_set_material(result.get_surface_count() - 1, mat)
		return result

static func light_color(kind: int) -> Color:
	match kind:
		Route.SHRINE: return Color("#7fe8ff")
		Route.SLUICE: return Color("#54c5ea")
		Route.WELL: return Color("#83bedc")
		Route.CELLS: return Color("#eb9e57")
		_: return Color("#ffcd76")

static func deck(kind: int) -> ArrayMesh:
	if not _decks.has(kind):
		var work := Casting.new()
		var gold := EBMaterialsLib.dark_gold()
		var steel := EBMaterialsLib.forged_iron()
		var oak := EBMaterialsLib.dark_wood()
		var light := EBMaterialsLib.emissive_mat(light_color(kind), 0.72)
		var radius := 1.85 if kind == Route.CROWN else 1.33
		var sectors := 8 if kind == Route.SHRINE else 12
		var sides := 48 if kind == Route.CROWN else sectors
		work.drum(steel, Vector3.DOWN * 0.13, radius, 0.30, sides)
		work.drum(gold, Vector3.DOWN * 0.16, radius + 0.022, 0.06, sides)
		work.drum(oak if kind == Route.CELLS else EBMaterialsLib.throne_marble(),
			Vector3.UP * 0.018, radius - 0.13, 0.03, sides)
		work.ring(gold, 0.026, radius - 0.08, 0.041, sides)
		work.ring(light, 0.04, radius - 0.24, 0.013, sides)
		work.ring(gold, 0.037, 0.46, 0.024)
		work.drum(steel, Vector3.UP * 0.04, 0.35, 0.022, sectors)
		for i in sectors:
			var a := Basis(Vector3.UP, TAU * i / sectors)
			var spoke := gold if i % 2 == 0 else steel
			work.box(spoke, a * Vector3(0, 0.043, (radius + 0.20) * 0.5),
				Vector3(0.046, 0.022, radius - 0.75), a)
			work.drum(spoke, a * Vector3(0, 0.048, radius - 0.16), 0.044, 0.025, 6)
			var chevron := a * Basis(Vector3.UP, PI / 4)
			work.box(light, a * Vector3(0, 0.059, 0.44), Vector3(0.072, 0.012, 0.072), chevron)
		_decks[kind] = work.finish()
	return _decks[kind]

static func rails(kind: int) -> ArrayMesh:
	if not _rails.has(kind):
		var work := Casting.new()
		var steel := EBMaterialsLib.forged_iron()
		var gold := EBMaterialsLib.dark_gold()
		var lamp := EBMaterialsLib.emissive_mat(light_color(kind), 1.46)
		var half := 1.36 if kind == Route.CROWN else 1.05
		var z := -0.84 if kind == Route.CROWN else -0.64
		for side: float in [-1.0, 1.0]:
			var base := Vector3(half * side, 0.0, z)
			work.drum(steel, base + Vector3.UP * 1.34, 0.076, 2.69, 8)
			for h: float in [0.17, 0.86, 2.42, 2.66]:
				work.drum(gold, base + Vector3.UP * h, 0.122, 0.095, 8)
			work.drum(lamp, base + Vector3.UP * 2.54, 0.096, 0.16, 8)
			Dressing._chain(work.surface(steel), base + Vector3.UP * 2.70, base + Vector3.UP * 5.16)
			for h: float in [0.36, 0.87]:
				work.box(steel, base + Vector3(0, h, -z * 0.65), Vector3(0.059, 0.068, -z * 1.34))
			work.drum(steel, Vector3(base.x, 0.5, -z * 0.30), 0.049, 0.89, 8)
			work.drum(gold, Vector3(base.x, 0.94, -z * 0.30), 0.08, 0.088, 8)
		for h: float in [0.22, 0.87]:
			work.box(gold if h == 0.87 else steel, Vector3(0, h, z), Vector3(half * 2.0, 0.082, 0.09))
		for i in range(-4, 5):
			var tall := kind == Route.CELLS and absi(i) >= 2
			work.box(steel, Vector3(i * half / 5.0, 1.35 if tall else 0.55, z),
				Vector3(0.042, 2.25 if tall else 0.64, 0.042))
		_rails[kind] = work.finish()
		# The yoke slides along the suspending chains. At a stop it
		# retracts clear of the tight follow camera behind the passenger.
		var yoke := Casting.new()
		yoke.box(steel, Vector3(0, 2.48, z), Vector3(half * 2.0, 0.082, 0.09))
		for side: float in [-1.0, 1.0]:
			yoke.box(gold, Vector3(side * (half - 0.24), 2.26, z), Vector3(0.064, 0.68, 0.07),
				Basis(Vector3.BACK, side * PI * 0.25))
		_yokes[kind] = yoke.finish()
	return _rails[kind]

static func yoke(kind: int) -> ArrayMesh:
	return _yokes[kind]

## One course of the shaft, repeated vertically. The open side is the
## camera gallery. The stone rings pass the rider; the lights stay in them.
const PITCH := 4.1

static func bay(kind: int) -> ArrayMesh:
	if _bays.has(kind):
		return _bays[kind]
	var work := Casting.new()
	var well := kind == Route.WELL
	var wet := well or kind == Route.SLUICE
	var wall := EBMaterialsLib.dungeon_wall() if wet or kind == Route.CELLS else EBMaterialsLib.castle_wall()
	var pier := EBMaterialsLib.throne_marble() if kind == Route.SHRINE else EBMaterialsLib.castle_pillar()
	var steel := EBMaterialsLib.forged_iron()
	var trim := EBMaterialsLib.dark_wood() if well else steel if kind == Route.CELLS else EBMaterialsLib.dark_gold()
	var light := EBMaterialsLib.emissive_mat(light_color(kind), 0.88)
	var water := ShaderMaterial.new()
	if wet:
		water.shader = preload("res://src/world/journey_water.gdshader")
	var r := 2.25 if well else 3.94
	var step := TAU / 14.0
	var span := 2.0 * r * tan(step * 0.5)
	for i in range(-5, 6):
		var axis := Basis(Vector3.UP, i * step)
		var foot := -axis.z * r
		work.box(wall, foot + Vector3.UP * PITCH * 0.5, Vector3(span + 0.12, PITCH, 0.30), axis)
		work.box(pier, foot + Vector3.UP * 0.16 + axis.z * 0.13, Vector3(span + 0.02, 0.30, 0.3), axis)
		work.box(trim, foot + Vector3.UP * 0.30 + axis.z * 0.24, Vector3(span, 0.062, 0.12), axis)
		var center := foot + Vector3.UP * 2.05
		if wet and i % 2 != 0:
			var stream := QuadMesh.new()
			stream.size = Vector2(0.32 if well else 1.18, PITCH)
			work.surface(water).append_from(stream, 0, Transform3D(axis, center + axis.z * 0.38))
		if well:
			# This is a working water shaft. Timber stays and runoff, no
			# lit palace windows underneath the well cap.
			if i % 2 == 0:
				work.box(trim, center + axis.z * 0.17, Vector3(0.18, PITCH, 0.19), axis)
				for h: float in [0.43, 3.78]:
					work.box(steel, foot + Vector3.UP * h + axis.z * 0.18, Vector3(0.23, 0.14, 0.22), axis)
			else:
				for side: float in [-1.0, 1.0]:
					var brace := center + axis.x * side * span * 0.29 + axis.z * 0.19 + Vector3.UP * 1.61
					work.box(trim, brace, Vector3(0.12, 0.76, 0.11), axis * Basis(Vector3.BACK, side * 0.71))
			continue
		if i % 2 == 0:
			var width := 0.52
			work.box(pier, foot + Vector3.UP * 2.05 + axis.z * 0.12, Vector3(width, 3.98, 0.28), axis)
			for h: float in [0.52, 3.84]:
				work.box(trim, foot + Vector3.UP * h + axis.z * 0.21, Vector3(width + 0.14, 0.12, 0.26), axis)
			if kind == Route.CROWN:
				_standard(work, center + axis.z * 0.33, axis, trim)
			elif kind == Route.SLUICE:
				work.box(steel, center + axis.z * 0.24, Vector3(0.33, PITCH, 0.13), axis)
				work.box(light, center + axis.z * 0.32, Vector3(0.041, 2.65, 0.035), axis)
			continue
		if kind == Route.SHRINE:
			_seal(work, center + axis.z * 0.25, axis, trim, light)
			continue
		if kind == Route.SLUICE:
			work.box(steel, center + axis.z * 0.19, Vector3(1.25, 3.88, 0.05), axis)
			for h: float in [-1.35, 0.0, 1.35]:
				work.box(light, center + Vector3.UP * h + axis.z * 0.26, Vector3(1.10, 0.072, 0.06), axis)
			continue
		# Lancets behind a grille are a vertical ruler on the royal hoist.
		var width := 0.46
		var window := foot + Vector3.UP * 2.05 + axis.z * 0.16
		work.box(steel, window, Vector3(2.25 * width, 2.45, 0.08), axis)
		for bar in range(-1, 2):
			work.box(light, window + axis.x * (width * 0.55 * bar) + axis.z * 0.06,
				Vector3(width * 0.115, 2.16 - absi(bar) * 0.48, 0.044), axis)
		for h: float in [-0.72, 0.35]:
			work.box(steel, window + Vector3.UP * h + axis.z * 0.11, Vector3(width * 2.4, 0.12, 0.08), axis)
		for side: float in [-1.0, 1.0]:
			var peak := window + axis * Vector3(width * 0.52 * side, 1.1, 0.09)
			work.box(trim, peak, Vector3(width * 1.55, 0.105, 0.12), axis * Basis(Vector3.BACK, -side * 0.78))
	_bays[kind] = work.finish()
	return _bays[kind]

static func _standard(work: Casting, at: Vector3, axis: Basis, gold: Material) -> void:
	var red := EBMaterialsLib.cloth_banner(Color("#72172a"))
	work.box(red, at, Vector3(0.73, 2.16, 0.061), axis)
	work.box(red, at + Vector3.DOWN * 1.07, Vector3(0.51, 0.51, 0.058),
		axis * Basis(Vector3.BACK, PI / 4.0))
	for side: float in [-1.0, 1.0]:
		work.box(gold, at + axis.x * side * 0.31 + axis.z * 0.04, Vector3(0.017, 2.07, 0.013), axis)
	work.box(gold, at + axis.z * 0.046, Vector3(0.05, 1.24, 0.015), axis)
	work.box(gold, at + axis.z * 0.056 + Vector3.UP * 0.34, Vector3(0.42, 0.049, 0.018), axis)

static func _seal(work: Casting, at: Vector3, axis: Basis, gold: Material, light: Material) -> void:
	var stone := EBMaterialsLib.throne_marble()
	var white := EBMaterialsLib.altar_marble()
	var diagonal := axis * Basis(Vector3.BACK, PI * 0.25)
	work.box(stone, at, Vector3(0.94, 3.12, 0.16), axis)
	work.box(white, at + axis.z * 0.09, Vector3(0.12, 2.83, 0.05), axis)
	work.box(gold, at + axis.z * 0.14, Vector3(0.89, 0.89, 0.088), diagonal)
	work.box(stone, at + axis.z * 0.19, Vector3(0.78, 0.78, 0.08), diagonal)
	work.box(light, at + axis.z * 0.24, Vector3(0.39, 0.39, 0.045), diagonal)
	work.box(stone, at + axis.z * 0.28, Vector3(0.27, 0.27, 0.04), diagonal)
