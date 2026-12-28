class_name Explosion
extends RefCounted

## Vụ nổ: sát thương giảm dần theo khoảng cách và hất văng mọi thứ trong bán kính.

## Bom bị phá khi còn trên xe thì nổ yếu hơn. Nổ trọn sức thì vài quả đặt cạnh nhau
## sẽ nổ dây chuyền, xe chết trước khi kịp ném.
const COOK_OFF := 0.4


static func boom(world: Node3D, at: Vector3, def: PartDef, from: Vehicle = null, power := 1.0) -> void:
	if not is_instance_valid(world) or not world.is_inside_tree():
		return
	Fx.explosion(world, at, def.blast_radius)
	# Nổ nhỏ thì tiếng nhẹ và đanh hơn, nổ to thì trầm.
	Sfx.play(world, &"boom", at, linear_to_db(clampf(def.blast_radius / 2.6, 0.45, 1.0) * lerpf(0.6, 1.0, power)),
			clampf(1.4 - def.blast_radius * 0.15, 0.9, 1.3))
	var ball := SphereShape3D.new()
	ball.radius = def.blast_radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform.origin = at
	query.collision_mask = Vehicle.LAYER_CAR | Vehicle.LAYER_LOOSE

	# Gom theo vật thể: mỗi xe chỉ bị hất một lần dù có nhiều khối trong vùng nổ.
	var push: Dictionary[RigidBody3D, Vector4] = {}
	var burnt: Dictionary[Block, bool] = {}
	for f in world.get_world_3d().direct_space_state.intersect_shape(query, 128):
		var body := f.collider as RigidBody3D
		if body == null:
			continue
		var spot := body.global_transform * body.center_of_mass
		var block: Block = Block.from_shape(body, f.shape) if body is Vehicle else null
		if block != null:
			if burnt.has(block):
				continue
			burnt[block] = true
			spot = block.middle()
		var near := 1.0 - clampf(at.distance_to(spot) / def.blast_radius, 0.0, 1.0)
		if block != null:
			(body as Vehicle).hurt(block, def.damage * near * power, from)
		var old: Vector4 = push.get(body, Vector4.ZERO)
		push[body] = old + Vector4(spot.x, spot.y, spot.z, 1.0) * maxf(near, 0.05)
	for body in push:
		var sum := push[body]
		var spot := Vector3(sum.x, sum.y, sum.z) / sum.w
		var dir := ((spot - at).normalized() + Vector3.UP * 0.6).normalized()
		var near := 1.0 - clampf(at.distance_to(spot) / def.blast_radius, 0.0, 1.0)
		# Vật nhẹ không nhận trọn xung lực, nếu không thùng gỗ sẽ bay khỏi sân.
		var strength := minf(def.kick * (0.3 + 0.7 * near), body.mass * 9.0) * power
		body.apply_impulse(dir * strength, (spot - body.global_position) * 0.6)
