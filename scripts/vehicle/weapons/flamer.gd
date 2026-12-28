class_name Flamer
extends Turret

## Súng phun lửa: tầm ngắn, quét một chùm rộng. Khối trúng lửa còn cháy âm ỉ thêm một lúc,
## nên chỉ cần lướt qua là đã gây sát thương.

const CONE: Array[Vector2] = [Vector2(0, 0), Vector2(0.15, 0.03), Vector2(-0.15, 0.03),
		Vector2(0.05, 0.13), Vector2(-0.05, -0.1)]
const BURN_TIME := 2.4
const BURN_SHARE := 0.16   ## mỗi khối đang cháy mất chừng này phần `damage` mỗi giây

var _jet: GPUParticles3D
var _light: OmniLight3D


func _init() -> void:
	turn_speed = 5.0


func tick(delta: float) -> void:
	track(delta)
	if _light == null:
		_jet = FxGlow.flame(block.muzzle)
		_light = OmniLight3D.new()
		_light.light_color = Color("FF8A2A")
		_light.omni_range = 5.0
		_light.position.z = -1.2
		block.muzzle.add_child(_light)
	var on := wants_fire()
	if _jet != null:
		_jet.emitting = on
	_light.visible = on
	Sfx.hold(block.muzzle, &"flame", 1.0 if on else 0.0)
	_light.light_energy = randf_range(2.0, 3.6)
	busy = false
	if on:
		_burn(delta)


func _burn(delta: float) -> void:
	var aim := block.muzzle.global_basis.orthonormalized()
	var from := block.muzzle.global_position
	var space := car.get_world_3d().direct_space_state
	for spot in CONE:
		var ray := PhysicsRayQueryParameters3D.create(from, from + aim * Vector3(spot.x, spot.y, -1.0) * def.reach,
				Vehicle.LAYER_WORLD | Vehicle.LAYER_CAR | Vehicle.LAYER_LOOSE, [car.get_rid()])
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or not hit.collider is Vehicle:
			continue
		var foe := hit.collider as Vehicle
		var b := Block.from_shape(foe, hit.shape)
		foe.hurt(b, def.damage * delta / CONE.size(), car)
		foe.ignite(b, BURN_TIME, def.damage * BURN_SHARE, car)
		busy = true
	car.apply_force(aim.z * def.recoil, block.muzzle.global_position - car.global_position)
