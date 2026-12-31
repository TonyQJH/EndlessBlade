extends RefCounted

## Original forged ornaments. Coordinates are in shell heights, +Z facing
## forward. One surface per design; the actor and inspector share its mesh.
const BRASS := Color("#dec18c")
const STEEL := Color("#c6d4e2")
const IRON := Color("#68788c")
static var _cache: Dictionary[String, ArrayMesh] = {}

static func mount(shell: Node3D, profile: Dictionary, style: String) -> void:
	if style.is_empty():
		return
	if not _cache.has(style):
		_cache[style] = _build(style)
	var trim := MeshInstance3D.new()
	trim.name = "HelmCrest"
	trim.mesh = _cache[style]
	trim.scale = profile.get("cap", Vector3.ONE) * float(profile.raw_h)
	shell.add_child(trim)

static func _build(style: String) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.vertex_color_is_srgb = true
	metal.metallic = 0.78
	metal.roughness = 0.37
	tool.set_material(metal)
	match style:
		"crown":
			for i in 12:
				var ray := Vector3.BACK.rotated(Vector3.UP, i * TAU / 12)
				ray.z *= 1.16
				var tall := i % 2 == 0
				_vane(tool, ray * 0.23 + Vector3.UP * 0.66, ray * 0.43 + Vector3.UP * (1.19 if tall else 1.06),
					ray.cross(Vector3.UP), 0.118, BRASS if tall else STEEL)
		"sunburst":
			# Fan out from the back of the bowl so the brow stays clear.
			for i in range(-6, 7):
				var ray := Vector3.UP.rotated(Vector3.BACK, i * 0.246)
				var base := Vector3(0, 0.64, -0.22)
				var tip := base + ray * (0.71 if i % 2 == 0 else 0.58) + Vector3.FORWARD * 0.10
				_vane(tool, base + ray * 0.12, tip, ray.cross(Vector3.BACK), 0.065, BRASS)
		"comb":
			for i in range(-4, 5):
				var ray := Vector3.UP.rotated(Vector3.RIGHT, i * 0.235)
				var base := Vector3.UP * 0.68
				_vane(tool, base + ray * 0.12, base + ray * (0.62 - i * 0.024),
					ray.cross(Vector3.RIGHT), 0.081, BRASS if i % 2 == 0 else IRON)
		"wings", "swept":
			for sign_x: float in [-1.0, 1.0]:
				for i in 4:
					var foot := Vector3(0.23 * sign_x, 0.51 + i * 0.06, 0.10)
					var tip := Vector3((0.52 + i * 0.045) * sign_x, 0.72 + i * 0.18, -0.38 + i * 0.092)
					if style == "swept":
						tip = Vector3(0.45 * sign_x, 0.55 + i * 0.13, -0.68 + i * 0.07)
					_vane(tool, foot, tip, Vector3.UP, 0.12, STEEL if i % 2 == 0 else BRASS)
		"shards":
			for i in range(-2, 3):
				var foot := Vector3(i * 0.075, 0.65, 0.23)
				var tip := Vector3(i * 0.205, 1.35 - absf(i) * 0.17, 0.33)
				_vane(tool, foot, tip, Vector3.RIGHT, 0.093, STEEL if i % 2 == 0 else IRON)
		_:
			push_error("Missing helmet crest: " + style)
			return null
	tool.generate_normals()
	return tool.commit()

## Hammered diamond section, with a broad shoulder tapering into a fine point.
static func _vane(tool: SurfaceTool, root: Vector3, tip: Vector3, axis: Vector3, width: float, color: Color) -> void:
	var along := root.direction_to(tip)
	var across := axis.slide(along).normalized() * width
	var ridge := along.cross(across) * 0.46
	var center := root.lerp(tip, 0.40)
	var ring := [center + across, center + ridge, center - across, center - ridge]
	for i in 4:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		for p: Vector3 in [root, a, b, tip, b, a]:
			tool.set_color(color.darkened(0.45) if p == root else color)
			tool.add_vertex(p)
