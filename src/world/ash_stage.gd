extends Node3D

## A temporary camera and stand-ins in the *live* castle. In particular a
## replay never teleports a physics body or resurrects a consumed encounter.
const VEIL := preload("res://src/ui/ash_veil.gdshader")
const UI := preload("res://src/ui/citadel_style.gd")
const WARM := Color("#ff9d54")
const COLD := Color("#80c9ff")
static var _fonts: Dictionary[bool, FontFile] = {}
var eye := Camera3D.new()
var hero := EBSkinnedRig.new()
var key := OmniLight3D.new()
var edge := OmniLight3D.new()
var fill := OmniLight3D.new()
var moon := DirectionalLight3D.new()
var veil := ShaderMaterial.new()
var _glass: CameraAttributesPractical
var _previous: Camera3D
var _director: Node3D
var _tracking := false
var _visibility := {}

## The packaged fonts are subsets. Match the weight of an unbaked player
## name before falling back to the platform's general glyph search.
static func face(serif := false) -> FontFile:
	if not _fonts.has(serif):
		var base := UI.theme().get_font(&"font", UI.HEADING) if serif else UI.theme().default_font
		var font := base.duplicate() as FontFile
		var local := SystemFont.new()
		if serif:
			local.font_names = PackedStringArray(["Songti SC", "Noto Serif CJK SC", "Source Han Serif SC"])
		else:
			local.font_names = PackedStringArray(["PingFang SC", "Noto Sans CJK SC", "Microsoft YaHei UI"])
		local.font_weight = 600 if serif else 500
		font.fallbacks = [local]
		font.allow_system_fallback = true
		_fonts[serif] = font
	return _fonts[serif]

static func safe_rect(viewport: Viewport, pixels := Vector2.ZERO, safe := Rect2()) -> Rect2:
	var full := viewport.get_visible_rect()
	if pixels == Vector2.ZERO:
		if not OS.has_feature("mobile"):
			return full
		pixels = Vector2(DisplayServer.window_get_size())
		safe = Rect2(DisplayServer.get_display_safe_area())
	if pixels.x <= 0.0 or pixels.y <= 0.0:
		return full
	safe = safe.intersection(Rect2(Vector2.ZERO, pixels))
	var scale_factor := full.size / pixels
	return Rect2(safe.position * scale_factor, safe.size * scale_factor) if safe.has_area() else full

func setup(game: Node, overlay: CanvasLayer) -> void:
	_previous = get_viewport().get_camera_3d()
	_director = game.cam_director
	_tracking = _director.is_processing()
	_director.set_process(false)
	_mask(_director, false) # The follow camera has its own moving rim light.
	_mask(game.player_rig, false)
	_mask(game.castle, true) # The workbench can have hidden the world.
	for node in game.castle.get_children():
		if node is DirectionalLight3D:
			_mask(node, false)
		elif node is OmniLight3D:
			# Gameplay normally culls by distance to the physics body.
			_mask(node, true)
	for point: EBInteractable in game.castle.interactables:
		if point.visual_node and point.kind in [EBInteractable.Kind.ENEMY, EBInteractable.Kind.CHEST,
				EBInteractable.Kind.POTION, EBInteractable.Kind.GOLD_BAG]:
			_mask(point.visual_node, false)

	eye.near = 0.035
	eye.far = 140.0
	var env := get_world_3d().environment.duplicate() as Environment
	env.ambient_light_energy = 0.50
	env.tonemap_exposure = 1.04
	env.fog_density = 0.034
	env.fog_light_color = Color("#516885")
	env.fog_light_energy = 0.72
	env.glow_bloom = 0.08
	eye.environment = env
	if DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() in ["mobile", "forward_plus"]:
		_glass = CameraAttributesPractical.new()
		eye.attributes = _glass
	add_child(eye)
	eye.make_current()
	moon.light_color = Color("#95b6ec")
	moon.light_energy = 0.84
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 42.0
	moon.rotation_degrees = Vector3(-41, 154, 0)
	for lamp in [moon, key, edge, fill]:
		add_child(lamp)
	add_child(hero)
	hero.hide()
	var grade := ColorRect.new()
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.shader = VEIL
	grade.material = veil
	overlay.add_child(grade)

func _mask(node: Node3D, value: bool) -> void:
	if node.visible != value:
		_visibility[node] = node.visible
		node.visible = value

func release() -> void:
	hide()
	for node in _visibility:
		if is_instance_valid(node):
			node.visible = _visibility[node]
	_visibility.clear()
	if is_instance_valid(_director):
		_director.set_process(_tracking)
	_director = null
	if is_instance_valid(_previous) and _previous.is_inside_tree():
		_previous.make_current()
	_previous = null

func _exit_tree() -> void:
	release()

## Frame the subject at a fraction of image width, not an angular offset.
## A wide phone and a 4:3 tablet keep the same clearance for the inscription.
func frame(from: Vector3, subject: Vector3, lens: float, x := 0.5, blur := 0.0, roll := 0.0) -> void:
	var view := get_viewport().get_visible_rect().size
	var aspect := view.aspect()
	eye.fov = lens
	eye.look_at_from_position(from, subject)
	eye.rotate_object_local(Vector3.UP, atan((x * 2.0 - 1.0) * aspect * tan(deg_to_rad(lens * 0.5))))
	eye.rotate_object_local(Vector3.BACK, deg_to_rad(roll))
	if _glass:
		var focus := -eye.to_local(subject).z
		_glass.dof_blur_far_enabled = blur > 0.0
		_glass.dof_blur_far_distance = focus * 1.16
		_glass.dof_blur_far_transition = maxf(0.36, focus * 0.75)
		_glass.dof_blur_amount = blur

func light(lamp: OmniLight3D, at: Vector3, color: Color, energy: float, radius := 4.0) -> void:
	lamp.position = at
	lamp.light_color = color
	lamp.omni_range = radius
	lamp.light_energy = energy
