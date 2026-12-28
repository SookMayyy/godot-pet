# res://scripts/pet_keyboard.gd
@tool
class_name PetKeyboard
extends Node3D

## Procedurally built Mac-style keyboard (ANSI layout, 15 key-units wide).
## Keys are found by PHYSICAL keycode, so it ignores your language layout.

@export var key_pitch := 0.075
@export var key_gap := 0.008
@export var key_height := 0.022
@export var key_travel := 0.010
@export var base_color := Color(0.686, 0.788, 0.910)
@export var key_color := Color(0.957, 0.965, 0.980)
@export var modifier_color := Color(0.812, 0.878, 0.961)
@export var pressed_color := Color(0.957, 0.651, 0.722)
@export var legend_color := Color(0.169, 0.200, 0.271)

const MODIFIERS := [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]

# [keycode, legend, width in key-units, optional "R" for right-side modifiers]
const ROWS := [
	[[KEY_QUOTELEFT, "`", 1.0], [KEY_1, "1", 1.0], [KEY_2, "2", 1.0], [KEY_3, "3", 1.0],
	 [KEY_4, "4", 1.0], [KEY_5, "5", 1.0], [KEY_6, "6", 1.0], [KEY_7, "7", 1.0],
	 [KEY_8, "8", 1.0], [KEY_9, "9", 1.0], [KEY_0, "0", 1.0], [KEY_MINUS, "-", 1.0],
	 [KEY_EQUAL, "=", 1.0], [KEY_BACKSPACE, "del", 2.0]],
	[[KEY_TAB, "tab", 1.5], [KEY_Q, "Q", 1.0], [KEY_W, "W", 1.0], [KEY_E, "E", 1.0],
	 [KEY_R, "R", 1.0], [KEY_T, "T", 1.0], [KEY_Y, "Y", 1.0], [KEY_U, "U", 1.0],
	 [KEY_I, "I", 1.0], [KEY_O, "O", 1.0], [KEY_P, "P", 1.0], [KEY_BRACKETLEFT, "[", 1.0],
	 [KEY_BRACKETRIGHT, "]", 1.0], [KEY_BACKSLASH, "\\", 1.5]],
	[[KEY_CAPSLOCK, "caps", 1.75], [KEY_A, "A", 1.0], [KEY_S, "S", 1.0], [KEY_D, "D", 1.0],
	 [KEY_F, "F", 1.0], [KEY_G, "G", 1.0], [KEY_H, "H", 1.0], [KEY_J, "J", 1.0],
	 [KEY_K, "K", 1.0], [KEY_L, "L", 1.0], [KEY_SEMICOLON, ";", 1.0],
	 [KEY_APOSTROPHE, "'", 1.0], [KEY_ENTER, "return", 2.25]],
	[[KEY_SHIFT, "shift", 2.25], [KEY_Z, "Z", 1.0], [KEY_X, "X", 1.0], [KEY_C, "C", 1.0],
	 [KEY_V, "V", 1.0], [KEY_B, "B", 1.0], [KEY_N, "N", 1.0], [KEY_M, "M", 1.0],
	 [KEY_COMMA, ",", 1.0], [KEY_PERIOD, ".", 1.0], [KEY_SLASH, "/", 1.0],
	 [KEY_SHIFT, "shift", 2.75, "R"]],
	[[KEY_CTRL, "ctrl", 1.25], [KEY_ALT, "opt", 1.25], [KEY_META, "cmd", 1.25],
	 [KEY_SPACE, "", 7.5], [KEY_META, "cmd", 1.25, "R"], [KEY_ALT, "opt", 1.25, "R"],
	 [KEY_CTRL, "ctrl", 1.25, "R"]],
]

var _keys := {}          # id -> Node3D
var _mats := {}          # id -> StandardMaterial3D
var _base_colors := {}   # id -> Color
var _held := {}          # id -> press time (in memory only, cleared on release)
var _tweens := {}        # id -> Tween


func _ready() -> void:
	_build()


