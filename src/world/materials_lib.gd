class_name EBMaterialsLib
extends RefCounted

## Loads Poly Haven 100% CC0 1K PBR texture sets (Diffuse + GL Normal + Roughness)
## and Night Courtyard HDRI sky with world-space triplanar projection so HD dark
## castle stonework and forged armor look sharp from every angle.

static var _mat_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}

static func _load_tex(rel: String) -> Texture2D:
	if _tex_cache.has(rel):
		return _tex_cache[rel]
	var path: String = "res://assets/textures/cc0/" + rel
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	else:
		var abs_path: String = ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			var img := Image.new()
			if img.load(abs_path) == OK:
				tex = ImageTexture.create_from_image(img)
	_tex_cache[rel] = tex
	return tex

static func _build_pbr(
	cache_key: String,
	prefix: String,
	tint: Color,
	metallic: float,
	rough_scale: float,
	normal_scale: float,
	triplanar_scale: float = 0.28,
	emission_color: Color = Color.BLACK,
	emission_energy: float = 0.0
) -> StandardMaterial3D:
	if _mat_cache.has(cache_key):
		return _mat_cache[cache_key]
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.metallic = metallic
	m.roughness = rough_scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	var diff: Texture2D = _load_tex(prefix + "_diff.jpg")
	var nor: Texture2D = _load_tex(prefix + "_nor_gl.jpg")
	var rgh: Texture2D = _load_tex(prefix + "_rough.jpg")
	if diff != null:
		m.albedo_texture = diff
	if nor != null:
		m.normal_enabled = true
		m.normal_texture = nor
		m.normal_scale = normal_scale
	if rgh != null:
		m.roughness_texture = rgh
	if triplanar_scale > 0.0:
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * triplanar_scale
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission_color
		m.emission_energy_multiplier = emission_energy

	_mat_cache[cache_key] = m
	return m

static func castle_wall() -> StandardMaterial3D:
	return _build_pbr("castle_wall", "castle_brick_broken_06", Color(0.56, 0.58, 0.66), 0.05, 0.92, 1.35, 0.24)

static func castle_pillar() -> StandardMaterial3D:
	return _build_pbr("castle_pillar", "castle_brick_broken_06", Color(0.46, 0.49, 0.57), 0.08, 0.88, 1.45, 0.32)

static func dungeon_wall() -> StandardMaterial3D:
	return _build_pbr("dungeon_wall", "rock_wall_04", Color(0.50, 0.54, 0.60), 0.06, 0.94, 1.5, 0.24)

static func dark_wood() -> StandardMaterial3D:
	return _build_pbr("dark_wood", "dark_wood", Color(0.62, 0.50, 0.40), 0.05, 0.88, 1.2, 0.30)

static func build_night_citadel_environment() -> Environment:
	var env := build_dark_citadel_environment()
	var backdrop := ShaderMaterial.new()
	backdrop.shader = preload("res://src/world/citadel_sky.gdshader")
	backdrop.set_shader_parameter("courtyard", _load_tex("courtyard_night_1k.hdr"))
	env.sky.sky_material = backdrop
	return env

static func stone_floor() -> StandardMaterial3D:
	return _build_pbr("stone_floor", "cobblestone_floor_001", Color(0.55, 0.57, 0.64), 0.06, 0.86, 1.3, 0.26)

static func throne_marble() -> StandardMaterial3D:
	return _build_pbr("throne_marble", "marble_01", Color(0.32, 0.30, 0.38), 0.16, 0.32, 0.65, 0.22)

static func altar_marble() -> StandardMaterial3D:
	return _build_pbr("altar_marble", "marble_01", Color(0.84, 0.88, 0.96), 0.12, 0.26, 0.5, 0.35, Color(0.35, 0.65, 1.0), 0.25)

static func forged_iron() -> StandardMaterial3D:
	var m := _build_pbr("forged_iron", "metal_plate_02", Color(0.56, 0.60, 0.70), 0.62, 0.38, 1.15, 0.55)
	m.rim_enabled = true
	m.rim = 0.35
	return m

static func dark_gold() -> StandardMaterial3D:
	var m := _build_pbr("dark_gold", "metal_plate_02", Color(0.98, 0.80, 0.38), 0.68, 0.28, 0.85, 0.55, Color(0.45, 0.30, 0.06), 0.22)
	m.rim_enabled = true
	m.rim = 0.40
	return m

static func armor_metal(tint: Color, glow: Color = Color.BLACK, glow_power: float = 0.0) -> StandardMaterial3D:
	var key: String = "armor_%s_%s_%.1f" % [tint.to_html(false), glow.to_html(false), glow_power]
	var bright_tint: Color = tint.lightened(0.24)
	var m := _build_pbr(key, "metal_plate_02", bright_tint, 0.55, 0.34, 0.95, 0.0, glow, glow_power)
	m.rim_enabled = true
	m.rim = 0.48
	m.rim_tint = 0.32
	return m

static func cloth_banner(tint: Color) -> StandardMaterial3D:
	var key: String = "cloth_" + tint.to_html(false)
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = 0.92
	m.metallic = 0.04
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_cache[key] = m
	return m

static func emissive_mat(color: Color, energy: float = 2.6) -> StandardMaterial3D:
	var key: String = "em_%s_%.2f" % [color.to_html(false), energy]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.2
	_mat_cache[key] = m
	return m

## Creates a high-definition dark fantasy moonlit WorldEnvironment using the CC0 HDRI.
static func build_dark_citadel_environment() -> Environment:
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := PanoramaSkyMaterial.new()
	var hdr: Texture2D = _load_tex("courtyard_night_1k.hdr")
	if hdr != null:
		sky_mat.panorama = hdr
	sky_mat.energy_multiplier = 0.65
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.88
	env.ambient_light_color = Color(0.46, 0.56, 0.78)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# ACES Filmic tone mapping + crisp bloom for glowing blades, runes & sparks!
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.12
	env.tonemap_white = 4.0
	env.glow_enabled = true
	env.glow_intensity = 0.68
	env.glow_strength = 0.92
	env.glow_bloom = 0.16
	env.glow_hdr_threshold = 0.95

	# Atmospheric moody dark-blue citadel fog (tuned so the towering Throne Spire reads from the gate)
	env.fog_enabled = true
	env.fog_light_color = Color(0.08, 0.12, 0.21)
	env.fog_light_energy = 0.78
	env.fog_density = 0.0072
	env.fog_sky_affect = 0.30
	return env
