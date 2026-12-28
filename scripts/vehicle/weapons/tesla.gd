class_name Tesla
extends Weapon

## Cột điện: địch vào tầm là tự phóng, không cần ngắm, hướng nào cũng tới. Tia nhảy tiếp
## sang các khối bên cạnh và làm xe địch chập điện: đứng máy, ngưng bắn trong chốc lát.

const HOP := 1.5
const FADE: Array[float] = [1.0, 0.75, 0.55, 0.4]
const JAM := 0.4
const COLOR := Color("8FD0FF")

var _wait := 0.5
var _idle: FxGlow.Zap
var _flick := 0.0


func tick(delta: float) -> void:
	_wait -= delta
	busy = _wait > 1.0 / def.rate - 0.5
	block.spin.rotate_y(delta * (3.0 if _wait > 0.0 else 14.0))
	_crackle(delta)
	var foe := car.target
	if _wait > 0.0 or car.driver == null or foe == null or foe.dead:
		return
	var from := block.muzzle.global_position
	var rest: Array[Block] = []
	rest.assign(foe.blocks.values())
	var reach := def.reach
	for share in FADE:
		var next := _nearest(rest, from, reach)
		if next == null:
			break
		if share == FADE[0]:
			_wait = 1.0 / def.rate
			foe.jam(JAM)
			car.fired.emit(60.0)
			Sfx.play(car.get_parent(), &"tesla", from)
		var spot := next.middle()
		FxGlow.bolt(car.get_parent(), from, spot, COLOR, 0.09 * share)
		Fx.sparks(car.get_parent(), spot, from - spot, 6, COLOR)
		foe.hurt(next, def.damage * share, car)
		rest.erase(next)
		from = spot
		reach = HOP


func _nearest(list: Array[Block], from: Vector3, reach: float) -> Block:
	var best: Block = null
	for b in list:
		var far := b.middle().distance_to(from)
		if far < reach:
			reach = far
			best = b
	return best


## Tia nhỏ lách tách quanh quả cầu khi đã nạp đầy.
func _crackle(delta: float) -> void:
	if _idle == null:
		_idle = FxGlow.Zap.new(COLOR)
		block.muzzle.add_child(_idle)
	_idle.visible = _wait <= 0.0
	_flick -= delta
	if _idle.visible and _flick <= 0.0:
		_flick = 0.07
		var out := Vector3(randf_range(-1, 1), randf_range(-0.6, 0.8), randf_range(-1, 1)).normalized()
		_idle.strike(out * 0.1, out * 0.34, 0.02, 0.3)
