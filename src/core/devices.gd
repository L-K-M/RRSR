extends Node
## Input devices: two keyboard layouts, every joypad Godot sees, and the touch overlay.
## A device is a String id: "kb_a", "kb_b", "joy:<id>" or "touch".
## Racing reads analog controls per device; menus ask for edge-triggered actions per device.

signal joined(device: String)

const KB_A := {
	"left": [KEY_A], "right": [KEY_D], "up": [KEY_W], "down": [KEY_S],
	"gas": [KEY_W], "brake": [KEY_S], "fire_front": [KEY_SPACE], "fire_rear": [KEY_C], "item": [KEY_V],
	"accept": [KEY_SPACE], "back": [KEY_ESCAPE, KEY_Q], "start": [KEY_TAB, KEY_E], "pause": [KEY_ESCAPE],
}
const KB_B := {
	"left": [KEY_LEFT], "right": [KEY_RIGHT], "up": [KEY_UP], "down": [KEY_DOWN],
	"gas": [KEY_UP], "brake": [KEY_DOWN], "fire_front": [KEY_L, KEY_PERIOD], "fire_rear": [KEY_K, KEY_COMMA],
	"item": [KEY_J, KEY_SLASH], "accept": [KEY_ENTER, KEY_KP_ENTER, KEY_L], "back": [KEY_BACKSPACE, KEY_K],
	"start": [KEY_P], "pause": [KEY_P, KEY_ESCAPE],
}
## Drift sits on a shift key: the left one for the WASD layout, the right one for the arrow layout.
const DRIFT_SHIFT := {"kb_a": KEY_LOCATION_LEFT, "kb_b": KEY_LOCATION_RIGHT}
const MENU_ACTIONS := ["left", "right", "up", "down", "accept", "back", "start", "pause"]
const DEADZONE := 0.18

## Touch overlay writes here (one touch player per device).
var touch := Controls.new()
var touch_presses := {}          ## one-shot race actions retained until the next physics read
var touch_menu := {}            ## action -> bool, set by touch UI buttons
var touch_active := false       ## a finger touched the screen recently

var _injected := {}             ## device -> {action: frames left}: Android Back and other one-shot presses
var _prev := {}                 ## device -> {action: bool}
var _now := {}
var _shift_down := {}           ## KeyLocation -> bool; Input alone cannot tell left from right shift


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100     # poll before everyone else this frame


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or key.physical_keycode != KEY_SHIFT or key.echo:
		return
	var where := key.location if key.location != KEY_LOCATION_UNSPECIFIED else KEY_LOCATION_LEFT
	_shift_down[where] = key.pressed


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_shift_down.clear()


func _process(_dt: float) -> void:
	_prev = _now
	_now = {}
	for d in list():
		var s := {}
		for a in MENU_ACTIONS:
			s[a] = _menu_state(d, a) or _injected.get(d, {}).get(a, 0) > 0
		_now[d] = s
	# Expired presses are erased with their device: a single touch injection used to leave "touch"
	# in list() for the rest of the session, on hardware that has no touchscreen.
	for d in _injected.keys():
		for a in _injected[d].keys():
			_injected[d][a] -= 1
			if _injected[d][a] <= 0:
				_injected[d].erase(a)
		if _injected[d].is_empty():
			_injected.erase(d)


## Press `action` on `device` for a couple of frames (used for the Android Back gesture).
func inject(device: String, action: String) -> void:
	if not _injected.has(device):
		_injected[device] = {}
	_injected[device][action] = 2


## Every device that could play right now.
func list() -> Array[String]:
	var out: Array[String] = ["kb_a", "kb_b"]
	for id in Input.get_connected_joypads():
		out.append("joy:%d" % id)
	if DisplayServer.is_touchscreen_available() or _injected.has("touch"):
		out.append("touch")
	return out


func is_connected_device(device: String) -> bool:
	if device.begins_with("joy:"):
		return int(device.substr(4)) in Input.get_connected_joypads()
	return device in ["kb_a", "kb_b", "touch"]


func label(device: String) -> String:
	match device:
		"kb_a": return "KEYS WASD"
		"kb_b": return "KEYS ARROWS"
		"touch": return "TOUCH"
	if device.begins_with("joy:"):
		var n := Input.get_joy_name(int(device.substr(4))).to_upper()
		return n.substr(0, 14) if n != "" else "PAD"
	return device.to_upper()


