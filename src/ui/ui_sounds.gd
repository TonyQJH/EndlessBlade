extends AudioStreamPlayer

## A single, pause-independent UI voice. The dry contacts and their tails
## are mixed offline; navigation cannot consume duel voices or their takes.
const UI := preload("res://src/ui/citadel_style.gd")
const Bank := preload("res://src/audio/pcm_bank.gd")
const INDEX := preload("res://assets/audio/ui.json")
const PRIORITY := {"focus": 0, "tap": 1, "select": 2, "page": 2, "confirm": 3, "back": 4, "open": 4}

var _bank := Bank.new()
var _pending := ""
var _explicit_frame := -1
var _started_ms := -1000
var _hold_ms := 0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_bank.load_reel("res://assets/audio/ui.wav", INDEX)

func _exit_tree() -> void:
	_clear()

func set_gain(db: float) -> void:
	volume_db = db
	if db <= -79.9:
		_clear()

func _clear() -> void:
	stop()
	stream = null
	_pending = ""
	_explicit_frame = -1
	_started_ms = -1000
	_hold_ms = 0

## Explicit results win regardless of whether a button was bound before
## or after the transaction listener. Don't infer success from button text.
func play_cue(cue: String) -> void:
	if not _bank.takes.has(cue):
		return
	_pending = ""
	_explicit_frame = Engine.get_process_frames()
	_start(cue, true)

func _request(cue: String) -> void:
	if Engine.get_process_frames() == _explicit_frame or not PRIORITY.has(cue):
		return
	if _pending.is_empty():
		_flush.call_deferred()
	elif PRIORITY[_pending] > PRIORITY[cue]:
		return
	_pending = cue

func _flush() -> void:
	if _pending.is_empty():
		return
	var cue := _pending
	_pending = ""
	_start(cue, false)

func _start(cue: String, explicit: bool) -> void:
	if volume_db <= -79.9 or not is_inside_tree() or not _bank.takes.has(cue):
		return
	# Real mixer time, independent of a slow-motion replay or paused tree.
	# A pointer crossing the next row must never cut off a receipt.
	var now := Time.get_ticks_msec()
	var elapsed := now - _started_ms
	if cue == "focus" and (playing or elapsed < 110):
		return
	if stream and stream.resource_name == cue and elapsed < (55 if PRIORITY.has(cue) else 110):
		return
	if elapsed < _hold_ms and (not explicit or cue in ["tap", "select", "page"]):
		return
	stream = _bank.choose(cue)
	_started_ms = now
	_hold_ms = 0 if cue == "focus" else 48
	if not PRIORITY.has(cue):
		_hold_ms = clampi(roundi(stream.get_length() * 620), 112, 260)
	play()

## Watch only the supplied branch. New pages, including populated subtrees,
## get the same bindings; no input hook or scene-wide node_added listener.
func bind_ui(root: Node) -> void:
	if not root or root is Viewport or root is Node3D or root.child_entered_tree.is_connected(bind_ui):
		return
	root.child_entered_tree.connect(bind_ui)
	if root is EBGameHud:
		# These are menu intents, not the icon_down / icon_pressed signals
		# also used by guard, dodge, spells, clash and cinematic input.
		root.menu_toggled.connect(_request.bind("open"))
		root.scout_tapped.connect(_request.bind("open"))
		root.combat_resume_pressed.connect(_request.bind("back"))
	elif root is EBArmoryMenu:
		root.closed.connect(_request.bind("back"))
	elif root is BaseButton:
		root.focus_entered.connect(_focus.bind(root))
		root.mouse_entered.connect(_focus.bind(root))
		root.button_down.connect(_cancel_focus)
		root.pressed.connect(_pressed.bind(root))
		if root is OptionButton:
			root.item_selected.connect(_request.bind("select").unbind(1))
			root.item_focused.connect(_focus.bind(root).unbind(1))
	elif root is SpinBox or root is Slider:
		root.value_changed.connect(_adjusted.bind(root).unbind(1))
	elif root is TabContainer:
		bind_ui(root.get_tab_bar())
	elif root is TabBar:
		root.tab_clicked.connect(_request.bind("page").unbind(1))
	for child in root.get_children():
		bind_ui(child)

func _focus(button: BaseButton) -> void:
	if not button.disabled and button.is_visible_in_tree() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_request("focus")

func _cancel_focus() -> void:
	if _pending == "focus":
		_pending = ""

func _adjusted(control: Range) -> void:
	# Ignore setup/refresh writes to the practice level and volume sliders.
	if control.has_focus() or (control is SpinBox and control.get_line_edit().has_focus()):
		_request("select")

func _pressed(button: BaseButton) -> void:
	if button.disabled:
		return
	# Roles, not translated captions. Custom buttons may opt out with an
	# empty ui_cue or specify a navigation cue such as "back".
	if button.has_meta(&"ui_cue"):
		_request(str(button.get_meta(&"ui_cue")))
	elif button is OptionButton:
		_request("tap")
	elif button.theme_type_variation == UI.TAB:
		_request("page")
	elif button.toggle_mode:
		_request("select")
	elif button.theme_type_variation == UI.PRIMARY:
		_request("confirm")
	else:
		_request("tap")
