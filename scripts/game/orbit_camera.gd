class_name OrbitCamera
extends Node3D

## Camera xoay quanh một điểm: giữ chuột phải (hoặc chuột giữa) kéo để xoay, lăn để zoom.
## Dùng chung cho xưởng và trận đấu; rút gọn từ OrbitCameraRig của project cafe-3d.

const CLICK_SLOP := 6.0

@export var sensitivity := 0.006
@export var smoothing := 12.0
@export var min_distance := 3.0
@export var max_distance := 9.0
@export var min_pitch := -5.0
@export var max_pitch := 80.0

var focus := Vector3.ZERO
var distance := 6.0
var yaw := 0.0
var pitch := 0.4
var camera := Camera3D.new()
## Lần nhấn chuột phải vừa rồi có kéo đi xa không (để phân biệt với bấm để xóa khối).
var dragged := false

var _held := false
var _moved := 0.0
var _focus_now := Vector3.ZERO
var _distance_now := 6.0
var _yaw_now := 0.0
var _pitch_now := 0.4
var _shake := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.fov = 55.0
	add_child(camera)
	camera.make_current()
	snap()


## Nhảy thẳng tới vị trí đích, không lướt.
func snap() -> void:
	_focus_now = focus
	_distance_now = distance
	_yaw_now = yaw
	_pitch_now = pitch
	_place()


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


## Bắt đầu hoặc thôi kéo để xoay.
func grab(on: bool) -> void:
	_held = on
	if on:
		_moved = 0.0
		dragged = false


func turning() -> bool:
	return _held and dragged


func turn(yaw_by: float, pitch_by: float) -> void:
	yaw += yaw_by
	pitch = clampf(pitch + pitch_by, deg_to_rad(min_pitch), deg_to_rad(max_pitch))


func handle(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				grab(event.pressed)
				return event.button_index == MOUSE_BUTTON_MIDDLE
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					var step := 0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.11
					distance = clampf(distance * step, min_distance, max_distance)
				return true
	elif event is InputEventMouseMotion and _held:
		_moved += event.relative.length()
		dragged = dragged or _moved > CLICK_SLOP
		if dragged:
			turn(-event.relative.x * sensitivity, event.relative.y * sensitivity)
		return dragged
	return false


func _process(delta: float) -> void:
	var k := 1.0 - exp(-smoothing * delta)
	_focus_now = _focus_now.lerp(focus, k)
	_distance_now = lerpf(_distance_now, distance, k)
	_yaw_now = lerp_angle(_yaw_now, yaw, k)
	_pitch_now = lerpf(_pitch_now, pitch, k)
	_shake = move_toward(_shake, 0.0, delta * 1.6)
	_place()


func _place() -> void:
	# yaw = 0 nhìn từ phía sau xe (xe hướng về -Z).
	var dir := Vector3(sin(_yaw_now) * cos(_pitch_now), sin(_pitch_now), cos(_yaw_now) * cos(_pitch_now))
	camera.look_at_from_position(_focus_now + dir * _distance_now, _focus_now)
	if _shake > 0.0:
		var a := _shake * _shake * 0.35
		camera.h_offset = randf_range(-a, a)
		camera.v_offset = randf_range(-a, a)
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