func pressed(device: String, action: String) -> bool:
	return _now.get(device, {}).get(action, false)


func just_pressed(device: String, action: String) -> bool:
	return pressed(device, action) and not _prev.get(device, {}).get(action, false)


## First device with a fresh press of `action` (or "" if none).
func any_just_pressed(action: String) -> String:
	for d in _now:
		if just_pressed(d, action):
			return d
	return ""


func read(device: String, out: Controls) -> void:
	out.clear()
	if device == "kb_a" or device == "kb_b":
		var m: Dictionary = KB_A if device == "kb_a" else KB_B
		out.steer = float(_keys(m.right)) - float(_keys(m.left))
		out.throttle = 1.0 if _keys(m.gas) else 0.0
		out.brake = 1.0 if _keys(m.brake) else 0.0
		out.fire_front = _keys(m.fire_front)
		out.fire_rear = _keys(m.fire_rear)
		out.item = _keys(m.item)
		out.drift = _shift_down.get(DRIFT_SHIFT[device], false) and Input.is_physical_key_pressed(KEY_SHIFT)
	elif device.begins_with("joy:"):
		var id := int(device.substr(4))
		var x := Input.get_joy_axis(id, JOY_AXIS_LEFT_X)
		x = 0.0 if absf(x) < DEADZONE else signf(x) * (absf(x) - DEADZONE) / (1.0 - DEADZONE)
		if Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_LEFT): x = -1.0
		if Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_RIGHT): x = 1.0
		out.steer = signf(x) * pow(absf(x), 1.4)
		var rt := Input.get_joy_axis(id, JOY_AXIS_TRIGGER_RIGHT)
		var lt := Input.get_joy_axis(id, JOY_AXIS_TRIGGER_LEFT)
		out.throttle = maxf(rt if rt > 0.08 else 0.0, 1.0 if Input.is_joy_button_pressed(id, JOY_BUTTON_A) else 0.0)
		out.brake = maxf(lt if lt > 0.08 else 0.0, 1.0 if Input.is_joy_button_pressed(id, JOY_BUTTON_B) else 0.0)
		out.fire_front = Input.is_joy_button_pressed(id, JOY_BUTTON_X)
		out.drift = Input.is_joy_button_pressed(id, JOY_BUTTON_LEFT_SHOULDER)
		out.fire_rear = Input.is_joy_button_pressed(id, JOY_BUTTON_Y)
		# The stick press lets the right thumb use an item while the index finger holds RT.
		out.item = Input.is_joy_button_pressed(id, JOY_BUTTON_RIGHT_SHOULDER) or Input.is_joy_button_pressed(id, JOY_BUTTON_RIGHT_STICK)
	elif device == "touch":
		out.copy_from(touch)
		for action in touch_presses:
			out.set(action, true)
		touch_presses.clear()


func rumble(device: String, weak: float, strong: float, secs: float) -> void:
	if device.begins_with("joy:") and Game.settings.get("rumble", true):
		Input.start_joy_vibration(int(device.substr(4)), weak, strong, secs)
	elif device == "touch" and Game.settings.get("rumble", true) and OS.has_feature("mobile"):
		Input.vibrate_handheld(int(secs * 1000.0), strong)


func _keys(keys: Array) -> bool:
	for k in keys:
		if Input.is_physical_key_pressed(k):
			return true
	return false


func _menu_state(device: String, action: String) -> bool:
	if device == "kb_a" or device == "kb_b":
		var m: Dictionary = KB_A if device == "kb_a" else KB_B
		return _keys(m[action])
	if device == "touch":
		return touch_menu.get(action, false)
	var id := int(device.substr(4))
	match action:
		"left": return Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_LEFT) or Input.get_joy_axis(id, JOY_AXIS_LEFT_X) < -0.6
		"right": return Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_RIGHT) or Input.get_joy_axis(id, JOY_AXIS_LEFT_X) > 0.6
		"up": return Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_UP) or Input.get_joy_axis(id, JOY_AXIS_LEFT_Y) < -0.6
		"down": return Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_DOWN) or Input.get_joy_axis(id, JOY_AXIS_LEFT_Y) > 0.6
		"accept": return Input.is_joy_button_pressed(id, JOY_BUTTON_A)
		"back": return Input.is_joy_button_pressed(id, JOY_BUTTON_B)
		"start", "pause": return Input.is_joy_button_pressed(id, JOY_BUTTON_START)
	return false
