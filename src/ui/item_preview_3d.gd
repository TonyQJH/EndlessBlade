class_name EBItemPreview3D
extends "res://src/ui/preview_orbit.gd"

## Isolated equipment inspector. Every selection resets the camera and uses
## the same imported mesh, shaft frame and material finish as the live rig.
const Fit = preload("res://src/characters/gear_fit.gd")
const Glyph = preload("res://src/ui/effect_glyph.gd")

var _id := ""
var _span := Vector2.ONE
var _weight := -1.0
var _breath := preload("res://src/characters/breath_cycle.gd").new()

func _ready() -> void:
	super()
	custom_minimum_size = custom_minimum_size.max(Vector2(260, 260))

	light_portrait(Vector3.ZERO, 0.72)
	_cam.position = Vector3(0, 0, 4)
	resized.connect(_fit)
	_fit()

func _fit() -> void:
	var aspect := size.x / maxf(1.0, size.y)
	_cam.size = maxf(_span.y, _span.x / maxf(0.1, aspect)) * 1.13

func _process(delta: float) -> void:
	super(delta)
	if _weight < 0.0 or not _auto_spin:
		return
	# The isolated blade echoes the hand's idle arc. A manual inspection
	# freezes the display angle; only a new selection resumes the turntable.
	_breath.advance(delta, false, false, 0.0, _weight)
	_turntable.rotation.z = 0.032 * _breath.point
	_turntable.position.y = 0.011 * _breath.wrist

func show_item(item_id: String) -> void:
	if _turntable == null or _id == item_id:
		return
	_id = item_id
	for c in _turntable.get_children():
		c.free()
	_weight = -1.0
	_turntable.rotation.z = 0.0
	_turntable.position.y = 0.0
	reset_view(-0.24)
	var item: Dictionary = EBItemCatalog.get_item(item_id)
	if item.is_empty():
		return
	var slot: int = int(item["slot"])
	var mkey: String = str(item.get("mesh_key", ""))
	var tint := Color.from_string(str(item.get("color", "#c0cad8")), Color.WHITE)
	var glow := Color.from_string(str(item.get("glow", "")), Color.TRANSPARENT)

	match slot:
		EBTypes.EquipSlot.WEAPON:
			_weight = EBEnemyCatalog.Motion.leverage(mkey)
			var def: Dictionary = EBAssetRegistry.WEAPONS[mkey]
			var inst := (load(def.path) as PackedScene).instantiate() as Node3D
			inst.transform = Fit.weapon(def, 1.0)
			inst.position.y -= ((inst.transform * def.pommel).y + (inst.transform * def.tip).y) * 0.5
			if def.has("heel"):
				inst.position.x -= ((inst.transform * def.pommel).x + (inst.transform * def.tip).x) * 0.5
			# Tilt the entire object around its centre, not around the grip.
			inst.transform = inst.transform.rotated(Vector3.BACK, -0.48)
			Fit.finish(inst, tint, glow)
			_turntable.add_child(inst)
			_span = Vector2(1.14, 1.12) if def.has("heel") else Vector2(0.80, 1.02)
		EBTypes.EquipSlot.SHIELD:
			var def: Dictionary = EBAssetRegistry.SHIELDS[mkey]
			var inst := (load(def.path) as PackedScene).instantiate() as Node3D
			inst.transform = Fit.shield(def, 1.0, 0.16)
			Fit.finish(inst, tint, glow)
			_turntable.add_child(inst)
			_turntable.add_child(Fit.shield_grip(def, 1.0, 0.16))
			_span = Vector2(1.12, 1.10)
		EBTypes.EquipSlot.HELM:
			var def: Dictionary = EBAssetRegistry.HELMETS[mkey]
			var decorated := def.has("shell") or not str(item.crest).is_empty()
			var inst := Fit.helmet(def, 1.0, item.crest)
			inst.position.y = -0.63 if decorated else -0.5
			Fit.finish(inst, tint, glow)
			_turntable.add_child(inst)
			_span = Vector2(1.44, 1.37) if decorated else Vector2(1.16, 1.04)
		EBTypes.EquipSlot.RING:
			_build_ring(item, tint)
			_span = Vector2(1.05, 1.10)
		EBTypes.EquipSlot.ARMOR:
			var rig := EBSkinnedRig.new()
			_turntable.add_child(rig)
			rig.display_armor(item)
			rig.position.y = -rig.rig_height * 0.50
			_span = Vector2(1.48, rig.rig_height)
	_fit()

