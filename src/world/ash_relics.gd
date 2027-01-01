extends Node3D

## The same two practice tablets bookend the story. These are world meshes:
## the letters can be lost to the toll, then fall back into the cuts at dawn.
const Stage := preload("res://src/world/ash_stage.gd")
const TREE := Vector3(-5.28, 1.64, -3.00)
const BELL := Vector3(0, 31.0, -145.0)
const ALTAR := Vector3(-21, -3.0, -74)
const SEALS := [Color("#ff7548"), Color("#a79aff"), Color("#52d7cb")]
var tablets: Array[Node3D] = []
var sister: Label3D
var bell: Node3D
var clapper: Node3D
var bronze: StandardMaterial3D
var hot: StandardMaterial3D
var seals: Array[Node3D] = []
var names: Array[Label3D] = []
var _filings: MultiMesh

func build(chapter: String, hero: String) -> void:
	var gold := EBMaterialsLib.dark_gold()
	bronze = EBMaterialsLib.forged_iron().duplicate()
	bronze.albedo_color = Color("#806653")
	bronze.roughness = 0.45
	bronze.uv1_scale = Vector3.ONE * 1.38
	if chapter != "crown":
		_tablet(Vector3(-0.10, 0.21, 0), hero, gold)
		sister = _tablet(Vector3(0.09, 0.16, -0.018), "阿禾", gold)
	if chapter == "intro":
		_foundry(gold)
		# The gameplay well is a portal on paving. Keep the paving out of
		# the reverse angle without changing its collider or the prop.
		var shaft := CylinderMesh.new()
		shaft.top_radius = 0.65
		shaft.bottom_radius = 0.65
		shaft.height = 0.01
		var shadow := StandardMaterial3D.new()
		shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		shadow.albedo_color = Color("#01030a")
		_body(self, shaft, shadow, Vector3(-6, 0.18, -11.2))
	if chapter in ["crown", "release"]:
		_marks(chapter == "release")

