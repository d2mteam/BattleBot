class_name Turret
extends Weapon

## Phần chung của mọi món biết ngắm: xoay nòng về phía mục tiêu và độ giật.
##
## Nòng chỉ xoay trong một góc hẹp quanh hướng gắn, nên cách đặt súng và cách lái vẫn
## quyết định có bắn trúng hay không.
##
## Giật gồm ba thứ xảy ra cùng lúc: xe bị đẩy ngược lại (lực thật, đặt ở đầu nòng nên xe
## chồm lên), nòng thụt vào rồi hồi về, và nòng nảy lên làm viên sau bay lệch.

const YAW := 0.45
const PITCH_UP := 0.6

var turn_speed := 4.0
var dip := -0.3            ## nòng cúi xuống được bao nhiêu (rad)
var locked := false

## Nòng thụt vào bao xa mỗi phát (m), nảy lên bao nhiêu (rad), hồi về nhanh cỡ nào.
var slide := 0.05
var climb := 0.01
var settle := 10.0

var _yaw := 0.0
var _pitch := 0.0
var _back := 0.0
var _jump := Vector2.ZERO
var _rest := Vector3.INF


func wants_fire() -> bool:
	return car.trigger and (locked or car.blind_fire)


## Điểm cần ngắm. Đạn bay cong thì ngắm cao hơn mục tiêu.
func aim_at() -> Vector3:
	return car.aim_point


func track(delta: float) -> void:
	if not _rest.is_finite():
		_rest = block.aim.position
	var want_yaw := 0.0
	var want_pitch := 0.0
	locked = false
	if car.has_aim:
		var d := block.global_basis.transposed() * (aim_at() - block.aim.global_position)
		var yaw := atan2(-d.x, -d.z)
		var pitch := atan2(d.y, Vector2(d.x, d.z).length())
		if absf(yaw) < YAW and pitch > dip and pitch < PITCH_UP and d.length() < def.reach:
			want_yaw = yaw
			want_pitch = pitch
			locked = true
	_yaw = move_toward(_yaw, want_yaw, turn_speed * delta)
	_pitch = move_toward(_pitch, want_pitch, turn_speed * delta)
	locked = locked and absf(_yaw - want_yaw) < 0.06 and absf(_pitch - want_pitch) < 0.06

	var ease_back := exp(-settle * delta)
	_back *= ease_back
	_jump *= ease_back
	block.aim.rotation = Vector3(_pitch + _jump.y, _yaw + _jump.x, 0.0)
	block.aim.position = _rest + block.aim.basis.z * _back


## Gọi mỗi khi bắn một phát theo hướng `dir`.
func kick_back(dir: Vector3) -> void:
	_back = slide
	_jump += Vector2(randf_range(-0.6, 0.6), randf_range(0.7, 1.3)) * climb
	car.apply_impulse(-dir * def.recoil, block.muzzle.global_position - car.global_position)
	car.fired.emit(def.recoil)