func _id(keycode: int, right := false) -> int:
	return keycode * 2 + (1 if (right and keycode in MODIFIERS) else 0)


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_keys.clear()
	_mats.clear()
	_base_colors.clear()
	_held.clear()
	_tweens.clear()

	var total_w := 15.0 * key_pitch
	var total_d := 5.0 * key_pitch

	var base := MeshInstance3D.new()
	base.name = "Base"
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(total_w + 0.04, 0.03, total_d + 0.04)
	base.mesh = base_mesh
	base.position = Vector3(0.0, -0.015, 0.0)
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = base_color
	base_mat.roughness = 0.6
	base.material_override = base_mat
	add_child(base)

	# Row 0 (number row) is at -Z, nearest the cat. The space bar row is at +Z.
	# Seen from the camera the keyboard reads upright, with Q on the left.
	for r in ROWS.size():
		var row: Array = ROWS[r]
		var x := -total_w / 2.0
		var z := -total_d / 2.0 + (r + 0.5) * key_pitch
		for entry in row:
			var keycode: int = entry[0]
			var legend: String = entry[1]
			var width: float = entry[2]
			var right: bool = entry.size() > 3 and entry[3] == "R"
			var w := width * key_pitch
			_add_key(keycode, legend, right, Vector3(x + w / 2.0, 0.0, z), w)
			x += w


func _add_key(keycode: int, legend: String, right: bool, pos: Vector3, w: float) -> void:
	var id := _id(keycode, right)
	var key := Node3D.new()
	key.name = "Key%d" % id
	key.position = pos

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(w - key_gap, key_height, key_pitch - key_gap)
	mesh.mesh = box
	mesh.position = Vector3(0.0, key_height / 2.0, 0.0)
	var is_word := legend.length() > 1
	var col := modifier_color if (keycode in MODIFIERS or is_word) else key_color
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.5
	mesh.material_override = mat
	key.add_child(mesh)

	if legend != "":
		var label := Label3D.new()
		label.text = legend
		label.font_size = 26 if is_word else 40
		label.pixel_size = 0.0009
		label.modulate = legend_color
		label.shaded = false
		label.double_sided = false
		label.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		label.position = Vector3(0.0, key_height + 0.0005, 0.0)
		key.add_child(label)

	add_child(key)
	_keys[id] = key
	_mats[id] = mat
	_base_colors[id] = col


## The key node for a physical keycode, or null if this keyboard has no such key.
func get_key(keycode: int, right := false) -> Node3D:
	return _keys.get(_id(keycode, right)) as Node3D


## World position of the top surface of a key (where a paw should touch).
func key_top_world(key: Node3D) -> Vector3:
	return key.to_global(Vector3(0.0, key_height, 0.0))


## Push a key down and keep it down until release() (or until it is no longer held).
func press(keycode: int, right := false) -> Node3D:
	var id := _id(keycode, right)
	var key := _keys.get(id) as Node3D
	if key == null:
		return null
	_held[id] = Time.get_ticks_msec()
	_move_key(id, -key_travel, pressed_color, 0.03)
	return key


func release(keycode: int, right := false) -> void:
	var id := _id(keycode, right)
	if _keys.has(id):
		_release_id(id)


func release_all() -> void:
	for id in _held.keys():
		_release_id(id)


## A self-contained press-and-release. Used for decorative taps.
func tap_visual(keycode: int, hold := 0.09) -> Node3D:
	var id := _id(keycode)
	var key := _keys.get(id) as Node3D
	if key == null:
		return null
	_held.erase(id)
	_kill_tween(id)
	var tw := create_tween()
	_tweens[id] = tw
	tw.tween_property(key, "position:y", -key_travel, 0.03)
	tw.parallel().tween_property(_mats[id], "albedo_color", pressed_color, 0.03)
	tw.tween_interval(hold)
	tw.tween_property(key, "position:y", 0.0, 0.06)
	tw.parallel().tween_property(_mats[id], "albedo_color", _base_colors[id], 0.06)
	return key


func _process(_delta: float) -> void:
	if _held.is_empty():
		return
	# Safety net: macOS can swallow key-up events (for example while Cmd is held).
	var now := Time.get_ticks_msec()
	for id in _held.keys():
		var keycode := int(id) >> 1
		var still_down := Input.is_physical_key_pressed(keycode as Key)
		var too_long := now - int(_held[id]) > 2500 and not (keycode in MODIFIERS)
		if not still_down or too_long:
			_release_id(id)


func _release_id(id: int) -> void:
	_held.erase(id)
	_move_key(id, 0.0, _base_colors[id], 0.06)


func _kill_tween(id: int) -> void:
	var old = _tweens.get(id)
	if old is Tween and old.is_valid():
		old.kill()


func _move_key(id: int, y: float, color: Color, time: float) -> void:
	_kill_tween(id)
	var tw := create_tween().set_parallel(true)
	_tweens[id] = tw
	tw.tween_property(_keys[id], "position:y", y, time)
	tw.tween_property(_mats[id], "albedo_color", color, time)
