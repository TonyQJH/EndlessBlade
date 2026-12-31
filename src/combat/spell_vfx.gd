extends "res://src/combat/spell_batch.gd"

## Presentation only. The combat engine already resolved the spell on release.
## A ring has one charge, but damage ticks from several elements can coexist.
signal impact

const Spell := EBTypes.SpellId
const El := EBTypes.Element
const LIFE := 0.68
const CONTACT := 0.10
const TICK_LIFE := 0.19
const HUES := { # Linear light, not UI colours.
	Spell.FIRE: Color(1.0, 0.16, 0.008),
	Spell.ICE: Color(0.09, 0.63, 1.0),
	Spell.SHOCK: Color(0.12, 0.24, 1.0),
	Spell.POISON: Color(0.15, 0.86, 0.024),
	Spell.HEAL: Color(0.07, 1.0, 0.47),
	Spell.SHIELD: Color(0.075, 0.37, 1.0),
	Spell.LIGHT: Color(1.0, 0.63, 0.13),
	Spell.DARK: Color(0.34, 0.019, 1.0),
}
const TICKS := {El.FIRE: Spell.FIRE, El.SHOCK: Spell.SHOCK, El.POISON: Spell.POISON, El.LIGHT: Spell.LIGHT}
var spell := Spell.NONE
var age := 0.0
var _hero: EBSkinnedRig
var _foe: EBSkinnedRig
var _drawing := false
var _trace := PackedVector2Array()
var _pulses := {}
var _rank := 1
var _resisted := false
var _draining := false
var _end_at := LIFE
var _hue := Color.WHITE
var _focus := Vector3.ZERO
var _radius := 0.0
var _power := 0.0

func _ready() -> void:
	set_process(false)

func channel(hero: EBSkinnedRig) -> void:
	_hero = hero
	spell = Spell.NONE
	_trace.clear()
	_drawing = true
	age = 0.0
	set_process(true)

func cancel_channel() -> void:
	if not _drawing:
		return
	_drawing = false
	if _pulses.is_empty():
		clear_effects()
	else:
		# Drop the hand light now, keeping live status pulses.
		_process(0.0)

func cast(hero: EBSkinnedRig, foe: EBSkinnedRig, event: Dictionary, stroke: PackedVector2Array) -> void:
	if not HUES.has(event.spell):
		return
	_hero = hero
	_foe = foe
	spell = event.spell
	_hue = HUES[spell]
	_rank = clampi(event.level, 1, 6)
	_resisted = event.get("resisted", false)
	_draining = spell == Spell.DARK and event.get("healed", 0) > 0
	_drawing = false
	age = 0.0
	_end_at = LIFE
	# Bounded even for high-rate stylus input. Keep the actual stroke,
	# including its start, direction and imperfections, not the guide glyph.
	_trace = EBRuneRecognizer._resample(stroke, 29) if stroke.size() > 1 else PackedVector2Array()
	set_process(true)

func yield_to_windup() -> void:
	# A cast in neutral doesn't buy another 0.75 s. Clear the foreground
	# promptly if the next attack starts while the spell is still visible.
	if spell != Spell.NONE:
		_end_at = minf(_end_at, age + 0.17)

func damage_tick(foe: EBSkinnedRig, element: int) -> void:
	if TICKS.has(element):
		_foe = foe
		_pulses[element] = 0.0
		set_process(true)

func clear_effects() -> void:
	spell = Spell.NONE
	_drawing = false
	_draining = false
	_trace.clear()
	_pulses.clear()
	_hero = null
	_foe = null
	_energy = 0.0
	_used = 0
	_solid = 0
	_end_batch()
	set_process(false)

