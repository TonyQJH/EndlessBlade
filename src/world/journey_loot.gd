extends Node3D

## Everything below this root is disposable. The map may hide, disable or
## remove the original prop immediately after build(), or even rebuild.
const Works := preload("res://src/world/journey_works.gd")
const Glints := preload("res://src/world/journey_glints.gd")
const Pose := preload("res://src/world/journey_pose.gd")
const Kind := EBInteractable.Kind
const GOLD := Color("#ffbb47")
const RUBY := Color("#ff4658")
const HINGE := Vector3(0, 0.275, -0.186)
const DROPS := 18

static var _chest_parts: Array[ArrayMesh] = []
static var _coin: ArrayMesh

var kind: int
var age := 0.0
var duration: float
var prop := Node3D.new()
var lid: Node3D
var coins: MultiMesh
var _glints: Glints
var _halo: Glints
var _rays: Glints
var _lamp := OmniLight3D.new()

func build(it: EBInteractable, sfx: Node) -> void:
	kind = it.kind
	global_position = it.global_position
	add_child(prop)
	if is_instance_valid(it.visual_node):
		_copy(it.visual_node)
	add_child(_lamp)
	_lamp.omni_range = 3.25
	_lamp.light_energy = 0.0
	_lamp.light_color = RUBY if kind == Kind.POTION else GOLD
	_halo = Glints.new(self, 2, _lamp.light_color, 1.3)
	match kind:
		Kind.POTION:
			duration = 1.23
			_glints = Glints.new(self, DROPS, Color("#ff869a"), 3.6, 1.3)
			sfx.play("potion_pickup", -4.0)
		Kind.CHEST:
			duration = 1.95
			_make_coins(21)
			_rays = Glints.new(self, 7, GOLD, 1.28, 0.0, true)
			sfx.play("chest_open", -5.0)
		_:
			duration = 1.04
			_make_coins(11)
			sfx.play("coin")

func _copy(source: Node3D) -> void:
	var meshes := source.find_children("*", "MeshInstance3D", true, false)
	if source is MeshInstance3D:
		meshes.push_front(source)
	for original: MeshInstance3D in meshes:
		if not original.mesh:
			continue
		var local := global_transform.affine_inverse() * original.global_transform
		if kind == Kind.CHEST and original.mesh is ArrayMesh and not lid:
			_split_chest(original.mesh)
			var body := Works.mount(prop, _chest_parts[0])
			body.transform = local
			lid = Node3D.new()
			body.add_child(lid)
			lid.position = HINGE
			Works.mount(lid, _chest_parts[1], -HINGE)
			continue
		var copy := Works.mount(prop, original.mesh)
		copy.transform = local
		copy.material_override = original.material_override
		for i in original.mesh.get_surface_count():
			copy.set_surface_override_material(i, original.get_surface_override_material(i))
			if kind == Kind.POTION:
				var source_mat := original.get_active_material(i) as StandardMaterial3D
				if source_mat:
					# A little transmitted red, independent of whether a torch
					# happens to be in front of or behind the lifted glass.
					var glass := source_mat.duplicate() as StandardMaterial3D
					glass.emission_enabled = true
					glass.emission = Color("#ad0925")
					glass.emission_energy_multiplier = 0.63
					glass.metallic = 0.28
					glass.roughness = 0.32
					copy.set_surface_override_material(i, glass)

## The imported ironbound chest already has a lining and a slightly open
## lid, but they share one indexed surface. Its only seam crossings are
## on the hinge. Partition the index buffer once, retaining the original
## normals, tangents, UVs and PBR material. Never edit the shared GLB.
static func _split_chest(source: ArrayMesh) -> void:
	if not _chest_parts.is_empty():
		return
	var arrays := source.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var parts := [PackedInt32Array(), PackedInt32Array()]
	for i in range(0, index.size(), 3):
		var a := index[i]
		var b := index[i + 1]
		var c := index[i + 2]
		var upper := points[a].y + points[b].y + points[c].y > HINGE.y * 3.0
		var part: PackedInt32Array = parts[int(upper)]
		part.push_back(a)
		part.push_back(b)
		part.push_back(c)
	for indices: PackedInt32Array in parts:
		var mesh := ArrayMesh.new()
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, source.surface_get_material(0))
		_chest_parts.append(mesh)

