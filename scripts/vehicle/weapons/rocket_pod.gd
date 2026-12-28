class_name RocketPod
extends Turret

## Giàn tên lửa: khóa mục tiêu rồi phóng loạt bốn quả, mỗi quả tự lượn theo xe địch.
## Tên lửa rẽ có giới hạn, nên chạy ngang thật nhanh hoặc nấp sau vật cản là né được.

const SALVO := 4
const GAP := 0.17
const TUBES: Array[Vector3] = [Vector3(-0.09, 0.085, 0), Vector3(0.09, -0.085, 0),
		Vector3(0.09, 0.085, 0), Vector3(-0.09, -0.085, 0)]

var _wait := 0.6
var _left := 0
var _gap := 0.0


func _init() -> void:
	turn_speed = 2.4
	slide = 0.07
	climb = 0.03
	settle = 7.0


func tick(delta: float) -> void:
	_wait -= delta
	_gap -= delta
	track(delta)
	if _left == 0 and _wait <= 0.0 and wants_fire():
		_left = SALVO
		_wait = SALVO / def.rate
	if _left > 0 and _gap <= 0.0:
		_gap = GAP
		_left -= 1
		_fire(TUBES[_left])


func _fire(tube: Vector3) -> void:
	var aim := block.muzzle.global_basis.orthonormalized()
	var from := block.muzzle.global_position + aim * tube
	# Mỗi quả tỏa ra một hướng rồi mới chụm lại, nhìn đẹp mà cũng khó né hết.
	var dir := (-aim.z + aim * Vector3(tube.x * 2.6, 0.16 + tube.y * 1.6, 0)).normalized()
	Rocket.launch(car, def, from, dir)
	Fx.muzzle(block.muzzle)
	Sfx.play(car.get_parent(), &"rocket", from)
	kick_back(-aim.z)