func _process(dt: float) -> void:
	var previous := age
	age += dt
	if _drawing and not is_instance_valid(_hero):
		_drawing = false
	if spell != Spell.NONE and (age >= _end_at or not is_instance_valid(_hero) or not is_instance_valid(_foe)):
		spell = Spell.NONE
		_trace.clear()
	var camera := get_viewport().get_camera_3d()
	_begin_batch(camera)
	if _drawing:
		var hand := _hero.casting_hand()
		var strength := 0.76 + 0.16 * sin(age * 9.0)
		var blue := Color(0.18, 0.64, 1.0)
		_sprite(Shape.GLOW, hand, Vector2.ONE * 0.48, blue, strength)
		_sprite(Shape.STAR, hand, Vector2.ONE * 0.22, blue, strength * 1.4)
		_illuminate(hand, blue, 1.15, strength * 0.46)
	elif spell != Spell.NONE:
		if previous < CONTACT and age >= CONTACT and _end_at == LIFE and not _resisted and spell not in [Spell.HEAL, Spell.SHIELD]:
			impact.emit()
		_draw_cast(camera)
	for el in _pulses.keys():
		_pulses[el] += dt
		if _pulses[el] >= TICK_LIFE or not is_instance_valid(_foe):
			_pulses.erase(el)
		else:
			_draw_tick(camera, TICKS[el], _pulses[el] / TICK_LIFE)
	if not _drawing and spell == Spell.NONE and _pulses.is_empty():
		clear_effects()
	else:
		_end_batch()

## A raised plate must not slice a circle in half. Move the foreground just
## past it on the sightline, correcting perspective so the circle doesn't
## breathe with the wrist. The caster and scenery still occlude the effect.
func _aim(camera: Camera3D, actor: EBSkinnedRig, shield := false) -> bool:
	var point := actor.shield_contact(0.0) if shield else actor.spell_target()
	var size := actor.rig_height * (0.37 if actor == _hero else 0.46)
	_focus = point
	_radius = size
	if not camera:
		return true
	var depth := (_eye.origin - point).dot(_eye.basis.z)
	if depth <= camera.near:
		return false
	var bias := size * 0.69
	if actor == _foe and actor.shield_height() > 0.0:
		var front := (actor.shield_contact(0.0) - point).dot(_eye.basis.z)
		bias = maxf(bias, front + actor.shield_height() * 0.42)
	bias = minf(bias, (depth - camera.near) * 0.34)
	var span := 2.0 / camera.get_camera_projection().y.y
	var perspective := 1.0
	if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		_focus += _eye.basis.z * bias
	else:
		_focus = point.lerp(_eye.origin, bias / depth)
		span *= depth
		perspective = (depth - bias) / depth
	_radius = clampf(size * 1.11, span * 0.14, span * 0.235) * perspective
	return true

func _draw_cast(camera: Camera3D) -> void:
	var self_cast := spell in [Spell.HEAL, Spell.SHIELD]
	var actor := _hero if self_cast else _foe
	if not _aim(camera, actor, spell == Spell.SHIELD):
		return
	_radius *= 1.0 + 0.025 * (_rank - 1)
	if _resisted:
		_radius *= 0.68
	var hand := _hero.casting_hand()
	var release := smoothstep(0.0, 0.145, age)
	var t := clampf((age - 0.055) / (LIFE - 0.055), 0.0, 1.0)
	var fade := 1.0 - smoothstep(_end_at - 0.12, _end_at, age)
	_power = smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.42, 1.0, t)) * fade
	if _resisted:
		_power *= 0.43 * (1.0 - smoothstep(0.22, 0.60, t))
	var warmth := 0.42 * (1.0 - release) + _power * (1.0 - smoothstep(0.15, 0.56, t))
	_illuminate(hand.lerp(_focus, release), _hue, _radius * 2.9, warmth * 1.92 * fade)
	if age < 0.22:
		_release(camera, hand, release, fade)
	if _power < 0.001:
		return
	match spell:
		Spell.FIRE: _fire(t)
		Spell.ICE: _frost(t)
		Spell.SHOCK: _storm(t, hand)
		Spell.POISON: _venom(t)
		Spell.HEAL: _renew(t)
		Spell.SHIELD: _reforge(t)
		Spell.LIGHT: _sun(t)
		Spell.DARK: _eclipse(t)

