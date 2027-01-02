extends Node3D

## Cinematic 3D props for the Bloodline & Ancient-Tech cutscenes.
## Pure presentation: never adds physics bodies, saves or gameplay locks.
const Stage := preload("res://src/world/ash_stage.gd")
const Hands := preload("res://src/world/ash_hands.gd")
const M := preload("res://src/world/materials_lib.gd")

const TREE := Vector3(-5.28, 1.64, -3.00)
const THRONE := Vector3(0, 12.61, -113.2)
const ALTAR := Vector3(-21.0, -5.0, -74.0)
const CHOIR := Vector3(-21.0, -5.0, -90.0)
const CHAMBER := Vector3(1.5, -5.0, -108.5)
const SEALS := [Color("#ff7548"), Color("#a79aff"), Color("#52d7cb")]

var tablets: Array[Node3D] = []
var console: Node3D
var console_pad: StandardMaterial3D
var hologram: Node3D
var holo_globe: Node3D
var holo_rings: Array[Node3D] = []
var holo_beam: MeshInstance3D
var holo_mat: StandardMaterial3D
var obelisk_fx: Node3D
var obelisk_blade: Node3D
var conduit_mats: Array[StandardMaterial3D] = []
var seals: Array[Node3D] = []
var vault_gates: Array[Node3D] = []
var fourth_gate: Node3D
var fourth_glow: OmniLight3D
var chamber_fx: Node3D
var pod_fluids: Array[StandardMaterial3D] = []
var pod_lights: Array[OmniLight3D] = []
var core_mat: StandardMaterial3D
var shockwave: MeshInstance3D
var shock_mat: StandardMaterial3D
var sparks: MultiMesh
var spark_root: Node3D
var _gold := M.dark_gold()
var _iron := M.forged_iron()
var _bronze: StandardMaterial3D

func build(chapter: String, hero: String, lineage: int) -> void:
	_bronze = _iron.duplicate()
	_bronze.albedo_color = Color("#876b50")
	_bronze.roughness = 0.44
	if chapter in ["intro", "sacrifice", "return", "memorial"]:
		_tablet(Vector3(-0.10, 0.21, 0.0), hero, _gold)
		_tablet(Vector3(0.09, 0.16, -0.018), "第%d代" % maxi(1, lineage), _gold)
	if chapter in ["crown"]:
		_build_throne_console()
		_build_hologram()
	if chapter in ["altar", "vault_open"]:
		_build_obelisk_and_vaults(chapter == "vault_open")
	if chapter in ["vault_open", "mech_drop", "mech_eject", "release"]:
		_build_chamber_fx()
	if chapter in ["sacrifice", "king_rise", "return", "pledge", "altar", "vault_open", "mech_drop", "mech_eject", "release"]:
		_build_shock_and_sparks()

func show_take(key: String) -> void:
	for tab in tablets:
		tab.visible = key in ["crest", "gate", "heir"]
	if console:
		console.visible = key in ["console", "hologram", "vision"]
	if hologram:
		hologram.visible = key in ["hologram", "vision"]
	if obelisk_fx:
		obelisk_fx.visible = key in ["approach_obelisk", "insert_blade", "conduits", "doors_open", "converge", "chamber_reveal"]
	if obelisk_blade:
		obelisk_blade.visible = key in ["approach_obelisk", "insert_blade", "conduits"]
	if fourth_gate:
		fourth_gate.visible = key in ["converge", "chamber_reveal"]
	if chamber_fx:
		chamber_fx.visible = key in ["converge", "chamber_reveal", "pods_pan", "drop_in", "wreck", "emerge", "truth", "shatter", "pods_die"]
	if shockwave:
		shockwave.visible = false
	if spark_root:
		spark_root.visible = key in ["execute", "harvest", "anoint", "insert_blade", "converge", "drop_in", "wreck", "pods_die"]

func _pivot(parent: Node3D, at := Vector3.ZERO) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	return node

