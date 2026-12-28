class_name MachineGun
extends Turret

## Súng máy: bắn nhanh. Xả càng lâu nòng càng nảy, đạn càng tản.

const SPREAD := 0.018

var _wait := 0.0


func _init() -> void:
	slide = 0.055
	climb = 0.016
	settle = 9.0


func tick(delta: float) -> void:
	_wait = maxf(_wait - delta, -delta)
	track(delta)
	if wants_fire() and _wait <= 0.0:
		_wait += 1.0 / def.rate
		_fire()


func _fire() -> void:
	var from := block.muzzle.global_position
	var b := block.muzzle.global_basis.orthonormalized()
	var dir := (-b.z + b.x * randfn(0.0, SPREAD) + b.y * randfn(0.0, SPREAD)).normalized()
	var to := from + dir * def.reach
	var world := car.get_parent()
	var ray := PhysicsRayQueryParameters3D.create(from, to,
			Vehicle.LAYER_WORLD | Vehicle.LAYER_CAR | Vehicle.LAYER_LOOSE, [car.get_rid()])
	var hit := car.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		to = hit.position
		var body := hit.collider as RigidBody3D
		if body is Vehicle:
			body.hurt(Block.from_shape(body, hit.shape), def.damage, car)
			Sfx.play(world, &"tink", to)
		if body != null:
			body.apply_impulse(dir * def.kick, to - body.global_position)
		Fx.sparks(world, to, hit.normal, 4)
	Fx.tracer(world, from, to)
	Fx.muzzle(block.muzzle)
	Sfx.play(world, &"gun", from)
	kick_back(dir)