func _release(camera: Camera3D, hand: Vector3, travel: float, fade: float) -> void:
	var gain := (1.0 - smoothstep(0.065, 0.22, age)) * fade
	if camera and not _trace.is_empty() and travel < 0.96:
		var depth := (_eye.origin - _focus).dot(_eye.basis.z)
		var previous := camera.project_position(_trace[0], depth).lerp(_focus, travel)
		for i in range(1, _trace.size()):
			var point := camera.project_position(_trace[i], depth).lerp(_focus, travel)
			_thread(previous, point, _radius * 0.17, _hue, gain * 1.35 * (1.0 - travel * travel))
			previous = point
	var tip := hand.lerp(_focus, travel) + Vector3.UP * (_radius * 0.28 * sin(PI * travel))
	_sprite(Shape.GLOW, tip, Vector2.ONE * _radius, _hue, gain * 1.65)
	_sprite(Shape.STAR, tip, Vector2.ONE * _radius * 0.58, _hue, gain * 2.4)
	for i in 3:
		var bend := _plane(i * TAU / 3.0 + 4.8 * travel) * _radius * 0.15
		var previous := hand
		for step in range(1, 10):
			var u := step / 9.0
			var p := hand.lerp(tip, u) + bend * (travel * sin(PI * u))
			_thread(previous, p, _radius * (0.09 + 0.07 * u), _hue, gain * (0.40 + 0.62 * u))
			previous = p

# Deterministic variation: sampling a later frame never consumes gameplay RNG.
static func _noise(index: int) -> float:
	return fposmod(sin(index * 137.43 + 1.7) * 4375.83, 1.0)

func _plane(angle: float) -> Vector3:
	return _eye.basis.x * cos(angle) + _eye.basis.y * sin(angle)

func _scatter(t: float, hue: Color, count: int, lift: float, start := 0.31) -> void:
	for i in count:
		var v := _noise(i)
		var u := t * (0.76 + v * 0.48)
		var ray := _plane(i * 2.40) + _eye.basis.z * (v - 0.4)
		var drift := ray * (start + 1.34 * u) * (0.56 + _noise(73 + i) * 0.65)
		var p := _focus + (drift + Vector3.UP * (lift * u * u)) * _radius
		var velocity := ray + Vector3.UP * (lift * u * 1.5)
		_thread(p - velocity * _radius * (0.035 + 0.12 * v), p, _radius * (0.026 + 0.045 * v), hue, _power * 2.7)
		if i % 4 == 0:
			_sprite(Shape.STAR, p, Vector2.ONE * _radius * (0.05 + 0.14 * v), hue, _power * 1.9)

func _wave(center: Vector3, t: float) -> void:
	if _resisted:
		return
	var size := _radius * (0.62 + 2.6 * sqrt(t))
	_quad(Shape.WAVE, center + Vector3.UP * 0.045, Vector3.RIGHT * size, Vector3.BACK * size,
		_hue, _power * (1.0 - t) * 1.35)

func _fire(t: float) -> void:
	var diameter := (1.52 + 0.97 * smoothstep(0.0, 0.31, t) + t * 0.36) * _radius
	var centre := _focus - _eye.basis.y * _radius * 0.10
	_sprite(Shape.FIRE, centre, Vector2.ONE * diameter, _hue, _power * (1.0 - smoothstep(0.33, 0.74, t)), t)
	# Ignite along the outside of the moving rim. Let the top break first,
	# then lift the tongues off the rim as the fuel burns out.
	for i in 14:
		var v := _noise(i)
		var ray := _plane(i * TAU / 14.0 + t * 0.90 + 0.18 * v)
		var rise := maxf(t - 0.34, 0.0) * (0.72 + v)
		var p := centre + ray * diameter * 0.325 + Vector3.UP * rise * _radius
		var height := 0.36 + (0.48 + v) * smoothstep(0.10, 0.55, t)
		var flame := Vector2(0.39 + v * 0.33, height) * _radius
		var fuel := (0.54 + 0.40 * v) * (1.0 - smoothstep(0.42, 0.96, t + ray.y * 0.24))
		fuel *= 1.0 - 0.78 * smoothstep(0.62, 1.0, ray.y)
		_sprite(Shape.FLAME, p, flame, _hue, _power * fuel, t, v * 4.3)
	_scatter(t, Color(1, 0.34, 0.025), 25 + _rank * 3, 1.12, 0.74)
	_wave(_foe.ground_contact(), t)

