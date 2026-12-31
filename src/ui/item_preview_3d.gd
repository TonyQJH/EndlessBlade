class_name EBItemPreview3D
extends "res://src/ui/preview_orbit.gd"

## Isolated equipment inspector. Every selection resets the camera and uses
## the same imported mesh, shaft frame and material finish as the live rig.
const Fit = preload("res://src/characters/gear_fit.gd")
const Glyph = preload("res://src/ui/effect_glyph.gd")

var _id := ""
var _span := Vector2.ONE

func _ready() -> void:
	super()
	custom_minimum_size = custom_minimum_size.max(Vector2(260, 260))

	var key_light := DirectionalLight3D.new()
	key_light.light_color = Color(0.95, 0.92, 0.88)
	key_light.light_energy = 2.2
	key_light.rotation_degrees = Vector3(-35, 38, 0)
	_stage.add_child(key_light)

	var rim_light := OmniLight3D.new()
	rim_light.light_color = Color(0.55, 0.82, 1.0)
	rim_light.light_energy = 2.8
	rim_light.position = Vector3(-1.4, 1.0, -1.2)
	_stage.add_child(rim_light)

	var fill := OmniLight3D.new()
	fill.position = Vector3(0.9, 0.6, 1.7)
	fill.light_energy = 1.4
	_stage.add_child(fill)

	_cam.position = Vector3(0, 0, 4)
	resized.connect(_fit)
	_fit()

func _fit() -> void:
	var aspect := size.x / maxf(1.0, size.y)
	_cam.size = maxf(_span.y, _span.x / maxf(0.1, aspect)) * 1.18

func show_item(item_id: String) -> void:
	if _turntable == null or _id == item_id:
		return
	_id = item_id
	for c in _turntable.get_children():
		c.free()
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
			var def: Dictionary = EBAssetRegistry.WEAPONS[mkey]
			var inst := (load(def.path) as PackedScene).instantiate() as Node3D
			inst.transform = Fit.weapon(def, 1.0)
			inst.position.y -= ((inst.transform * def.pommel).y + (inst.transform * def.tip).y) * 0.5
			if def.has("heel"):
				inst.position.x -= ((inst.transform * def.pommel).x + (inst.transform * def.tip).x) * 0.5
			# Tilt the entire object around its centre, not around the grip.
			inst.transform = inst.transform.rotated(Vector3.BACK, -0.36)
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
	mount.rotation_degrees = Vector3(124, 0, -18)
	mount.position.y = -0.07
	var metal := EBMaterialsLib.armor_metal(tint)
	var trim := EBMaterialsLib.armor_metal(Color("#e3b977"))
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
		var radius := 0.115 + 0.006 * int(spell.level)
		var color: Color = Glyph.COLORS[EBTypes.spell_to_element(spell.id)]
		if spell.id == EBTypes.SpellId.HEAL:
			color = Color("#5bdfa0")
		elif spell.id == EBTypes.SpellId.SHIELD:
			color = Glyph.BLUE
		var crystal := EBMaterialsLib.armor_metal(color, color, 0.36)
		_setting(stone, facets, radius * 0.78, radius, 0.08, 0.012, trim)
		_setting(stone, facets, radius * 0.92, radius * 0.51, 0.085, 0.092, crystal)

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