func _body(parent: Node3D, shape: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = shape
	mesh.material_override = material
	mesh.position = at
	parent.add_child(mesh)
	return mesh

func _box(parent: Node3D, at: Vector3, extent: Vector3, material: Material) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = extent
	return _body(parent, shape, material, at)

func _ring(parent: Node3D, at: Vector3, radius: float, wire: float, material: Material) -> MeshInstance3D:
	var torus := TorusMesh.new()
	torus.inner_radius = radius - wire
	torus.outer_radius = radius + wire
	torus.rings = 64
	torus.ring_segments = 8
	return _body(parent, torus, material, at)

func _inscription(parent: Node3D, at: Vector3, word: String, height: float) -> Label3D:
	var text := Label3D.new()
	text.font = Stage.face(true)
	text.font_size = 96
	text.pixel_size = height / 96
	text.outline_size = 5
	text.outline_modulate = Color("#411904")
	text.modulate = Color("#ffdf9d")
	text.text = word
	text.position = at
	parent.add_child(text)
	return text

func _tablet(offset: Vector3, word: String, gold: Material) -> Label3D:
	var hook := Node3D.new()
	hook.position = TREE + offset
	add_child(hook)
	tablets.append(hook)
	var red := EBMaterialsLib.cloth_banner(Color("#70141a"))
	var wood := EBMaterialsLib.dark_wood().duplicate() as StandardMaterial3D
	wood.uv1_world_triplanar = false
	wood.uv1_scale = Vector3(6, 1.2, 6)
	wood.albedo_color = Color("#925233")
	var body := Vector3(0, -0.191, 0)
	_box(hook, body, Vector3(0.144, 0.29, 0.027), wood)
	_box(hook, Vector3(0, 0, -0.07), Vector3(0.011, 0.011, 0.17), bronze)
	var cord := _ring(hook, Vector3(0, -0.045, 0.015), 0.047, 0.0044, red)
	cord.rotation.x = PI * 0.5
	cord.scale.x = 0.46
	_box(hook, Vector3(0, -0.001, 0.021), Vector3(0.027, 0.008, 0.013), gold)
	_box(hook, Vector3(0, -0.086, 0.02), Vector3(0.022, 0.022, 0.008), gold).rotation.z = PI * 0.25
	for side in [-1.0, 1.0]:
		_box(hook, body + Vector3(side * 0.061, 0, 0.014), Vector3(0.003, 0.264, 0.002), gold)
		_box(hook, body + Vector3(0, side * 0.132, 0.014), Vector3(0.126, 0.004, 0.002), gold)
		_box(hook, body + Vector3(0, side * 0.141, 0), Vector3(0.15, 0.012, 0.033), bronze)
	var vertical := word.length() < 5
	var letters := PackedStringArray()
	for c in word:
		letters.append(c)
	var height := minf(0.071, 0.168 / maxf(1, word.length()))
	var text := _inscription(hook, body + Vector3(0, -0.016, 0.016), "\n".join(letters) if vertical else word, height)
	if not vertical:
		text.rotation.z = -PI * 0.5
	return text

func wind(t: float, ink: float) -> void:
	for i in tablets.size():
		var wave := sin(t * 2.2 + i)
		tablets[i].rotation = Vector3(-0.09 - wave * 0.042, 0.32 + wave * 0.125, -0.14 + i * 0.17 + wave * 0.068)
	sister.modulate.a = ink
	sister.outline_modulate.a = ink

func _foundry(gold: Material) -> void:
	# A hollow revolved shell: visible inner lip and moving hammer, even
	# when the camera travels under the mouth. The pivot is at the yoke.
	bell = Node3D.new()
	bell.position = BELL
	add_child(bell)
	var wood := EBMaterialsLib.dark_wood()
	_box(self, BELL + Vector3.UP * 0.34, Vector3(8.1, 0.42, 0.55), wood)
	for side in [-1.0, 1.0]:
		_box(self, BELL + Vector3(side * 3.65, -2.79, 0), Vector3(0.52, 6.5, 0.6), wood)
		_box(self, BELL + Vector3(side * 2.69, -0.52, 0), Vector3(0.31, 2.35, 0.32), wood).rotation.z = side * 0.80
		_ring(bell, Vector3(side * 0.24, -0.06, 0), 0.29, 0.066, gold).rotation.x = PI * 0.5
	var profile := PackedVector2Array([Vector2(0.01, 0.17), Vector2(0.54, 0.18), Vector2(0.85, 0.26),
		Vector2(0.99, 0.42), Vector2(1.02, 0.57), Vector2(1.06, 1.22), Vector2(1.12, 1.54),
		Vector2(1.24, 1.83), Vector2(1.44, 2.13), Vector2(1.65, 2.32), Vector2(1.72, 2.50),
		Vector2(1.74, 2.61), Vector2(1.50, 2.62), Vector2(1.44, 2.44), Vector2(1.10, 1.93),
		Vector2(0.96, 1.55), Vector2(0.82, 0.52), Vector2(0.01, 0.38)])
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in profile.size():
		for j in 81:
			var point := profile[row]
			var angle := TAU * j / 80.0
			shell.set_uv(Vector2(float(j) / 80, point.y))
			shell.add_vertex(Vector3(point.x * sin(angle), -point.y, point.x * cos(angle)))
			if j > 0 and row > 0:
				var index := row * 81 + j
				for k in [-82, -81, -1, -1, -81, 0]:
					shell.add_index(index + k)
	shell.generate_normals()
	shell.generate_tangents()
	_body(bell, shell.commit(), bronze, Vector3.ZERO)
	hot = EBMaterialsLib.emissive_mat(Color("#ff7831"), 1.0).duplicate()
	for band in [[0.45, 1.01, 0.045], [0.57, 1.03, 0.018], [1.44, 1.11, 0.023],
			[1.54, 1.13, 0.043], [2.09, 1.43, 0.045], [2.34, 1.67, 0.024], [2.59, 1.74, 0.055]]:
		_ring(bell, Vector3.DOWN * band[0], band[1], band[2], gold)
	_ring(bell, Vector3.DOWN * 2.47, 1.716, 0.012, hot)
	# Raised, tapered foundry strokes in one surface, not a node per mark.
	var marks := SurfaceTool.new()
	marks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var block := BoxMesh.new()
	for i in 36:
		var angle := TAU * i / 36.0
		var axis := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, -0.081)
		var center := Vector3(0, -1.0, 1.061).rotated(Vector3.UP, angle)
		block.size = Vector3(0.024, 0.32 + 0.25 * cos(angle * 12.0), 0.04)
		marks.append_from(block, 0, Transform3D(axis, center))
		block.size = Vector3(0.082, 0.082, 0.042)
		marks.append_from(block, 0, Transform3D(axis * Basis(Vector3.BACK, PI * 0.25), center + axis.y * 0.15))
	_body(bell, marks.commit(), gold, Vector3.ZERO)
	clapper = Node3D.new()
	bell.add_child(clapper)
	_box(clapper, Vector3.DOWN * 1.56, Vector3(0.16, 2.84, 0.16), bronze)
	var ball := SphereMesh.new()
	ball.radius = 0.35
	ball.height = 0.84
	_body(clapper, ball, gold, Vector3.DOWN * 2.87)