func _frost(t: float) -> void:
	var ground := _foe.ground_contact()
	_wave(ground, t)
	# Break the ground in two uneven banks; grow from the actor's feet
	# instead of planting a row of teeth in front of the camera.
	for i in 9:
		var v := _noise(i)
		var side := (i - 4) / 4.0
		var growth := smoothstep(v * 0.14, 0.18 + v * 0.15, t) * (1.0 - smoothstep(0.55, 0.99, t))
		var length := (0.42 + absf(side) * 0.91 + _noise(22 + i) * 0.84) * growth
		var base := ground + (_eye.basis.x.slide(Vector3.UP).normalized() * side * 0.77
			+ _eye.basis.z.slide(Vector3.UP).normalized() * (0.18 + v * 0.53 - absf(side) * 0.55)) * _radius
		var axis := Vector3.UP + _eye.basis.x * (side * 0.21 + v * 0.39 - 0.19)
		var tip := base + axis * length * _radius
		_crystal(base, tip, (0.11 + v * 0.14) * _radius * growth, 5.8 * v, _power)
		_sprite(Shape.VAPOUR, base + Vector3.UP * t * _radius, Vector2(1.42, 1.10) * _radius,
			_hue, _power * 0.61, t, v * 3.0)
		_sprite(Shape.STAR, tip, Vector2.ONE * _radius * 0.32, _hue, _power * (0.62 + 0.85 * v))
	# Frost across the cuirass stays visible even when the feet are cropped.
	_sprite(Shape.VAPOUR, _focus, Vector2(2.28, 1.61) * _radius, _hue, _power * 0.32, t)
	var split := smoothstep(0.19, 0.90, t)
	for i in 15:
		var v := _noise(i)
		var angle := i * 2.40 + 0.48 * v
		var axis := _plane(angle + split * (v - 0.5) * 5.0) + _eye.basis.z * 0.24
		var travel := 0.05 + 0.19 * v + split * (0.56 + v)
		var p := _focus + (_plane(angle) * travel - Vector3.UP * t * t) * _radius
		var size := _radius * smoothstep(0.0, 0.08 + v * 0.14, t) * (1.0 - split * 0.63)
		_crystal(p, p + axis * size * (0.16 + 0.58 * v), (0.043 + 0.063 * v) * size, i + t * 7, _power)
	_scatter(t, _hue, 18, -0.77)

func _bolt(a: Vector3, b: Vector3, seed: int, width: float, gain: float, steps: int, fork := false) -> void:
	var previous := a
	var normal := (b - a).cross(_eye.basis.z).normalized()
	var amp := minf(_radius * 0.24, a.distance_to(b) * 0.16)
	for i in range(1, steps + 1):
		var jitter := _noise(seed + 3 * i)
		var u := (i + 0.74 * (jitter - 0.5)) / steps if i < steps else 1.0
		var kink := normal * ((_noise(seed + i) - 0.5) * 2 * amp * sin(PI * u))
		var p := a.lerp(b, u) + kink
		_thread(previous, p, width * (0.84 + 0.28 * jitter - 0.39 * u), HUES[Spell.SHOCK], gain)
		if fork and i % 6 == 3:
			var branch := p + (b - a) * 0.23 + normal * amp * (1.5 if i % 12 == 3 else -1.6)
			_bolt(p, branch, seed + i * 41, width * 0.33, gain * 0.47, 6)
		previous = p

func _storm(t: float, hand: Vector3) -> void:
	var seed := floori(t * 10) * 53
	var intensity := _power * (1.0 - smoothstep(0.21, 0.69, t))
	# Enter on the outside shoulder. Don't draw a solid column over the head.
	var side := signf((_focus - _hero.spell_target()).dot(_eye.basis.x))
	var origin := _focus + (Vector3.UP * 2.96 + _eye.basis.x * side * 1.31) * _radius
	if intensity > 0.01:
		_bolt(origin, _focus, seed, _radius * 0.18, intensity * 2.65, 21, true)
		_bolt(hand, _focus, seed + 23, _radius * 0.11, intensity * 1.90, 11)
	for i in 6:
		var tip := _focus + _plane(2.4 * i + _noise(i) * 0.67) * _radius * (0.58 + _noise(i) * 0.76)
		_bolt(_focus, tip, seed + i * 43, _radius * 0.083, _power * 1.78, 8)
		_sprite(Shape.STAR, tip, Vector2.ONE * 0.14 * _radius, _hue, intensity)
	_sprite(Shape.GLOW, _focus, Vector2.ONE * _radius * 1.58, _hue, intensity * 0.76)

