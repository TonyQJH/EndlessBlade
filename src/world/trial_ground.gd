extends Node3D

## One detached set per trial duel, with no interactables or room tags.
## Twenty inlaid brass wedges mark the goal; a stoked fire burns high.
const M := preload("res://src/world/materials_lib.gd")
const CENTER := Vector3(54, 19, -97)
var _fires: Array[OmniLight3D] = []
var _clock := 0.0
var _intensity := 0.0

func build(wins: int, stoked: bool) -> void:
	position = CENTER
	var stone := M.castle_pillar()
	var iron := M.forged_iron()
	var gold := M.dark_gold()
	var flame := Color("#ff7839") if stoked else Color("#ffc371")
	var coal := M.emissive_mat(flame, 2.55)
	var floor_body := StaticBody3D.new()
	add_child(floor_body)
	var stone_shape := CylinderShape3D.new()
	stone_shape.height = 0.6
	stone_shape.radius = 10.0
	var floor_collision := CollisionShape3D.new()
	floor_collision.position.y = -0.30
	floor_collision.shape = stone_shape
	floor_body.add_child(floor_collision)
	_disk(10, 0.6, Vector3.DOWN * 0.30, M.stone_floor())
	_disk(4.1, 0.05, Vector3.DOWN * 0.020, M.throne_marble())
	for r: float in [3.88, 4.12, 5.09, 5.35]:
		var rim := TorusMesh.new()
		rim.rings = 80
		rim.ring_segments = 6
		rim.inner_radius = r - 0.04
		rim.outer_radius = r
		_place(rim, Vector3.ZERO, gold if r < 5.3 else iron)
	for i in 20:
		var angle := i * TAU / 20.0
		var radial := Vector3.FORWARD.rotated(Vector3.UP, angle)
		var detail := BoxMesh.new()
		detail.size = Vector3(0.34, 0.04, 0.34)
		_place(detail, radial * 4.54, coal if i < wins else iron).rotation.y = angle + PI * 0.25
		var length := 3.3 if i % 4 else 7.8
		var pos := radial * 9.8
		_disk(0.58, length, pos + Vector3.UP * length * 0.5, stone)
		_disk(0.72, 0.28, pos + Vector3.UP * length, gold)
		var bar := BoxMesh.new()
		bar.size = Vector3(3.09, 1.44, 0.67)
		_place(bar, pos.rotated(Vector3.UP, PI / 20.0) + Vector3.UP * 0.62, stone).rotation.y = angle + PI / 20.0
		if i % 4 == 0:
			var banner := (load(EBAssetRegistry.PROPS.banner) as PackedScene).instantiate() as Node3D
			add_child(banner)
			banner.position = pos - radial * 0.66 + Vector3.UP * 3.40
			banner.rotation.y = angle
			banner.scale = Vector3.ONE * 2.6
		elif i % 2 == 1:
			var rim := pos - radial * 1.65
			_disk(0.47, 1.39, rim + Vector3.UP * 0.695, iron)
			_disk(0.77, 0.45, rim + Vector3.UP * 1.46, gold)
			_disk(0.70, 0.045, rim + Vector3.UP * 1.698, coal)
			var light := OmniLight3D.new()
			light.light_color = flame
			light.omni_range = 8.5
			light.position = rim + Vector3.UP * 2.21
			add_child(light)
			_fires.append(light)
	_intensity = 6.6 if stoked else 3.8
	_process(0.0)

func _disk(radius: float, h: float, at: Vector3, mat: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 80 if radius > 1.0 else 16
	mesh.height = h
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	_place(mesh, at, mat)

func _place(shape: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.position = at
	part.material_override = mat
	add_child(part)
	return part

func _process(dt: float) -> void:
	_clock += dt
	for i in _fires.size():
		_fires[i].light_energy = _intensity * (1.0 + 0.07 * sin(_clock * 6.4 + i * 2.1))
