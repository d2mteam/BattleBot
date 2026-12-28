class_name GearSaw
extends Weapon

## Bánh răng cưa: quay liên tục, chạm đâu nghiền đó. Mép trước quay lên trên nên
## vừa cắt vừa hất đầu xe địch, đồng thời ghì đầu xe mình xuống.

const SPIN := 24.0
const RECOIL := 0.35

var _query := PhysicsShapeQueryParameters3D.new()
var _spark := 0.0


func _init() -> void:
	var disc := CylinderShape3D.new()
	disc.radius = 0.62
	disc.height = 0.2
	_query.shape = disc
	_query.collision_mask = Vehicle.LAYER_CAR | Vehicle.LAYER_LOOSE


func tick(delta: float) -> void:
	block.spin.rotate_x(SPIN * delta)
	busy = false
	Sfx.hold(block, &"saw", 1.0)
	var hub := block.spin.global_position
	var axis := block.global_basis.x
	_query.exclude = [car.get_rid()]
	_query.transform = Transform3D(block.global_basis * Basis(Vector3.BACK, PI * 0.5), hub)
	var found := car.get_world_3d().direct_space_state.intersect_shape(_query, 16)
	if found.is_empty():
		Sfx.hold(block, &"grind", 0.0)
		return

	var victims: Dictionary[Block, float] = {}
	var body: RigidBody3D = null
	for f in found:
		body = f.collider as RigidBody3D
		if body is Vehicle:
			var b := Block.from_shape(body, f.shape)
			if b != null and b.alive:
				victims[b] = b.middle().distance_to(hub)
	Sfx.hold(block, &"grind", 0.0 if victims.is_empty() else 1.0, randf_range(0.92, 1.08))
	if victims.is_empty():
		if body != null and not body is Vehicle:  # đẩy thùng, mảnh vỡ ra chỗ khác
			body.apply_central_force(-block.global_basis.z * def.kick * 0.3)
		return

	busy = true
	var near: Array[Block] = []
	near.assign(victims.keys())
	near.sort_custom(func(a: Block, b: Block) -> bool: return victims[a] < victims[b])
	near = near.slice(0, 2)
	var foe := near[0].get_parent() as Vehicle
	for b in near:
		foe.hurt(b, def.damage * delta / near.size(), car)
	var out := (near[0].middle() - hub).slide(axis).normalized()
	var fling := (axis.cross(out) + out * 0.35) * def.kick
	var point := hub + out * 0.5
	foe.apply_force(fling, point - foe.global_position)
	car.apply_force(-fling * RECOIL, hub - car.global_position)
	_spark -= delta
	if _spark <= 0.0:
		_spark = 0.07
		Fx.sparks(car.get_parent(), point, axis.cross(out), 7, Color(1.0, 0.6, 0.25))
