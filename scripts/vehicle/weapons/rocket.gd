class_name Rocket
extends Node3D

## Tên lửa đang bay: tăng tốc dần và bẻ lái về phía mục tiêu, chạm đâu nổ đó.

const SPEED_FROM := 6.0
const SPEED_TO := 17.0
const PICK_UP := 16.0      ## gia tốc (m/s²)
const TURN := 2.9          ## bẻ lái nhanh nhất (rad/s)
const LIFE := 3.2

var _def: PartDef
var _car: Vehicle
var _prey: Vehicle
var _dir := Vector3.FORWARD
var _speed := SPEED_FROM
var _age := 0.0
var _offset := Vector3.ZERO
var _trail: GPUParticles3D


static func launch(car: Vehicle, def: PartDef, at: Vector3, dir: Vector3) -> void:
	var r := Rocket.new()
	r._def = def
	r._car = car
	r._prey = car.target
	r._dir = dir
	r._offset = Vector3(randf_range(-0.5, 0.5), randf_range(-0.1, 0.3), randf_range(-0.5, 0.5))
	r.add_child(_shape())
	car.get_parent().add_child(r)
	r.look_at_from_position(at, at + dir)
	r.reset_physics_interpolation()
	r._trail = FxGlow.trail(r, Color("FF6A1F"))


func _physics_process(delta: float) -> void:
	_age += delta
	_speed = minf(_speed + PICK_UP * delta, SPEED_TO)
	if _age > 0.18 and is_instance_valid(_prey) and not _prey.dead:
		var want := (_prey.core.middle() + _offset - global_position).normalized()
		var off := _dir.angle_to(want)
		if off > 0.001:
			_dir = _dir.slerp(want, minf(1.0, TURN * delta / off)).normalized()
	var owner_car := _car if is_instance_valid(_car) else null
	var from := global_position
	var to := from + _dir * _speed * delta
	var skip: Array[RID] = []
	if owner_car != null:
		skip.append(owner_car.get_rid())
	var ray := PhysicsRayQueryParameters3D.create(from, to,
			Vehicle.LAYER_WORLD | Vehicle.LAYER_CAR | Vehicle.LAYER_LOOSE, skip)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() and _age < LIFE:
		look_at_from_position(to, to + _dir, Vector3.UP if absf(_dir.y) < 0.95 else Vector3.RIGHT)
		return
	FxGlow.let_go(_trail, get_parent())
	Explosion.boom(get_parent(), hit.get("position", to), _def, owner_car)
	queue_free()


static func _shape() -> Node3D:
	var root := Node3D.new()
	for piece: Array in [[0.045, 0.045, 0.24, 0.0, Color("F2F4F8")], [0.0, 0.046, 0.12, -0.18, Color("E53B3B")],
			[0.05, 0.05, 0.04, 0.05, Color("FFC233")]]:
		var tube := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = piece[0]
		mesh.bottom_radius = piece[1]
		mesh.height = piece[2]
		mesh.radial_segments = 10
		var paint := StandardMaterial3D.new()
		paint.albedo_color = piece[4]
		mesh.material = paint
		tube.mesh = mesh
		tube.rotation.x = -PI * 0.5
		tube.position.z = piece[3]
		root.add_child(tube)
	return root
