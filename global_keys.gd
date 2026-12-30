extends Node
# Add as an Autoload. Turns messages from KeyListener into normal Godot key events,
# so your existing _input() typing code keeps working.

var _helper := -1

func _enter_tree() -> void:
	_helper = OS.create_process("/Users/sookmay/godot-pet/keylistener", [])
func _exit_tree() -> void:
	if _helper > 0:
		OS.kill(_helper)

const SPECIAL := {
	"Shift": KEY_SHIFT, "Ctrl": KEY_CTRL, "Alt": KEY_ALT, "Meta": KEY_META,
	"CapsLock": KEY_CAPSLOCK, "Space": KEY_SPACE, "Enter": KEY_ENTER,
	"Backspace": KEY_BACKSPACE, "Tab": KEY_TAB, "Escape": KEY_ESCAPE,
	"Minus": KEY_MINUS, "Equal": KEY_EQUAL, "BracketLeft": KEY_BRACKETLEFT,
	"BracketRight": KEY_BRACKETRIGHT, "BackSlash": KEY_BACKSLASH,
	"Semicolon": KEY_SEMICOLON, "Apostrophe": KEY_APOSTROPHE, "Comma": KEY_COMMA,
	"Period": KEY_PERIOD, "Slash": KEY_SLASH, "QuoteLeft": KEY_QUOTELEFT,
	"Left": KEY_LEFT, "Right": KEY_RIGHT, "Up": KEY_UP, "Down": KEY_DOWN,
}

const RIGHT_SIDE := {"RShift": KEY_SHIFT, "RCtrl": KEY_CTRL, "RAlt": KEY_ALT, "RMeta": KEY_META}

var _udp := PacketPeerUDP.new()

func _ready() -> void:
	if _udp.bind(47800, "127.0.0.1") != OK:
		push_error("global_keys: port 47800 is already in use")

func _process(_delta: float) -> void:
	while _udp.get_available_packet_count() > 0:
		var msg := _udp.get_packet().get_string_from_utf8()
		var pressed := msg.begins_with("d:")
		# When the pet is focused, Godot already gets the real key press.
		# Releases always go through so no key stays stuck down.
		if pressed and DisplayServer.window_is_focused():
			continue
		var key_name := msg.substr(2)
		var ev := InputEventKey.new()
		var code: Key
		if RIGHT_SIDE.has(key_name):
			code = RIGHT_SIDE[key_name]
			ev.location = KEY_LOCATION_RIGHT
		elif SPECIAL.has(key_name):
			code = SPECIAL[key_name]
		else:
			code = OS.find_keycode_from_string(key_name)
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