func _body(parent: Node3D, shape: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = mat
	node.position = at
	parent.add_child(node)
	return node

func _box(parent: Node3D, at: Vector3, extent: Vector3, mat: Material) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = extent
	return _body(parent, shape, mat, at)

func _ring(parent: Node3D, at: Vector3, radius: float, wire: float, mat: Material, segs := 32) -> MeshInstance3D:
	var shape := TorusMesh.new()
	shape.inner_radius = maxf(0.002, radius - wire)
	shape.outer_radius = radius
	shape.rings = segs
	shape.ring_segments = 8
	return _body(parent, shape, mat, at)

func _cyl(parent: Node3D, at: Vector3, radius: float, height: float, mat: Material, segs := 18) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = height
	shape.radial_segments = segs
	return _body(parent, shape, mat, at)

func _inscription(parent: Node3D, at: Vector3, word: String, height: float) -> Label3D:
	var text := Label3D.new()
	text.font = Stage.face(true)
	text.font_size = 96
	text.outline_size = 18
	text.pixel_size = height / 96.0
	text.modulate = Color("#f6e0ae")
	text.outline_modulate = Color("#241208")
	text.text = word
	text.position = at
	parent.add_child(text)
	return text

func _tablet(offset: Vector3, word: String, gold: Material) -> Label3D:
	var hook := _pivot(self, TREE + offset)
	tablets.append(hook)
	var red := M.cloth_banner(Color("#6b161b"))
	var wood := M.dark_wood().duplicate() as StandardMaterial3D
	wood.uv1_world_triplanar = false
	wood.uv1_scale = Vector3(6, 1.2, 6)
	wood.albedo_color = Color("#875034")
	var body := Vector3(0, -0.191, 0)
	_box(hook, body, Vector3(0.144, 0.29, 0.027), wood)
	_box(hook, Vector3(0, 0, -0.07), Vector3(0.011, 0.011, 0.17), _bronze)
	var cord := _ring(hook, Vector3(0, -0.045, 0.015), 0.047, 0.0044, red, 20)
	cord.rotation.x = PI * 0.5
	cord.scale.x = 0.46
	for side: float in [-1.0, 1.0]:
		_box(hook, body + Vector3(side * 0.061, 0, 0.014), Vector3(0.003, 0.264, 0.002), gold)
		_box(hook, body + Vector3(0, side * 0.132, 0.014), Vector3(0.126, 0.004, 0.002), gold)
		_box(hook, body + Vector3(0, side * 0.141, 0), Vector3(0.15, 0.012, 0.033), _bronze)
	var vertical := word.length() < 5
	var letters := PackedStringArray()
	for ch in word:
		letters.append(ch)
	var height := minf(0.071, 0.168 / maxf(1, word.length()))
	var text := _inscription(hook, body + Vector3(0, -0.016, 0.016), "\n".join(letters) if vertical else word, height)
	if not vertical:
		text.rotation.z = -PI * 0.5
	return text

func wind(t: float) -> void:
	for i in tablets.size():
		var wave := sin(t * 2.2 + i)
		tablets[i].rotation = Vector3(-0.09 - wave * 0.042, 0.32 + wave * 0.125, -0.14 + i * 0.17 + wave * 0.068)

## Hidden ancient-tech touch console embedded in the golden throne armrest.
func _build_throne_console() -> void:
	console = _pivot(self, THRONE + Vector3(1.18, 0.96, -2.18))
	_box(console, Vector3.ZERO, Vector3(0.52, 0.12, 0.38), _iron)
	_box(console, Vector3(0, 0.065, 0), Vector3(0.46, 0.02, 0.32), _gold)
	console_pad = M.emissive_mat(Color("#5ae6ff"), 1.2).duplicate()
	for row in 2:
		for col in 3:
			_box(console, Vector3(-0.12 + col * 0.12, 0.082, -0.06 + row * 0.12),
				Vector3(0.08, 0.018, 0.08), console_pad)

## Descending ceiling projector + 3D rotating holographic globe & orbital rings.
func _build_hologram() -> void:
	hologram = _pivot(self, THRONE + Vector3(0, 5.2, 2.2))
	_cyl(hologram, Vector3(0, 2.1, 0), 0.56, 0.85, _iron, 20)
	_ring(hologram, Vector3(0, 1.66, 0), 0.62, 0.06, _gold, 28)
	holo_mat = StandardMaterial3D.new()
	holo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	holo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	holo_mat.albedo_color = Color("#74ebff9c")
	holo_mat.emission_enabled = true
	holo_mat.emission = Color("#58e0ff")
	holo_mat.emission_energy_multiplier = 2.6
	var cone := CylinderMesh.new()
	cone.top_radius = 0.28
	cone.bottom_radius = 1.95
	cone.height = 4.6
	cone.radial_segments = 24
	holo_beam = _body(hologram, cone, holo_mat, Vector3(0, -0.8, 0))
	holo_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var beam_mat := holo_mat.duplicate() as StandardMaterial3D
	beam_mat.albedo_color = Color("#50dcff26")
	holo_beam.material_override = beam_mat

	holo_globe = _pivot(hologram, Vector3(0, -1.85, 0))
	var wire_mat := M.emissive_mat(Color("#76ecff"), 2.8)
	var gold_dot := M.emissive_mat(Color("#ffd97a"), 3.2)
	# Latitude rings
	for lat: float in [-0.72, -0.38, 0.0, 0.38, 0.72]:
		var r := sqrt(maxf(0.05, 1.0 - lat * lat)) * 1.18
		_ring(holo_globe, Vector3(0, lat * 1.18, 0), r, 0.016, wire_mat, 36)
	# Longitude meridians
	for i in 6:
		var meridian := _ring(holo_globe, Vector3.ZERO, 1.18, 0.014, wire_mat, 36)
		meridian.rotation = Vector3(PI * 0.5, i * PI / 6.0, 0.0)
	# Glowing world beacon nodes across the sphere
	var rng := RandomNumberGenerator.new()
	rng.seed = 4096
	for i in 18:
		var theta := rng.randf_range(0.0, TAU)
		var phi := rng.randf_range(-1.1, 1.1)
		var p := Vector3(cos(theta) * cos(phi), sin(phi), sin(theta) * cos(phi)) * 1.19
		var dot := SphereMesh.new()
		dot.radius = 0.044 if i % 4 == 0 else 0.026
		dot.height = dot.radius * 2.0
		_body(holo_globe, dot, gold_dot if i % 4 == 0 else wire_mat, p)
	# Two inclined orbital scanner rings
	for i in 2:
		var orbit := _pivot(holo_globe)
		_ring(orbit, Vector3.ZERO, 1.56 + i * 0.32, 0.02, gold_dot if i == 1 else wire_mat, 44)
		orbit.rotation = Vector3(0.42 if i == 0 else -0.58, 0.0, 0.25 if i == 0 else -0.35)
		holo_rings.append(orbit)

func animate_hologram(t: float, sweep_down: bool) -> void:
	if not hologram:
		return
	var drop := smoothstep(0.0, 0.42, t) if not sweep_down else 1.0
	hologram.position = THRONE + Vector3(0, lerpf(6.9, 4.35, drop), 1.9)
	holo_globe.rotation.y = t * 1.7 + (1.2 if sweep_down else 0.0)
	holo_globe.scale = Vector3.ONE * lerpf(0.08, 1.0, smoothstep(0.18, 0.62, t) if not sweep_down else 1.0)
	for i in holo_rings.size():
		holo_rings[i].rotation.y = t * (2.4 if i == 0 else -1.8)
	if console_pad:
		console_pad.emission_energy_multiplier = 1.2 + 2.8 * (0.5 + 0.5 * sin(t * 9.0))
	if sweep_down:
		holo_beam.rotation.x = lerpf(0.0, 0.36, smoothstep(0.1, 0.7, t))
	else:
		holo_beam.rotation.x = 0.0

## Altar Eternal Blade insertion, glowing conduits, seals, and vault portcullises.
func _build_obelisk_and_vaults(fourth_only: bool) -> void:
	obelisk_fx = _pivot(self)
	if not fourth_only:
		# Glowing Eternal Blade prop that slides vertically into the white obelisk slot
		obelisk_blade = _pivot(obelisk_fx, ALTAR + Vector3(0, 2.95, 0.38))
		var steel := M.emissive_mat(Color("#9aefff"), 2.4)
		var hilt_mat := _gold
		_box(obelisk_blade, Vector3(0, -0.52, 0), Vector3(0.075, 1.08, 0.022), steel)
		_box(obelisk_blade, Vector3(0, 0.04, 0), Vector3(0.38, 0.055, 0.055), hilt_mat)
		_box(obelisk_blade, Vector3(0, 0.22, 0), Vector3(0.045, 0.32, 0.045), _iron)
		var gem := SphereMesh.new()
		gem.radius = 0.045
		gem.height = 0.09
		_body(obelisk_blade, gem, steel, Vector3(0, 0.04, 0.032))
	# Three floor conduits + seals + visual rising gates at the 3 vaults
	var targets: Array[Vector3] = [
		Vector3(-43.5, -5.0, -98.0),
		Vector3(-28.5, -5.0, -98.0),
		Vector3(-13.5, -5.0, -98.0),
	]
	for i in 3:
		var mat := M.emissive_mat(SEALS[i], 0.1).duplicate()
		conduit_mats.append(mat)
		var from: Vector3 = ALTAR + Vector3((i - 1) * 0.42, 0.04, -0.5) if not fourth_only else targets[i] + Vector3(0, 0.04, 4.0)
		var to: Vector3 = targets[i] + Vector3(0, 0.04, 0.8) if not fourth_only else Vector3(1.5, -4.96, -97.2)
		var seg: Vector3 = from.direction_to(to)
		var bar := _box(obelisk_fx, from.lerp(to, 0.5), Vector3(0.22, 0.035, from.distance_to(to)), mat)
		bar.rotation.y = atan2(seg.x, seg.z)
		var seal := _pivot(obelisk_fx, targets[i] + Vector3(0, 2.7, 1.15))
		_ring(seal, Vector3.ZERO, 0.68, 0.045, mat, 28).rotation.x = PI * 0.5
		_box(seal, Vector3.ZERO, Vector3(0.65, 0.65, 0.05), _bronze).rotation.z = PI * 0.25
		seals.append(seal)
		if not fourth_only:
			var gate := _pivot(obelisk_fx, targets[i])
			for b in range(-4, 5):
				_box(gate, Vector3(b * 0.58, 2.45, 0.0), Vector3(0.10, 4.9, 0.10), _iron)
			for r in [0.6, 2.4, 4.2]:
				_box(gate, Vector3(0, r, 0), Vector3(5.2, 0.16, 0.16), _iron)
			vault_gates.append(gate)
	if fourth_only:
		fourth_gate = _pivot(obelisk_fx, Vector3(1.5, -5.0, -98.0))
		for b in range(-4, 5):
			_box(fourth_gate, Vector3(b * 0.58, 2.45, 0.0), Vector3(0.11, 4.9, 0.11), _iron)
		for r in [0.6, 2.4, 4.2]:
			_box(fourth_gate, Vector3(0, r, 0), Vector3(5.2, 0.18, 0.18), _gold)
		fourth_glow = OmniLight3D.new()
		fourth_glow.position = Vector3(1.5, -2.5, -101.2)
		fourth_glow.light_color = Color("#48f5c6")
		fourth_glow.omni_range = 16.0
		fourth_glow.light_energy = 1.0
		obelisk_fx.add_child(fourth_glow)

func animate_altar_unlock(key: String, t: float) -> void:
	if obelisk_blade:
		if key == "approach_obelisk":
			obelisk_blade.position = ALTAR + Vector3(0, 3.05 - 0.30 * smoothstep(0.0, 1.0, t), 0.42)
		elif key == "insert_blade":
			var plunge := smoothstep(0.15, 0.58, t)
			obelisk_blade.position = ALTAR + Vector3(0, lerpf(2.75, 1.82, plunge), lerpf(0.42, 0.36, plunge))
		else:
			obelisk_blade.position = ALTAR + Vector3(0, 1.82, 0.36)
	for i in conduit_mats.size():
		var power := 0.2
		if key == "insert_blade":
			power = 0.2 + 3.6 * smoothstep(0.45, 0.92, t)
		elif key in ["conduits", "doors_open", "converge", "chamber_reveal"]:
			power = 3.2 + 1.1 * sin(t * 10.0 + i)
		conduit_mats[i].emission_energy_multiplier = power
	for i in seals.size():
		if key == "doors_open":
			var burst := smoothstep(0.05 + i * 0.16, 0.32 + i * 0.16, t)
			seals[i].visible = burst < 0.99
			seals[i].scale = Vector3.ONE * maxf(0.001, 1.0 - burst)
			seals[i].rotation.y = t * 5.0
		elif key == "converge":
			var burst := smoothstep(0.65, 0.95, t)
			seals[i].visible = burst < 0.99
			seals[i].position = Vector3(1.5, -2.2 + 0.3 * sin(t * 4.0 + i), -96.9)
			seals[i].scale = Vector3.ONE * maxf(0.001, 1.0 - burst)
			seals[i].rotation.y = t * 6.0
		elif key == "chamber_reveal":
			seals[i].visible = false
		else:
			seals[i].visible = true
			seals[i].scale = Vector3.ONE
	for i in vault_gates.size():
		var lift := smoothstep(0.20 + i * 0.12, 0.92, t) if key == "doors_open" else 0.0
		vault_gates[i].position.y = -5.0 + 4.8 * lift
	if fourth_gate:
		var lift := smoothstep(0.15, 0.90, t) if key == "chamber_reveal" else 0.0
		fourth_gate.position.y = -5.0 + 4.9 * lift
	if fourth_glow:
		fourth_glow.light_energy = 1.5 + 8.5 * smoothstep(0.1, 0.8, t) if key == "chamber_reveal" else 1.2

## Interactive Rebirth Chamber pods + main power spine for shutdown in the True Ending.
func _build_chamber_fx() -> void:
	chamber_fx = _pivot(self, CHAMBER)
	core_mat = M.emissive_mat(Color("#4bf7cc"), 3.4).duplicate()
	_box(chamber_fx, Vector3(0, 2.3, -6.9), Vector3(0.42, 4.6, 0.42), core_mat)
	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Color("#705c38")
	hull_mat.metallic = 0.85
	hull_mat.roughness = 0.34
	var spots := [
		Vector3(-3.8, 0.0, -6.1), Vector3(0.0, 0.0, -6.5), Vector3(3.8, 0.0, -6.1),
		Vector3(-5.3, 0.0, -2.5), Vector3(5.3, 0.0, -2.5),
		Vector3(-5.3, 0.0, 2.5), Vector3(5.3, 0.0, 2.5),
	]
	for idx in spots.size():
		var pod := _pivot(chamber_fx, spots[idx])
		for y_cap: float in [0.22, 3.62]:
			_cyl(pod, Vector3(0, y_cap, 0), 0.74, 0.44, _iron, 16)
			_ring(pod, Vector3(0, y_cap + (0.20 if y_cap < 1.0 else -0.20), 0), 0.76, 0.07, _gold, 20)
		var torso := CapsuleMesh.new()
		torso.radius = 0.24
		torso.height = 1.56
		_body(pod, torso, hull_mat, Vector3(0, 1.88, 0))
		var head := SphereMesh.new()
		head.radius = 0.165
		head.height = 0.33
		_body(pod, head, _gold, Vector3(0, 2.80, 0))
		var fluid := StandardMaterial3D.new()
		fluid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fluid.albedo_color = Color("#3cf7c462")
		fluid.emission_enabled = true
		fluid.emission = Color("#3af4c0")
		fluid.emission_energy_multiplier = 2.4
		fluid.roughness = 0.14
		pod_fluids.append(fluid)
		var cyl := _cyl(pod, Vector3(0, 1.92, 0), 0.625, 3.04, fluid, 18)
		cyl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if idx < 3:
			var lamp := OmniLight3D.new()
			lamp.position = spots[idx] + Vector3(0, 2.2, 0.9)
			lamp.light_color = Color("#48f5c6")
			lamp.omni_range = 8.5
			lamp.light_energy = 2.6
			chamber_fx.add_child(lamp)
			pod_lights.append(lamp)

func animate_pods(t: float, shutting_down: bool) -> void:
	for i in pod_fluids.size():
		var power := 2.2 + 0.45 * sin(t * 3.8 + i * 0.9)
		if shutting_down:
			var off := smoothstep(0.18 + i * 0.09, 0.40 + i * 0.09, t)
			var flicker := 1.0 if off < 0.05 else (0.0 if off > 0.95 else (0.3 + 0.7 * absf(sin(t * 48.0 + i * 3.1))))
			power = lerpf(2.8, 0.0, off) * flicker
			pod_fluids[i].albedo_color.a = lerpf(0.42, 0.16, off)
		pod_fluids[i].emission_energy_multiplier = power
	for i in pod_lights.size():
		var off := smoothstep(0.20 + i * 0.14, 0.62 + i * 0.14, t) if shutting_down else 0.0
		pod_lights[i].light_energy = lerpf(2.6, 0.0, off)
	if core_mat:
		var dim := smoothstep(0.12, 0.45, t) if shutting_down else 0.0
		core_mat.emission_energy_multiplier = lerpf(3.6, 0.0, dim)
		core_mat.albedo_color = Color("#4bf7cc").lerp(Color("#101b1d"), dim)

func _build_shock_and_sparks() -> void:
	shock_mat = StandardMaterial3D.new()
	shock_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shock_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shock_mat.albedo_color = Color("#92ebffbb")
	shock_mat.emission_enabled = true
	shock_mat.emission = Color("#74e4ff")
	shock_mat.emission_energy_multiplier = 3.2
	shockwave = _ring(self, Vector3.ZERO, 1.0, 0.12, shock_mat, 36)
	shockwave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shockwave.visible = false

	spark_root = _pivot(self)
	var shower := MultiMeshInstance3D.new()
	var dot := SphereMesh.new()
	dot.radial_segments = 6
	dot.rings = 4
	dot.radius = 0.015
	dot.height = 0.030
	dot.material = M.emissive_mat(Color("#7eeaff"), 2.8)
	sparks = MultiMesh.new()
	sparks.transform_format = MultiMesh.TRANSFORM_3D
	sparks.mesh = dot
	sparks.instance_count = 84
	shower.multimesh = sparks
	shower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spark_root.add_child(shower)

func pulse_shock(at: Vector3, t: float, color: Color, radius := 4.4) -> void:
	if not shockwave:
		return
	var u := clampf(t, 0.0, 1.0)
	shockwave.visible = u > 0.0 and u < 1.0
	if not shockwave.visible:
		return
	shockwave.position = at + Vector3.UP * 0.06
	var r := lerpf(0.35, radius, smoothstep(0.0, 1.0, u))
	shockwave.scale = Vector3(r, 1.0, r)
	shock_mat.albedo_color = Color(color, (1.0 - u) * 0.85)
	shock_mat.emission = color

func burst_sparks(origin: Vector3, t: float, inward := false) -> void:
	if not sparks or not spark_root:
		return
	spark_root.position = origin
	var life := clampf(t, 0.0, 1.0)
	for i in sparks.instance_count:
		var ang := float(i) * 2.399963
		var elev := -0.25 + 1.35 * fposmod(float(i) * 0.371, 1.0)
		var speed := 0.55 + 1.45 * fposmod(float(i) * 0.713, 1.0)
		var dir := Vector3(cos(ang), elev, sin(ang)).normalized()
		var dist := speed * (1.0 - life) if inward else speed * life
		var pos := dir * dist + (Vector3.ZERO if inward else Vector3.DOWN * 0.75 * life * life)
		var sc := maxf(0.01, sin(PI * life) * (0.55 + 0.65 * fposmod(float(i) * 0.53, 1.0)))
		sparks.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), pos))
