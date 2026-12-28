class_name MineLayer
extends Weapon

## Thùng rải mìn: đang chạy thì cứ một lúc lại thả một quả ra sau. Trị xe hay bám đuôi.

const MOST := 3            ## số mìn nằm trên sân cùng lúc, tính cho mỗi thùng

var _wait := 1.2
var _laid: Array[Mine] = []


func tick(delta: float) -> void:
	_wait -= delta
	block.shell.visible = _wait < 0.8
	if _wait > 0.0 or car.driver == null or absf(car.speed) < 1.0:
		return
	_laid = _laid.filter(func(m: Variant) -> bool: return is_instance_valid(m))
	if _laid.size() >= MOST:
		return
	_wait = 1.0 / def.rate
	_laid.append(Mine.drop(car, def, block.shell.global_position))