func _make_coins(count: int) -> void:
	if not _coin:
		var face := StandardMaterial3D.new()
		face.albedo_color = Color("#ffb834")
		face.roughness = 0.27
		face.metallic = 0.62
		face.emission_enabled = true
		face.emission = Color("#f78f22")
		face.emission_energy_multiplier = 0.28
		var edge := EBMaterialsLib.emissive_mat(Color("#ffcf63"), 0.42)
		var mint := Works.Casting.new()
		mint.drum(face, Vector3.ZERO, 0.088, 0.022, 20)
		for side: float in [-1.0, 1.0]:
			mint.ring(edge, side * 0.011, 0.074, 0.006, 20)
			mint.box(edge, Vector3.UP * side * 0.012, Vector3(0.053, 0.008, 0.053), Basis(Vector3.UP, PI * 0.25))
		_coin = mint.finish()
	var shower := MultiMeshInstance3D.new()
	coins = MultiMesh.new()
	coins.transform_format = MultiMesh.TRANSFORM_3D
	coins.mesh = _coin
	coins.instance_count = count
	shower.multimesh = coins
	shower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shower)
	_glints = Glints.new(self, count, Color("#fff2a8"), 1.87, 1.0)

func advance(dt: float, rig: EBSkinnedRig, sfx: Node, newest: bool) -> void:
	var before := age
	age += dt
	var chest := kind == Kind.CHEST
	var bottle := kind == Kind.POTION
	if newest and rig._pose in ["idle", "walk", "run"]:
		var bow := 0.31 if chest else 0.19 if bottle else 0.13
		var lift := 0.64 if chest else 0.54 if bottle else 0.32
		var receive := 1.26 if chest else 0.86 if bottle else 0.68
		var reach := smoothstep(0.0, bow, age) * (1.0 - smoothstep(bow, lift + 0.13, age))
		var catch := smoothstep(bow, lift, age) * (1.0 - smoothstep(receive, duration - 0.02, age))
		Pose.new().gather(rig, dt, global_position, reach, catch, 1.0 if chest else 0.64)
	var hand := to_local(rig.casting_hand())
	if bottle:
		_bottle(hand)
		return
	if chest:
		_chest()
		if before < 0.44 and age >= 0.44:
			sfx.play("coin", -5.0)
	else:
		var rise := smoothstep(0.0, 0.14, age)
		var scatter := smoothstep(0.09, 0.33, age)
		prop.position.y = 0.14 * rise
		prop.scale = Vector3(1.0 + 0.25 * rise, 1.0 - 0.35 * rise, 1.0 + 0.25 * rise) * maxf(0.001, 1.0 - scatter)
		_lamp.position = Vector3.UP * 0.54
		_lamp.light_energy = 1.32 * sin(PI * smoothstep(0.0, 0.69, age))
		_halo.put(0, Vector3.UP * 0.22, 1.54 * sin(PI * smoothstep(0.0, 0.40, age)))
	var clink := 1.14 if chest else 0.57
	if before < clink and age >= clink:
		sfx.play("coin", -9.0, 0.03, 1.22)
	_scatter(hand, chest)

func _chest() -> void:
	var open := smoothstep(0.16, 0.57, age)
	var recoil := sin(PI * smoothstep(0.43, 0.73, age))
	if lid:
		lid.rotation.x = 0.105 * sin(PI * smoothstep(0.0, 0.16, age)) - open * 1.23 - recoil * 0.116
	var fade := smoothstep(1.53, 1.93, age)
	prop.position.y = 0.037 * recoil - 0.16 * fade
	prop.scale = Vector3.ONE * maxf(0.001, 1.0 - fade)
	var shine := smoothstep(0.19, 0.51, age) * (1.0 - smoothstep(0.84, 1.65, age))
	_lamp.position = Vector3.UP * (0.56 + open * 0.21)
	_lamp.light_energy = shine * (1.21 + 0.14 * sin(age * 32))
	_halo.put(0, Vector3.UP * 0.56, shine * 1.88, shine * 0.97)
	for i in 7:
		var tilt := (i - 3.0) * 0.165 + 0.048 * sin(age * 3.0 + i)
		var size := (1.34 + 0.38 * sin(i * 2.41 + age * 4.0)) * shine
		var center := Vector3.UP * 0.4 + Vector3.UP.rotated(Vector3.BACK, tilt) * size * 0.5
		_rays.put(i, center, 0.32 * shine, size, tilt)