func toll(t: float) -> float:
	var impact := maxf(0, t - 1.65)
	var wave := sin(t * 2.12 - 1.65)
	bell.rotation.z = 0.175 * wave
	clapper.rotation.z = -0.43 * wave
	var flash := smoothstep(1.44, 1.65, t) * exp(-impact * 1.9)
	hot.emission_energy_multiplier = 0.85 + 8.0 * flash
	return flash

func _marks(release: bool) -> void:
	for i in 3:
		var mark := Node3D.new()
		add_child(mark)
		var lit := EBMaterialsLib.emissive_mat(SEALS[i], 2.8)
		_ring(mark, Vector3.ZERO, 0.36, 0.018, lit).rotation.x = PI * 0.5
		_ring(mark, Vector3.ZERO, 0.42, 0.012, EBMaterialsLib.dark_gold()).rotation.x = PI * 0.5
		_box(mark, Vector3.ZERO, Vector3(0.36, 0.36, 0.035), bronze).rotation.z = PI * 0.25
		_box(mark, Vector3.BACK * 0.02, Vector3(0.043, 0.53, 0.04), lit)
		seals.append(mark)
	if release:
		for word in ["阿禾", "阿桥", "长安", "冬芽", "阿满", "石头", "春阳", "小雨", "大川", "平生", "青松", "照夜"]:
			var text := _inscription(self, ALTAR, word, 0.155)
			text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			names.append(text)
		# A single draw for threads of hot metal leaving the altar.
		var shower := MultiMeshInstance3D.new()
		var spark := SphereMesh.new()
		spark.radial_segments = 4
		spark.rings = 2
		spark.material = EBMaterialsLib.emissive_mat(Color("#ffa055"), 2.2)
		_filings = MultiMesh.new()
		_filings.transform_format = MultiMesh.TRANSFORM_3D
		_filings.mesh = spark
		_filings.instance_count = 126
		shower.multimesh = _filings
		shower.position = ALTAR
		shower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shower)

func unseal(t: float, release: bool) -> void:
	var lift := smoothstep(0.15, 0.91, t) if release else 0.0
	for i in seals.size():
		var seal := seals[i]
		seal.position = ALTAR + Vector3((i - 1) * (1.49 + lift), 0.73 - 0.49 * absf(i - 1) + 1.2 * lift, 0.86)
		seal.rotation.y = sin(t * 2.9 + i) * 0.42 + lift * TAU
		seal.scale = Vector3.ONE * maxf(0.005, 1.0 - lift)
	for i in names.size():
		var phase := clampf(1.44 * t - 0.045 * i, 0.0, 1.0)
		var dir := Vector3.BACK.rotated(Vector3.UP, 2.40 * i + phase)
		var word := names[i]
		word.position = ALTAR + Vector3.UP * (3.6 * phase - 1.14) + dir * (0.82 + phase * 2.1)
		word.modulate.a = 0.9 * sin(PI * phase)
		word.outline_modulate.a = word.modulate.a
	if _filings:
		for i in _filings.instance_count:
			var phase := fposmod(t * 1.92 + i * 0.651, 1.0)
			var ray := Vector3.BACK.rotated(Vector3.UP, i * 2.4 + 0.86 * phase)
			var at := ray * (0.45 + phase * (2.14 + 1.3 * sin(i))) + Vector3.UP * (4.65 * phase - 1.91)
			var glow := maxf(0.005, sin(phase * PI) * sin(t * PI))
			var basis := Basis.from_scale(Vector3(0.011, 0.032 + 0.05 * phase, 0.011) * glow)
			_filings.set_instance_transform(i, Transform3D(basis, at))
