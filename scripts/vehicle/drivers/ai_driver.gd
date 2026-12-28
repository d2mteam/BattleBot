class_name AiDriver
extends Driver

## Máy lái. Nhìn xe mình còn gì để chọn lối đánh:
##   có cưa, găng đấm   -> áp sát, ghì vào mà đánh
##   có lửa, điện       -> bám sát ở tầm vài mét
##   còn bom / có súng  -> giữ khoảng cách vừa tầm, luôn chĩa đầu về phía địch
##   hết sạch vũ khí    -> lùi lấy đà rồi lao vào húc

const GUN_RANGE := 7.5
const SHORT_RANGE := 3.2
const STUCK_TIME := 0.9

var _stuck := 0.0
var _back_off := 0.0
var _phase := randf() * TAU


func think(car: Vehicle, delta: float) -> void:
	car.trigger = false
	car.throw_bomb = false
	car.throttle = 0.0
	car.steer = 0.0
	car.aim_at_target()
	if not car.has_aim:
		return

	var gap := car.target.middle() - car.middle()
	var above := -gap.y
	gap.y = 0.0
	var apart := gap.length()
	var dist := maxf(0.0, apart - car.bulk - car.target.bulk)  # xe to thì đo từ mép, không từ tâm
	var nose := -car.global_basis.z
	nose.y = 0.0
	var off := nose.signed_angle_to(gap, Vector3.UP)  # dương = địch ở bên trái

	var saws := car.brawlers()
	var guns := car.shooters()
	var bombs := car.count(PartDef.Kind.BOMB)
	var bomb_reach := 0.0
	var busy := false
	for w in car.weapons:
		if w is BombRack:
			bomb_reach = w.def.reach
		busy = busy or w.busy
	car.trigger = guns > 0
	car.blind_fire = false
	car.throw_bomb = bombs > 0 and dist < bomb_reach and dist > 2.2 and absf(off) < 1.2

	if absf(above) > 0.5 and apart < 1.3:
		_climb_off(car, above > 0.0)
		return
	if _back_off > 0.0:
		_back_off -= delta
		_turn(car, off, -1.0)
		return

	var hold := 0.0
	if saws == 0 and car.short_arms() > 0:
		hold = SHORT_RANGE
	elif saws == 0 and bombs > 0:
		hold = bomb_reach * 0.6
	elif saws == 0 and guns > 0:
		hold = GUN_RANGE

	_phase += delta * 1.7
	if absf(off) > 2.0 and dist < 5.0:
		_turn(car, off, -0.9)  # địch ở ngay sau lưng: lùi quay đầu nhanh hơn chạy vòng
	elif hold > 0.0 and absf(off) < 1.0:
		var pace := clampf((dist - hold) / 2.5, -0.9, 1.0)
		if absf(off) > 0.2 and absf(pace) < 0.5:
			pace = 0.5 if dist > hold * 0.7 else -0.5  # xe phải lăn bánh thì mới xoay được
		_turn(car, off + sin(_phase) * 0.05, pace)
	else:
		_turn(car, off + sin(_phase) * 0.05, 1.0 if absf(off) < 1.2 else 0.65)

	# Đẩy mãi không nhúc nhích thì lùi ra. Không có cưa thì ghì vào nhau là vô ích,
	# nên lùi xa hơn để lấy đà húc.
	var close := dist < 2.8
	var jammed := absf(car.throttle) > 0.4 and absf(car.speed) < 0.6
	if close and saws == 0:
		_stuck += delta * (1.0 if jammed else 0.5)
	elif jammed and not busy:
		_stuck += delta * (0.5 if close else 1.0)
	else:
		_stuck = 0.0
	if _stuck > STUCK_TIME:
		_stuck = 0.0
		_back_off = 1.3 if close and saws == 0 else 0.8


## Quay đầu về phía `off` với mức ga `pace`. Lùi thì phải bẻ lái ngược lại.
func _turn(car: Vehicle, off: float, pace: float) -> void:
	car.throttle = pace
	car.steer = clampf(-off * 1.9, -1.0, 1.0) * (-1.0 if pace < 0.0 else 1.0)


## Hai xe đang cưỡi lên nhau: tách ra theo hai hướng ngược nhau.
func _climb_off(car: Vehicle, on_top: bool) -> void:
	var same_way := car.global_basis.z.dot(car.target.global_basis.z) > 0.0
	car.throttle = 1.0 if on_top or not same_way else -1.0
