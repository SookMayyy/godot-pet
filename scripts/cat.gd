# res://scripts/cat.gd  (static hachiware: arm warp + optional proxy paws + exact keys)
class_name PetCat
extends Node3D

# Touch-typing split. "Screen left" is the viewer's left, where Q is.
const LEFT_LETTERS := [KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_A, KEY_S, KEY_D, KEY_F,
		KEY_G, KEY_Z, KEY_X, KEY_C, KEY_V, KEY_B]
const RIGHT_LETTERS := [KEY_Y, KEY_U, KEY_I, KEY_O, KEY_P, KEY_H, KEY_J, KEY_K, KEY_L,
		KEY_N, KEY_M]
const LEFT_OTHER := [KEY_QUOTELEFT, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_TAB, KEY_CAPSLOCK]
const MODIFIERS := [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]

const WARP_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform vec3 pivot_l;
uniform vec3 hand_l;
uniform mat3 rot_l;
uniform float stretch_l = 1.0;
uniform vec3 pivot_r;
uniform vec3 hand_r;
uniform mat3 rot_r;
uniform float stretch_r = 1.0;

uniform float zone_radius = 0.6;
uniform float zone_soft = 0.4;
uniform float root_fraction = 0.5;

vec3 warp_arm(vec3 v, vec3 pivot, vec3 hand, mat3 rot, float stretch) {
	vec3 seg = hand - pivot;
	float len2 = max(dot(seg, seg), 0.000001);
	vec3 axis = seg * inversesqrt(len2);
	vec3 o = v - pivot;
	float t = dot(o, seg) / len2;
	float d = length(o - seg * clamp(t, 0.0, 1.0));
	float w = (1.0 - smoothstep(zone_radius, zone_radius + zone_soft, d))
			* smoothstep(0.0, max(root_fraction, 0.001), t);
	vec3 along = axis * dot(o, axis);
	vec3 moved = pivot + rot * ((o - along) + along * stretch);
	return mix(v, moved, w);
}

void vertex() {
	VERTEX = warp_arm(VERTEX, pivot_l, hand_l, rot_l, stretch_l);
	VERTEX = warp_arm(VERTEX, pivot_r, hand_r, rot_r, stretch_r);
}

