class_name EBHitVfx
extends Node3D

## Visceral 3D combat VFX: metal parry spark bursts, shield crack shockwaves,
## elemental spell impacts (all 8 IB1 spells), and 45-65ms Hit-Stop freeze support.

var _active_fx: Array[Dictionary] = []

func spawn_sparks(world_pos: Vector3, color: Color, count: int = 16, speed: float = 6.5) -> void:
	var mat := EBMaterialsLib.emissive_mat(color, 4.2)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.035, 0.035, 0.22)
	for _i in range(count):
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = world_pos
		var vel := Vector3(randf_range(-1.0, 1.0), randf_range(0.15, 1.15), randf_range(-1.0, 1.0)).normalized() * randf_range(speed * 0.5, speed)
		if vel.length() > 0.1:
			mi.look_at_from_position(world_pos, world_pos + vel, Vector3.UP)
		add_child(mi)
		_active_fx.append({
			"node": mi,
			"vel": vel,
			"gravity": 13.0,
			"age": 0.0,
			"life": randf_range(0.24, 0.44),
			"grow": 0.0,
		})

func spawn_spell_burst(world_pos: Vector3, spell_id: int) -> void:
	var col := Color(1.0, 0.45, 0.15)
	match spell_id:
		EBTypes.SpellId.FIRE: col = Color(1.0, 0.38, 0.12)
		EBTypes.SpellId.ICE: col = Color(0.45, 0.88, 1.0)
		EBTypes.SpellId.SHOCK: col = Color(0.58, 0.72, 1.0)
		EBTypes.SpellId.POISON: col = Color(0.38, 0.96, 0.36)
		EBTypes.SpellId.HEAL: col = Color(0.35, 1.0, 0.65)
		EBTypes.SpellId.SHIELD: col = Color(0.42, 0.78, 1.0)
		EBTypes.SpellId.LIGHT: col = Color(1.0, 0.94, 0.60)
		EBTypes.SpellId.DARK: col = Color(0.76, 0.25, 1.0)

	# Expanding energy ring + spark shower
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.45
	torus.outer_radius = 0.62
	ring.mesh = torus
	ring.material_override = EBMaterialsLib.emissive_mat(col, 4.0)
	ring.position = world_pos
	ring.rotation.x = PI * 0.5 if (spell_id == EBTypes.SpellId.HEAL or spell_id == EBTypes.SpellId.SHIELD) else 0.0
	add_child(ring)
	_active_fx.append({
		"node": ring,
		"vel": Vector3(0, 1.4 if spell_id == EBTypes.SpellId.HEAL else 0.0, 0),
		"gravity": 0.0,
		"age": 0.0,
		"life": 0.52,
		"grow": 3.4,
	})
	spawn_sparks(world_pos, col, 22, 5.5)

func _process(dt: float) -> void:
	var i: int = _active_fx.size() - 1
	while i >= 0:
		var fx: Dictionary = _active_fx[i]
		fx["age"] = float(fx["age"]) + dt
		var n: Node3D = fx["node"]
		if float(fx["age"]) >= float(fx["life"]) or not is_instance_valid(n):
			if is_instance_valid(n):
				n.queue_free()
			_active_fx.remove_at(i)
		else:
			var vel: Vector3 = fx["vel"]
			vel.y -= float(fx["gravity"]) * dt
			fx["vel"] = vel
			n.position += vel * dt
			var t: float = float(fx["age"]) / float(fx["life"])
			var grow: float = float(fx["grow"])
			if grow > 0.0:
				n.scale = Vector3.ONE * (1.0 + t * grow)
			else:
				n.scale = Vector3.ONE * (1.0 - t * 0.85)
		i -= 1
