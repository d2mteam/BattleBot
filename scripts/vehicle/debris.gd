class_name Debris
extends RigidBody3D

## Cụm khối đã rụng khỏi xe. Giữ vận tốc lúc rời xe, nằm lại một lúc rồi biến mất.

const LIFE := 8.0
const FADE := 0.6
const MAX_ALIVE := 45

static var _alive: Array[Debris] = []

var _age := 0.0
var _blocks: Array[Block] = []


static func spawn(car: Vehicle, lump: Array[Block]) -> Debris:
	var d := Debris.new()
	d.collision_layer = Vehicle.LAYER_LOOSE
	d.collision_mask = Vehicle.LAYER_WORLD | Vehicle.LAYER_CAR | Vehicle.LAYER_LOOSE
	d.angular_damp = 0.6
	var list: Array[Blueprint.Placed] = []
	for b in lump:
		list.append(b.placed)
	var props := Blueprint.mass_props(list)
	d.mass = props.mass
	d.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	d.center_of_mass = props.com
	d.inertia = props.inertia
	d.transform = car.transform
	car.get_parent().add_child(d)
	for b in lump:
		b.alive = false  # hết là mục tiêu, nhưng mô hình và hình va chạm vẫn còn
		b.move_to(d)
	d._blocks = lump
	d.reset_physics_interpolation()
	d.angular_velocity = car.angular_velocity
	d.linear_velocity = car.linear_velocity + car.angular_velocity.cross(
			car.global_basis * (props.com - car.center_of_mass))
	_alive.append(d)
	if _alive.size() > MAX_ALIVE:
		_alive[0]._age = maxf(_alive[0]._age, LIFE)
	return d


func _physics_process(delta: float) -> void:
	_age += delta
	if _age < LIFE:
		return
	# RigidBody3D không cho đổi tỉ lệ, nên thu nhỏ từng khối bên trong.
	collision_layer = 0
	collision_mask = Vehicle.LAYER_WORLD
	var k := 1.0 - (_age - LIFE) / FADE
	if k <= 0.05:
		queue_free()
		return
	for b in _blocks:
		b.scale = Vector3.ONE * k


func _exit_tree() -> void:
	_alive.erase(self)