func _venom(t: float) -> void:
	# The splash splits and sinks. Keep the head and the middle of the guard
	# visible between the two banks instead of painting the whole body green.
	var acid := Color(0.52, 1.0, 0.026)
	for i in 8:
		var v := _noise(i)
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := (0.11 + 0.70 * sqrt(t) + v * 0.24) * side
		var y := (i / 2.0 - 1.8) * 0.29 - t * t + 0.15 * sin(t * 6.0 + i)
		var p := _focus + (_eye.basis.x * x + Vector3.UP * y) * _radius
		var mist := Color(0.008, 0.24, 0.043).lerp(_hue, v)
		_sprite(Shape.VAPOUR, p, Vector2(1.1, 1.45) * _radius * (0.81 + 0.42 * v), mist, _power * 0.69, t, v * 5.0)
	for i in 23 + _rank:
		var v := _noise(i)
		var spray := _plane(i * 2.4) * (0.91 + v) * _radius
		var path := spray * (0.24 + t) + Vector3.UP * _radius * t * (0.86 - 3.4 * t)
		var p := _focus + path
		var diameter := (0.046 + 0.105 * v) * _radius
		if i % 3 == 1:
			var velocity := spray + Vector3.UP * _radius * (0.86 - 6.8 * t)
			_thread(p - velocity * 0.09, p, diameter * 0.65, acid, _power * 0.88)
		_sprite(Shape.DROP, p, Vector2(1, 1.0 + t * v) * diameter, acid, _power * 1.18)

func _renew(t: float) -> void:
	_wave(_hero.ground_contact(), t)
	var centre := _hero.spell_target()
	# Two strands orbit the armour in world space. A narrower waist stops
	# the near strand from slipping down off the bottom of close shots.
	for side: float in [-1.0, 1.0]:
		var previous := Vector3.ZERO
		for i in 22:
			var u := i / 21.0
			var angle := u * 5.4 + t * 5.4 + side * PI * 0.5
			var radial := Vector3(cos(angle), 0, sin(angle)) * (0.94 - 0.21 * u)
			var p := centre + (radial + Vector3.UP * (u * 2.30 + 1.71 * t - 1.74)) * _radius
			if i > 0:
				var intensity := _power * sin(u * PI)
				_thread(previous, p, _radius * 0.18, _hue, intensity * 1.14)
				if i % 2 == 1:
					_sprite(Shape.GLOW, p, Vector2.ONE * _radius * 0.69, _hue, intensity * 0.32)
			previous = p
	for i in 23 + _rank:
		var v := _noise(i)
		var p := centre + (Vector3.RIGHT.rotated(Vector3.UP, i * 2.40 + t) * 0.98
			+ Vector3.UP * (-1.54 + 2.24 * v + t * 1.73)) * _radius
		var hue: Color = HUES[Spell.LIGHT] if i % 3 == 0 else _hue
		_sprite(Shape.STAR, p, Vector2.ONE * _radius * (0.095 + v * 0.20), hue, _power * 1.76)
		if i % 2 == 0:
			_thread(p - Vector3.UP * _radius * 0.34, p, _radius * 0.048, hue, _power * 0.61)

func _reforge(t: float) -> void:
	var radius := _hero.shield_height() * (0.69 - 0.18 * smoothstep(0.04, 0.75, t))
	var axis := _hero.socket_shield_l.global_basis
	var point := _hero.shield_contact(0.0) - axis.z * 0.058
	_quad(Shape.WARD, point, axis.x * radius * 2.76, axis.y * radius * 2.76, _hue, _power * 1.16, t)
	for i in 28:
		var angle := TAU * i / 28.0 + 1.6 * t
		var ray := axis.x * cos(angle) + axis.y * sin(angle)
		var u := _noise(i)
		var closing := 1.0 - smoothstep(0.0, 0.40 + u * 0.39, t)
		var p := point + ray * (0.84 + closing * (0.49 + u * 0.72)) * radius
		_thread(p + ray * radius * 0.37 * closing, p, 0.073 * radius, _hue, _power * 1.33)
		_sprite(Shape.STAR, p, Vector2.ONE * radius * (0.08 + 0.20 * u), _hue, _power * 1.30)