# Each spell is a stone. Its cut and setting vary with spell level; a ring
# with two spells should be recognisable before the player reads its name.
func _build_ring(item: Dictionary, tint: Color) -> void:
	var mount := Node3D.new()
	_turntable.add_child(mount)
	mount.rotation_degrees = Vector3(138, -12, -16)
	mount.position.y = -0.07
	var metal := EBMaterialsLib.armor_metal(tint)
	var trim := EBMaterialsLib.armor_metal(Color("#e3b977")).duplicate() as StandardMaterial3D
	trim.roughness = 0.24
	for edge in [-1, 0, 1]:
		var band := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.27 if edge == 0 else 0.324
		torus.outer_radius = 0.41 if edge == 0 else 0.371
		band.mesh = torus
		band.material_override = metal if edge == 0 else trim
		band.position.y = edge * 0.063
		mount.add_child(band)
	var spells: Array = item.spells
	for i in spells.size():
		var spell: Dictionary = spells[i]
		var normal := Vector3.FORWARD.rotated(Vector3.UP, (i - (spells.size() - 1) * 0.5) * 0.63)
		var stone := Node3D.new()
		mount.add_child(stone)
		stone.transform = Transform3D(Basis(Quaternion(Vector3.UP, normal)), normal * 0.39)
		var facets := 4 + int(spell.level)
		var radius := 0.10 + 0.004 * int(spell.level)
		var color: Color = Glyph.COLORS[EBTypes.spell_to_element(spell.id)]
		if spell.id == EBTypes.SpellId.HEAL:
			color = Color("#5bdfa0")
		elif spell.id == EBTypes.SpellId.SHIELD:
			color = Glyph.BLUE
		_setting(stone, facets, radius * 0.73, radius, 0.076, 0.012, trim)
		_setting(stone, facets, radius * 1.06, radius * 1.04, 0.013, 0.048, trim)
		_cut_stone(stone, facets, radius * 0.94, color)

func _cut_stone(parent: Node3D, sides: int, radius: float, tint: Color) -> void:
	# Two staggered cuts catch the opposing rim lights as the ring turns.
	# Keep the colour per face; sharing normals turns the gem into a dome.
	var cut := SurfaceTool.new()
	cut.begin(Mesh.PRIMITIVE_TRIANGLES)
	var colour := Color.from_hsv(tint.h, maxf(tint.s, 0.76), 0.95)
	var crown := Vector3.UP * 0.125
	var angle := TAU / sides
	for i in sides:
		var base := Vector3.UP * 0.054
		var table := Vector3.UP * 0.115
		var a := base + Vector3.RIGHT.rotated(Vector3.UP, angle * i) * radius
		var b := base + Vector3.RIGHT.rotated(Vector3.UP, angle * (i + 1)) * radius
		var c := table + Vector3.RIGHT.rotated(Vector3.UP, angle * (i + 0.5)) * radius * 0.54
		var d := table + Vector3.RIGHT.rotated(Vector3.UP, angle * (i + 1.5)) * radius * 0.54
		_face(cut, a, b, c, colour.darkened(0.24 if i % 2 else 0.49))
		_face(cut, c, b, d, colour.lightened(0.38 if i % 3 == 0 else 0.1))
		_face(cut, c, d, crown, colour.darkened(0.25 if i % 2 else 0.08))
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.metallic = 0.32
	material.roughness = 0.13
	material.emission_enabled = true
	material.emission = colour
	material.emission_energy_multiplier = 0.12
	var gem := MeshInstance3D.new()
	gem.mesh = cut.commit()
	gem.material_override = material
	parent.add_child(gem)

func _face(cut: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, colour: Color) -> void:
	cut.set_normal((b - a).cross(c - a).normalized())
	cut.set_color(colour)
	# Godot front faces wind clockwise.
	cut.add_vertex(a)
	cut.add_vertex(c)
	cut.add_vertex(b)

func _setting(parent: Node3D, facets: int, base: float, top: float, height: float, y: float, mat: Material) -> void:
	var cut := CylinderMesh.new()
	cut.bottom_radius = base
	cut.top_radius = top
	cut.radial_segments = facets
	cut.height = height
	var part := MeshInstance3D.new()
	part.mesh = cut
	part.material_override = mat
	part.position.y = y
	parent.add_child(part)
