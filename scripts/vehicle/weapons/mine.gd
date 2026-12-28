class_name Mine
extends Node3D

## Quả mìn nằm trên sân: xe địch lại gần là nổ. Xe đã rải ra thì đi qua không sao,
## nhưng đứng gần lúc nó nổ thì vẫn dính.

const ARM := 0.8
const LIFE := 22.0
const SENSE := 0.75

var _def: PartDef
var _car: Vehicle
var _age := 0.0
var _query := PhysicsShapeQueryParameters3D.new()
var _light := OmniLight3D.new()


static func drop(car: Vehicle, def: PartDef, at: Vector3) -> Mine:
	var m := Mine.new()
	m._def = def
	m._car = car
	var look := def.model.instantiate() as Node3D
	PartMaterials.dress(look, car.color, car.trim)
	look.find_child("Body", true, false).free()
	(look.find_child("Shell", true, false) as Node3D).position = Vector3.ZERO
	m.add_child(look)
	var ball := SphereShape3D.new()
	ball.radius = SENSE
	m._query.shape = ball
	m._query.collision_mask = Vehicle.LAYER_CAR
	m._light.light_color = Color("FF3B2F")
	m._light.omni_range = 1.6
	m._light.position.y = 0.2
	m.add_child(m._light)
	var world := car.get_parent() as Node3D
	var ray := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 6.0, Vehicle.LAYER_WORLD)
	var floor_hit := world.get_world_3d().direct_space_state.intersect_ray(ray)
	m.position = floor_hit.get("position", at) + Vector3.UP * 0.045
	world.add_child(m)
	m.reset_physics_interpolation()
	Sfx.play(world, &"mine_drop", m.position)
	return m


func _physics_process(delta: float) -> void:
	_age += delta
	_light.light_energy = 2.2 if fmod(_age, 0.5) < 0.14 else 0.0
	if _age < ARM:
		return
	if _age > LIFE:
		queue_free()
		return
	_query.transform = global_transform
	for f in get_world_3d().direct_space_state.intersect_shape(_query, 8):
		if f.collider != _car:
			queue_free()
			Explosion.boom(get_parent(), global_position + Vector3.UP * 0.1, _def,
					_car if is_instance_valid(_car) else null)
			return