func _sun(t: float) -> void:
	_wave(_foe.ground_contact(), t)
	var width := (0.8 + 0.38 * t) * _radius
	var shaft := _eye.basis.y + _eye.basis.x * 0.23
	for i in 5:
		var v := _noise(i)
		var p := _focus + shaft * _radius * 1.12 + _eye.basis.x * (v - 0.5) * width * 1.42
		_quad(Shape.SUN, p, _eye.basis.x * width * (0.29 + v), shaft * _radius * 5.28,
			_hue, _power * (0.93 - t * 0.43), t, v)
	_sprite(Shape.STAR, _focus, Vector2(3.35, 2.1) * _radius, _hue, _power * 1.52)
	for i in 12:
		var ray := _plane(i * TAU / 12.0 + 0.36 * t)
		_thread(_focus + ray * width * 0.14, _focus + ray * width * (0.86 + _noise(i) * 0.76),
			_radius * 0.072, _hue, _power * 1.32)
	_scatter(t, _hue, 18 + _rank, -0.54)

func _eclipse(t: float) -> void:
	var size := _radius * (2.43 - 1.95 * smoothstep(0.28, 0.90, t))
	_sprite(Shape.VOID, _focus, Vector2.ONE * size, _hue, _power, t)
	for i in 5:
		var previous := Vector3.ZERO
		for j in 13:
			var u := j / 12.0
			var angle := i * TAU / 5.0 + u * 1.28 + t * 3.6
			var p := _focus + _plane(angle) * (0.19 + u * u * 0.46) * size
			if j > 0:
				_thread(previous, p, size * (0.11 - u * 0.06), _hue, _power * (1.0 - u) * 1.13)
			previous = p
	for i in 23:
		var v := _noise(i)
		var p := _focus + _plane(i * 2.4 + t * (4.0 - v)) * size * (0.16 + v * 0.57 * (1.0 - t))
		_sprite(Shape.STAR, p, Vector2.ONE * 0.06 * size, _hue, _power * 2.2)
	if _draining and t > 0.28:
		_siphon(t)

## After the initial cast, return a short arc of light to the caster's
## cuirass. No return trail when full health or resistance prevented healing.
func _siphon(t: float) -> void:
	var end := _hero.spell_target().move_toward(_eye.origin, _hero.rig_height * 0.18)
	var u := smoothstep(0.28, 0.79, t)
	var hue := _hue.lerp(Color(1.0, 0.025, 0.16), u)
	for i in 3:
		var bend := _plane(i * TAU / 3.0 + t) * _radius * 0.46
		var previous := _focus
		for j in 9:
			var v := maxf(0.0, u - (8 - j) * 0.044)
			var p := _focus.lerp(end, v) + bend * sin(PI * v)
			if j > 0:
				_thread(previous, p, _radius * 0.073, hue, _power * j * 0.18)
			previous = p
		_sprite(Shape.STAR, previous, Vector2.ONE * _radius * 0.19, hue, _power * 1.4)
	_sprite(Shape.GLOW, end, Vector2.ONE * _radius * 0.82, HUES[Spell.HEAL], _power * smoothstep(0.72, 1.0, u))

func _draw_tick(camera: Camera3D, school: int, t: float) -> void:
	if not _aim(camera, _foe):
		return
	var strength := (1.0 - t) * 0.88
	for i in 3:
		var p := _focus + _plane(i * 2.11 + t * 0.3) * _radius * (0.24 + t * 0.32)
		match school:
			Spell.FIRE:
				_sprite(Shape.FLAME, p + Vector3.UP * _radius * t * 0.31,
					Vector2(0.35, 0.56) * _radius, HUES[school], strength, t, i * 0.47)
			Spell.SHOCK: _bolt(_focus, p, 53 * i, _radius * 0.058, strength, 5)
			Spell.POISON: _sprite(Shape.VAPOUR, p, Vector2.ONE * _radius * 0.59, HUES[school], strength, t, i * 0.33)
			Spell.LIGHT: _sprite(Shape.STAR, p, Vector2.ONE * _radius * 0.29, HUES[school], strength * 1.85)
