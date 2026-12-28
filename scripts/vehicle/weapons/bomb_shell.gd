class_name BombShell
extends RigidBody3D

## Bom hoặc đạn đại bác đang bay. Trúng xe địch thì nổ ngay, chạm thứ khác thì chờ hết ngòi.

const MAX_LIFE := 3.0

var _def: PartDef
var _owner_car: Vehicle
var _left := MAX_LIFE
var _fuse := 0.0


## `look`: hình quả đạn. `fuse`: chạm đất xong bao lâu mới nổ (giây).
static func launch(car: Vehicle, def: PartDef, at: Vector3, velocity: Vector3,
		look: Node3D, radius: float, fuse: float) -> void:
	var shell := BombShell.new()
	shell._def = def
	shell._owner_car = car
	shell._fuse = fuse
	shell.mass = def.mass * 0.6
	shell.collision_layer = Vehicle.LAYER_LOOSE
	shell.collision_mask = Vehicle.LAYER_WORLD | Vehicle.LAYER_CAR
	shell.continuous_cd = true
	shell.contact_monitor = true
	shell.max_contacts_reported = 4
	shell.angular_damp = 2.0
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	(shape.shape as SphereShape3D).radius = radius
	shell.add_child(shape)
	shell.add_child(look)
	shell.add_collision_exception_with(car)
	shell.position = at
	car.get_parent().add_child(shell)
	shell.reset_physics_interpolation()
	shell.linear_velocity = velocity
	shell.angular_velocity = Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
	shell.body_entered.connect(shell._on_touch)


func _on_touch(body: Node) -> void:
	_left = 0.0 if body is Vehicle else minf(_left, _fuse)


func _physics_process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		Explosion.boom(get_parent(), global_position, _def,
				_owner_car if is_instance_valid(_owner_car) else null)
