extends Node3D

## A match-cut set between offset rooms. Scroll the stonework by the
## travelled height, not the camera displacement. The car, the rider and
## the camera are three independent transforms in the existing World3D.
const Works := preload("res://src/world/journey_works.gd")
const Dressing := preload("res://src/world/castle_dressing.gd")
const Glints := preload("res://src/world/journey_glints.gd")
const Route := Works.Route
const DUST := 56

var chamber := Node3D.new()
var wall := Node3D.new()
var car: MeshInstance3D
var wheels: Array[MeshInstance3D] = []
var line: MeshInstance3D
var tail: MeshInstance3D
var _weight: MeshInstance3D
var _yoke: MeshInstance3D
var _beam := OmniLight3D.new()
var _dust: Glints
var _impact: Glints
var _kind: int

func build(kind: int) -> void:
	_kind = kind
	add_child(chamber)
	chamber.hide()
	chamber.add_child(wall)
	var color := Works.light_color(kind)
	var wet := kind in [Route.WELL, Route.SLUICE]
	for i in range(-4, 5):
		var y := i * Works.PITCH
		Works.mount(wall, Works.bay(kind), Vector3.UP * y)
		if kind not in [Route.WELL, Route.PASSAGE]:
			var side := 1.0 if i % 2 == 0 else -1.0
			var foot := Vector3(1.35 * side, y - 2.04, -2.36)
			wheels.append(Dressing.hoist(wall, foot))
	match kind:
		Route.WELL:
			_build_rope()
		Route.PASSAGE:
			var floor_mesh := BoxMesh.new()
			floor_mesh.size = Vector3(12, 0.4, 10)
			floor_mesh.material = EBMaterialsLib.stone_floor()
			Works.mount(wall, floor_mesh, Vector3.DOWN * 0.23)
		_:
			car = Works.mount(chamber, Works.deck(kind), Vector3.DOWN * 0.054)
			Works.mount(car, Works.rails(kind))
			_yoke = Works.mount(car, Works.yoke(kind))
			var weight := Works.Casting.new()
			weight.box(EBMaterialsLib.forged_iron(), Vector3.ZERO, Vector3(0.38, 1.31, 0.41))
			for h: float in [-0.52, 0.52]:
				weight.box(EBMaterialsLib.dark_gold(), Vector3.UP * h, Vector3(0.42, 0.11, 0.45))
			Dressing._chain(weight.surface(EBMaterialsLib.forged_iron()), Vector3.UP * 0.65, Vector3.UP * 9.7)
			_weight = Works.mount(chamber, weight.finish())
	_dust = Glints.new(chamber, DUST, color, 2.0, 0.47)
	_impact = Glints.new(self, 19, color if wet else Color("#f3c98d"), 0.64, 0.3)
	_impact.hide()
	var key := SpotLight3D.new()
	key.light_color = Color("#ffcb9c") if wet else Color("#ffebca")
	key.light_energy = 4.6 if wet else 5.8
	key.spot_angle = 54.0
	key.spot_range = 8.5
	key.shadow_enabled = true
	chamber.add_child(key)
	key.position = Vector3(-1.85, 3.48, 1.5)
	key.look_at(to_global(Vector3.UP * 0.55))
	_beam.light_color = color
	_beam.omni_range = 6.3
	chamber.add_child(_beam)

func move(foot: Vector3, dy: float, phase: float) -> void:
	global_position = foot
	chamber.show()
	if _kind == Route.PASSAGE:
		wall.position.x = 2.0 - 4.0 * phase
	else:
		wall.position.y = -dy
	if car:
		# The pawl turns on engagement and again just before the stop.
		var clutch := sin(PI * smoothstep(0.0, 0.18, phase)) - sin(PI * smoothstep(0.83, 1.0, phase))
		car.rotation.y = 0.065 * clutch
		_yoke.position.y = 1.48 * (1.0 - smoothstep(0.0, 0.15, phase) + smoothstep(0.84, 1.0, phase))
		for gear in wheels:
			gear.rotation.z = -signf(gear.position.x) * dy / 0.95
		_weight.position = Vector3(-1.88, 0.85 + signf(dy) * (6.25 - 12.5 * phase), -1.82)
	var pass_light := sin(dy * TAU / Works.PITCH)
	_beam.position = Vector3(1.06, 1.72 - pass_light, -1.18)
	_beam.light_energy = 2.45 + 1.36 * cos(dy * TAU / Works.PITCH)
	var spray := _kind in [Route.WELL, Route.SLUICE]
	for i in DUST:
		var x := sin(i * 43.17 + phase * 0.35) * 2.3
		var z := cos(i * 28.73) * 1.4 - 0.47
		var wind := -phase * 6.8 if spray else phase * 1.25
		var y := fposmod(i * 2.18 + wind - dy, 5.8) - 1.3
		var size := 0.041 + 0.024 * sin(i + 30.0 * phase)
		_dust.put(i, Vector3(x, y, z), size * 0.51 if spray else size, size * 3.1 if spray else size)

func landing(at: Vector3, t: float) -> void:
	_impact.visible = t > 0.0 and t < 1.0 and _kind != Route.PASSAGE
	if not _impact.visible:
		return
	_impact.global_position = at
	for i in _impact.multimesh.instance_count:
		var angle := i * 2.4
		var age := smoothstep(0.025 * (i % 5), 1.0, t)
		var burst := sin(PI * age)
		var radius := (0.49 + 0.42 * cos(7.06 * i)) * sqrt(age)
		var p := Vector3(cos(angle) * radius, 0.04 + (0.14 + 0.11 * sin(i)) * burst, sin(angle) * radius)
		_impact.put(i, p, 0.20 * burst, 0.073 * burst)

func _build_rope() -> void:
	var weave := ShaderMaterial.new()
	weave.shader = preload("res://src/world/journey_rope.gdshader")
	var cord := CylinderMesh.new()
	cord.top_radius = 0.029
	cord.bottom_radius = 0.029
	cord.height = 1.0
	cord.radial_segments = 12
	cord.material = weave
	line = Works.mount(self, cord)
	tail = Works.mount(self, cord)
	line.hide()
	tail.hide()

func _span(part: MeshInstance3D, high: Vector3, low: Vector3) -> void:
	var length := high.distance_to(low)
	part.visible = length > 0.06
	if part.visible:
		var align := Basis(Quaternion(Vector3.UP, low.direction_to(high)))
		part.global_transform = Transform3D(align.scaled_local(Vector3(1, length, 1)), high.lerp(low, 0.5))

func rope(anchor: Vector3, hand: Vector3, sway: float, free_end: float, bow := Vector3.ZERO) -> void:
	_span(line, anchor, hand)
	_span(tail, hand, hand + bow + Vector3(0.16 * sin(sway), -free_end, 0.12 * cos(sway)))
