# res://scripts/main.gd
extends Node3D

@onready var _cat: PetCat = $Cat


func _ready() -> void:
	# Optional: only used if you add the Milestone 4 GlobalTyping node.
	var typing = get_node_or_null("GlobalTyping")
	if typing and typing.has_signal("key_down"):
		typing.connect("key_down", _on_global_key_down)


func _input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if key_event == null or key_event.echo:
		return
	var code: int = key_event.physical_keycode
	if code == KEY_NONE:
		code = key_event.keycode
	var right_side := key_event.location == KEY_LOCATION_RIGHT
	if key_event.pressed:
		_cat.on_key_down(code, right_side)
	else:
		_cat.on_key_up(code, right_side)


func _on_global_key_down() -> void:
	if not get_window().has_focus():
		_cat.on_anonymous_key_down()