void fragment() {
	ALBEDO = texture(albedo_tex, UV).rgb;
}
"""

@export_group("Scene links")
@export var keyboard: PetKeyboard      # leave empty to use the child named Keyboard
@export var model: Node3D              # leave empty to use the child named Model

@export_group("Arm warp (moves the model's own arms)")
@export var use_arm_warp := true
@export var warp_zone_radius := 0.6    # mesh units around the arm that get bent
@export var warp_zone_soft := 0.4
@export var warp_root_fraction := 0.5  # how far along the arm the bending fades in
@export var max_stretch := 5.0

@export_group("Proxy paws (fallback: extra cartoon arms)")
@export var show_proxy_paws := false
@export var shoulder_left := Vector3(-0.30, 0.85, 0.30)
@export var shoulder_right := Vector3(0.30, 0.85, 0.30)
@export var arm_length := 0.8
@export var arm_radius := 0.06
@export var paw_radius := 0.085
@export var paw_color := Color(0.95, 0.95, 0.97)
@export var elbow_out := 0.4

@export_group("Motion")
@export var hover_height := 0.07
@export var travel_time := 0.05
@export var press_time := 0.04
@export var hold_time := 0.10
@export var sway_degrees := 4.0
@export var nod_degrees := 3.0
@export var bob_height := 0.008

var _shoulders: Array[MeshInstance3D] = [null, null]
var _elbows: Array[MeshInstance3D] = [null, null]
var _paws: Array[MeshInstance3D] = [null, null]
var _upper: Array[MeshInstance3D] = [null, null]
var _lower: Array[MeshInstance3D] = [null, null]
var _aim: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _tweens: Array[Tween] = [null, null]
var _space_paw := 0
var _anon_paw := 0
var _time := 0.0
var _kick := 0.0
var _lean := 0.0
var _lean_target := 0.0
var _base_basis := Basis.IDENTITY
var _base_pos := Vector3.ZERO

var _mesh: MeshInstance3D
var _warp_mat: ShaderMaterial
var _warp_ok := false
var _pivot: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      # in mesh space
var _rest_hand: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # in mesh space
var _hand_markers: Array[Node3D] = [null, null]


func _ready() -> void:
	if keyboard == null:
		keyboard = get_node_or_null("Keyboard") as PetKeyboard
	if keyboard == null:
		push_warning("PetCat: add a Node3D named Keyboard with pet_keyboard.gd under Cat.")
	if model == null:
		model = get_node_or_null("Model") as Node3D
	if model:
		_base_basis = model.basis
		_base_pos = model.position
	if use_arm_warp:
		_setup_warp()
	if show_proxy_paws:
		_build_paws()
	reset_pose()
	if _warp_ok:
		_update_warp()


func _setup_warp() -> void:
	if model == null:
		return
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty():
		push_warning("PetCat: no MeshInstance3D found under Model.")
		return
	_mesh = meshes[0] as MeshInstance3D
	var names := ["ShoulderLeft", "HandLeft", "ShoulderRight", "HandRight"]
	var nodes: Array[Node3D] = []
	for marker_name in names:
		var m := get_node_or_null(marker_name) as Node3D
		if m == null:
			push_warning("PetCat: add a Marker3D named '%s' as a child of Cat." % marker_name)
			return
		nodes.append(m)
	_pivot[0] = _mesh.to_local(nodes[0].global_position)
	_rest_hand[0] = _mesh.to_local(nodes[1].global_position)
	_pivot[1] = _mesh.to_local(nodes[2].global_position)
	_rest_hand[1] = _mesh.to_local(nodes[3].global_position)
	_hand_markers = [nodes[1], nodes[3]]

	var tex: Texture2D = null
	var src := _mesh.get_active_material(0)
	if src is BaseMaterial3D:
		tex = (src as BaseMaterial3D).albedo_texture
	var shader := Shader.new()
	shader.code = WARP_SHADER
	_warp_mat = ShaderMaterial.new()
	_warp_mat.shader = shader
	_warp_mat.set_shader_parameter("albedo_tex", tex)
	_mesh.material_override = _warp_mat
	_warp_ok = true


# ---------- input from main.gd ----------

## Called once per physical key-down. The key position is used in memory for this one
## animation only. Nothing is stored, printed or sent anywhere.
func on_key_down(keycode: int, right_side := false) -> void:
	if keyboard == null:
		return
	var key := keyboard.press(keycode, right_side)
	_kick = 1.0
	if key == null:
		return   # key is not drawn on this keyboard: just a nod
	var top := keyboard.key_top_world(key)
	_lean_target = clampf(to_local(top).x / 0.5, -1.0, 1.0)
	_tap_paw(_paw_for(keycode, right_side), top)


func on_key_up(keycode: int, right_side := false) -> void:
	if keyboard:
		keyboard.release(keycode, right_side)


## Used by the optional global helper, which only says "a key went down", never which one.
## The cat taps a random letter on alternating sides, purely decorative.
func on_anonymous_key_down() -> void:
	if keyboard == null:
		return
	var paw := _anon_paw
	_anon_paw = 1 - _anon_paw
	var letters: Array = LEFT_LETTERS if paw == 0 else RIGHT_LETTERS
	var keycode: int = letters.pick_random()
	var key := keyboard.tap_visual(keycode)
	_kick = 1.0
	if key:
		var top := keyboard.key_top_world(key)
		_lean_target = clampf(to_local(top).x / 0.5, -1.0, 1.0)
		_tap_paw(paw, top)


func reset_pose() -> void:
	for i in 2:
		var tw: Tween = _tweens[i]
		if tw and tw.is_valid():
			tw.kill()
		_tweens[i] = null
		_aim[i] = _rest_aim(i)
	if keyboard:
		keyboard.release_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		reset_pose()


# ---------- paw choice and animation ----------

# 0 = paw on the left of the screen, 1 = paw on the right.
func _paw_for(keycode: int, right_side: bool) -> int:
	if keycode == KEY_SPACE:
		var p := _space_paw
		_space_paw = 1 - _space_paw
		return p
	if keycode in MODIFIERS:
		return 1 if right_side else 0
	if keycode in LEFT_LETTERS or keycode in LEFT_OTHER:
		return 0
	return 1


func _rest_aim(paw: int) -> Vector3:
	# With the arm warp, "rest" is the arm's original pose (where you put the Hand markers).
	if _warp_ok and _hand_markers[paw] != null:
		return _hand_markers[paw].global_position
	if keyboard == null:
		return global_position
	var home := keyboard.get_key(KEY_F if paw == 0 else KEY_J)
	if home == null:
		return keyboard.global_position
	return keyboard.key_top_world(home) + Vector3.UP * hover_height * 0.6


func _tap_paw(paw: int, key_top: Vector3) -> void:
	var old: Tween = _tweens[paw]
	if old and old.is_valid():
		old.kill()   # retarget from wherever the paw is right now
	var hover := key_top + Vector3.UP * hover_height
	var tw := create_tween()
	_tweens[paw] = tw
	tw.tween_method(_set_aim.bind(paw), _aim[paw], hover, travel_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_method(_set_aim.bind(paw), hover, key_top, press_time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_interval(hold_time)
	tw.tween_method(_set_aim.bind(paw), key_top, _rest_aim(paw), 0.18) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _set_aim(value: Vector3, paw: int) -> void:
	_aim[paw] = value


# ---------- per-frame animation ----------

func _process(delta: float) -> void:
	_time += delta
	_kick = move_toward(_kick, 0.0, delta * 8.0)
	_lean_target = move_toward(_lean_target, 0.0, delta * 3.0)
	_lean = lerpf(_lean, _lean_target, 1.0 - exp(-delta * 14.0))
	if model:
		var roll := deg_to_rad(-_lean * sway_degrees)
		var pitch := deg_to_rad(_kick * nod_degrees)
		model.basis = Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch) * _base_basis
		model.position = _base_pos + Vector3(0.0,
				sin(_time * 2.0) * bob_height - _kick * bob_height * 0.8, 0.0)
	if _warp_ok:
		_update_warp()
	if show_proxy_paws and _paws[0] != null:
		for paw in 2:
			_update_arm(paw)


func _update_warp() -> void:
	for paw in 2:
		var side := "l" if paw == 0 else "r"
		var pivot: Vector3 = _pivot[paw]
		var rest_vec: Vector3 = _rest_hand[paw] - pivot
		var want: Vector3 = _mesh.to_local(_aim[paw]) - pivot
		var rest_len := rest_vec.length()
		var want_len := want.length()
		var rot := Basis.IDENTITY
		var stretch := 1.0
		if rest_len > 0.0001 and want_len > 0.0001:
			rot = Basis(Quaternion(rest_vec / rest_len, want / want_len))
			stretch = clampf(want_len / rest_len, 1.0, max_stretch)
		_warp_mat.set_shader_parameter("pivot_" + side, pivot)
		_warp_mat.set_shader_parameter("hand_" + side, _rest_hand[paw])
		_warp_mat.set_shader_parameter("rot_" + side, rot)
		_warp_mat.set_shader_parameter("stretch_" + side, stretch)
	_warp_mat.set_shader_parameter("zone_radius", warp_zone_radius)
	_warp_mat.set_shader_parameter("zone_soft", warp_zone_soft)
	_warp_mat.set_shader_parameter("root_fraction", warp_root_fraction)


func _update_arm(paw: int) -> void:
	var shoulder := shoulder_left if paw == 0 else shoulder_right
	var hand := to_local(_aim[paw])
	var to_hand := hand - shoulder
	var dist := to_hand.length()
	var dir := to_hand / maxf(dist, 0.0001)

	# Two equal segments. If the hand is far away the arm simply stretches straight.
	var half := arm_length * 0.5
	var along := dist * 0.5
	var height := sqrt(maxf(half * half - along * along, 0.0))
	var pole := Vector3(elbow_out * (-1.0 if paw == 0 else 1.0), -1.0, -0.6)
	var side := pole - dir * pole.dot(dir)
	if side.length() < 0.001:
		side = Vector3.DOWN
	var elbow := shoulder + dir * along + side.normalized() * height

	_shoulders[paw].position = shoulder
	_elbows[paw].position = elbow
	_paws[paw].position = hand
	_place_segment(_upper[paw], shoulder, elbow)
	_place_segment(_lower[paw], elbow, hand)


func _place_segment(seg: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var dir := b - a
	var length := dir.length()
	if length < 0.0001:
		seg.visible = false
		return
	seg.visible = true
	var y := dir / length
	var ref := Vector3.RIGHT if absf(y.dot(Vector3.RIGHT)) < 0.9 else Vector3.BACK
	var x := y.cross(ref).normalized()
	var z := x.cross(y)
	seg.transform = Transform3D(Basis(x, y * length, z), (a + b) * 0.5)


# ---------- building the proxy paws ----------

func _build_paws() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = paw_color
	mat.roughness = 0.9
	for i in 2:
		_shoulders[i] = _make_sphere(arm_radius * 1.15, mat)
		_elbows[i] = _make_sphere(arm_radius, mat)
		_paws[i] = _make_sphere(paw_radius, mat)
		_upper[i] = _make_cylinder(arm_radius, mat)
		_lower[i] = _make_cylinder(arm_radius, mat)


func _make_sphere(radius: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)
	return mi


func _make_cylinder(radius: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 1.0
	mesh.radial_segments = 24
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)
	return mi