func _scatter(hand: Vector3, chest: bool) -> void:
	var elapsed := age - (0.41 if chest else 0.055)
	for i in coins.instance_count:
		var coin := coin_pose(i, elapsed, hand, chest)
		coins.set_instance_transform(i, coin)
		var wink := pow(maxf(0.0, cos(i * 3.68 + age * 19.0)), 5.0)
		_glints.put(i, coin.origin + Vector3(0.049, 0.054, 0.023), coin.basis.x.length() * (0.061 + 0.19 * wink))
	_halo.put(1, hand, 0.75 * sin(PI * smoothstep(0.42, 0.98 if chest else 0.89, elapsed)))

static func coin_pose(i: int, elapsed: float, hand: Vector3, chest: bool) -> Transform3D:
	var seed := fposmod(0.618 * i, 1.0)
	var t := elapsed - seed * (0.27 if chest else 0.13)
	var angle := i * 2.40
	var radial := Vector3(cos(angle), 0.0, sin(angle))
	var fly := clampf(t / (0.49 if chest else 0.35), 0.0, 1.0)
	var grab := smoothstep(0.33 + 0.12 * seed, (0.83 if chest else 0.68) + 0.12 * seed, t)
	var out := 1.0 - (1.0 - fly) * (1.0 - fly)
	var p := Vector3.UP * (0.48 if chest else 0.15) + radial * ((0.43 + seed * 0.64) * out)
	p.y += (1.05 + 0.44 * sin(2.76 * i)) * fly * (2.63 - 1.7 * fly)
	p = p.lerp(hand, grab) + Vector3.UP * (sin(PI * grab) * (0.38 + seed * 0.25))
	var size := smoothstep(0.0, 0.082, t) * (1.0 - smoothstep(0.75, 1.0, grab))
	var spin := Basis(Vector3.UP, angle + t * 4.05) * Basis(Vector3.RIGHT, t * 14.5 + i)
	return Transform3D(spin.scaled(Vector3.ONE * maxf(size, 0.0001)), p)

func _bottle(hand: Vector3) -> void:
	var rise := smoothstep(0.02, 0.5, age)
	var grab := smoothstep(0.40, 0.91, age)
	var pocket := smoothstep(0.83, 1.05, age)
	var tip := sin(PI * smoothstep(0.08, 0.97, age))
	prop.position = Vector3.UP * (0.90 * rise + 0.12 * tip)
	prop.position = prop.position.lerp(hand - Vector3.UP * 0.24, grab)
	prop.position.y += 0.31 * sin(PI * grab)
	prop.rotation = Vector3(0, rise * 2.72, -0.51 * tip + 0.22 * grab)
	prop.scale = Vector3.ONE * maxf(0.001, 1.0 - pocket)
	var center := prop.position + Vector3.UP * 0.23
	var glow := smoothstep(0.0, 0.17, age) * (1.0 - smoothstep(0.83, 1.16, age))
	_lamp.position = center + Vector3.UP * 0.22
	_lamp.light_energy = 0.93 * glow
	_halo.put(0, center, 1.24 * glow)
	_halo.put(1, hand, 0.79 * sin(PI * smoothstep(0.66, 1.18, age)))
	for i in DROPS:
		var u := i / float(DROPS)
		var a := 4.0 * PI * u + age * 6.24
		var radius := (0.36 - u * 0.13) * (1.0 - pocket)
		var p := center + Vector3(cos(a) * radius, u * 0.96 - 0.48, sin(a) * radius)
		p.y -= rise * (1.0 - u) * 0.29
		_glints.put(i, p.lerp(hand, pocket), glow * (0.095 + 0.071 * cos(i + age * 17.0)))
