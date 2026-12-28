# res://scripts/widget_window.gd
extends Node

## Window setup, corner placement, dragging, right-click menu, optional click-through.

const MARGIN := 24
const HANDLE_SIZE := 36                 # click-through: only this top-right square accepts the mouse
const CLICK_THROUGH_AT_START := false   # keep false: relaunching always recovers a stuck widget

enum Menu { CLICK_THROUGH, ALWAYS_ON_TOP, QUIT }

var _window: Window
var _menu: PopupMenu
var _handle: ColorRect
var _dragging := false
var _drag_offset := Vector2i.ZERO
var _click_through := false


func _ready() -> void:
	_window = get_window()
	_window.borderless = true
	_window.always_on_top = true
	_window.transparent = true
	_window.transparent_bg = true

	# Bottom-right of the usable area (excludes the menu bar and Dock).
	var area := DisplayServer.screen_get_usable_rect(DisplayServer.get_primary_screen())
	_window.position = area.end - _window.size - Vector2i(MARGIN, MARGIN)

	_menu = PopupMenu.new()
	_menu.add_check_item("Click-through (corner handle stays clickable)", Menu.CLICK_THROUGH)
	_menu.add_check_item("Always on top", Menu.ALWAYS_ON_TOP)
	_menu.add_separator()
	_menu.add_item("Quit", Menu.QUIT)
	_menu.set_item_checked(_menu.get_item_index(Menu.ALWAYS_ON_TOP), true)
	_menu.id_pressed.connect(_on_menu_id_pressed)
	_menu.about_to_popup.connect(_apply_passthrough.bind(true))
	_menu.popup_hide.connect(_apply_passthrough.bind(false))
	add_child(_menu)

	# A small visible handle so you can always find the menu in click-through mode.
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_handle = ColorRect.new()
	_handle.color = Color(0.36, 0.66, 0.9, 0.6)
	_handle.size = Vector2(HANDLE_SIZE, HANDLE_SIZE)
	_handle.position = Vector2(_window.size.x - HANDLE_SIZE, 0)
	_handle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_handle.visible = false
	layer.add_child(_handle)

	set_click_through(CLICK_THROUGH_AT_START)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = true
			_drag_offset = DisplayServer.mouse_get_position() - _window.position
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_menu.popup(Rect2i(Vector2i(event.position), Vector2i.ZERO))


func _process(_delta: float) -> void:
	if not _dragging:
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_dragging = false
		return
	_window.position = DisplayServer.mouse_get_position() - _drag_offset


func set_click_through(enabled: bool) -> void:
	_click_through = enabled
	_menu.set_item_checked(_menu.get_item_index(Menu.CLICK_THROUGH), enabled)
	_handle.visible = enabled
	_apply_passthrough(_menu.visible)


# An empty polygon means "the whole window accepts the mouse".
# In click-through mode only the corner handle accepts it.
# While the menu is open, the whole window accepts it so menu items can be clicked.
func _apply_passthrough(menu_open: bool) -> void:
	if _click_through and not menu_open:
		var s := Vector2(_window.size)
		var h := float(HANDLE_SIZE)
		_window.mouse_passthrough_polygon = PackedVector2Array([
			Vector2(s.x - h, 0), Vector2(s.x, 0), Vector2(s.x, h), Vector2(s.x - h, h)])
	else:
		_window.mouse_passthrough_polygon = PackedVector2Array()


func _on_menu_id_pressed(id: int) -> void:
	match id:
		Menu.CLICK_THROUGH:
			set_click_through(not _click_through)
		Menu.ALWAYS_ON_TOP:
			_window.always_on_top = not _window.always_on_top
			_menu.set_item_checked(_menu.get_item_index(Menu.ALWAYS_ON_TOP), _window.always_on_top)
		Menu.QUIT:
			get_tree().quit()
