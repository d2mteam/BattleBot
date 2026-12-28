class_name Punch
extends Weapon

## Găng đấm lò xo: địch đứng ngay trước mặt là tung cú đấm, hất văng cả xe.
## Sát thương vừa phải, mạnh ở chỗ lật được xe địch hoặc đẩy nó vào tường gai.

const STROKE := 0.8        ## găng vươn ra bao xa (m)
const PULL_BACK := 1.5     ## tốc độ thu về (lần/giây)
const LIFT := 0.5

var _wait := 0.3
var _out := 0.0
var _rest := Vector3.INF
var _query := PhysicsShapeQueryParameters3D.new()


func _init() -> void:
	var zone := BoxShape3D.new()
	zone.size = Vector3(0.44, 0.44, 0.9)
	_query.shape = zone
	_query.collision_mask = Vehicle.LAYER_CAR


func tick(delta: float) -> void:
	if not _rest.is_finite():
		_rest = block.aim.position
	_wait -= delta
	_out = move_toward(_out, 0.0, PULL_BACK * delta)
	busy = _wait > 0.6 / def.rate
	if _wait <= 0.0 and car.driver != null:
		_look_for_face()
	var reach := _out * STROKE
	block.aim.position = _rest + Vector3.FORWARD * reach
	block.spin.scale.z = 1.0 + reach / 0.2  # lò xo dài 0,2 m lúc nén


func _look_for_face() -> void:
	var facing := block.global_basis.orthonormalized()
	_query.exclude = [car.get_rid()]
	_query.transform = Transform3D(facing, block.global_position - facing.z * 1.0)
	var glove := block.aim.global_position
	var best: Block = null
	for f in car.get_world_3d().direct_space_state.intersect_shape(_query, 16):
		var b := Block.from_shape(f.collider, f.shape)
		if b != null and b.alive and (best == null
				or b.middle().distance_squared_to(glove) < best.middle().distance_squared_to(glove)):
			best = b
	if best == null:
		return
	_wait = 1.0 / def.rate
	_out = 1.0
	var foe := best.get_parent() as Vehicle
	var spot := best.middle()
	foe.hurt(best, def.damage, car)
	foe.apply_impulse((-facing.z + Vector3.UP * LIFT).normalized() * def.kick, (spot - foe.global_position) * 0.5)
	car.apply_impulse(facing.z * def.recoil, block.global_position - car.global_position)
	car.fired.emit(def.recoil)
	Sfx.play(car.get_parent(), &"punch", spot)
	Fx.sparks(car.get_parent(), spot, facing.z, 14, Color("FFE27A"))
	FxGlow.word(car.get_parent(), spot, ["BỐP!", "BINH!", "HỰ!"].pick_random(), Color("FFD23F"), 1.5)
