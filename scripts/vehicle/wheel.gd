class_name Wheel
extends RefCounted

## Bánh xe mô phỏng bằng tia, không phải vật thể riêng nên không cần khớp nối.
##
## Mỗi nhịp, bánh quét một chùm tia trong mặt phẳng bánh, tỏa quanh hướng "xuống đất".
## Vì hướng này lấy theo trọng lực chứ không theo gầm xe, bánh nào thò ra ngoài thì vẫn
## lăn được kể cả khi xe lật ngửa; tia chếch về trước giúp bánh trèo lên vật cản.

const TRAVEL := 0.1      ## hành trình nhún (m)
const SAG := 0.05        ## độ lún khi xe đứng yên (m)
const DAMPING := 0.6     ## 1.0 = hết nảy hoàn toàn
const SIDE_GRIP := 0.3   ## phần vận tốc trượt ngang bị triệt mỗi nhịp
const LIFT := 0.65       ## nâng điểm đặt lực lốp về phía trọng tâm, để cua gấp đỡ lật
const GRAVITY := 9.8
const FAN: Array[float] = [0.0, 0.5, -0.5, 1.05, -1.05]

var block: Block
var hub: Vector3         ## vị trí trục trong hệ của xe
var axle: Vector3        ## hướng trục trong hệ của xe
var radius := 0.4
var grip := 1.0
var steer_gain := 0.0    ## 1 = bẻ lái hết cỡ, âm = bẻ ngược, 0 = đứng yên
var grounded := false

var _ray := PhysicsRayQueryParameters3D.new()
var _drop := TRAVEL
var _drop_dir := Vector3.DOWN
var _angle := 0.0
var _roll := 0.0
var _roll_speed := 0.0


func _init(p_block: Block, car: CollisionObject3D) -> void:
	block = p_block
	radius = block.def.wheel_radius
	grip = block.def.wheel_grip
	hub = block.position
	axle = block.basis.x
	_ray.collision_mask = Vehicle.LAYER_WORLD | Vehicle.LAYER_CAR
	_ray.exclude = [car.get_rid()]


## `share`: phần khối lượng xe bánh này gánh. `pull`: lực kéo (N). `angle`: góc bẻ lái.
func simulate(state: PhysicsDirectBodyState3D, share: float, pull: float, angle: float) -> void:
	grounded = false
	_angle = angle
	_drop = TRAVEL
	var xf := state.transform
	var axis := (xf.basis * axle).rotated(xf.basis.y, angle)
	var down := Vector3.DOWN.slide(axis)
	if down.length_squared() < 0.12:  # bánh nằm úp ngang, không lăn được
		return
	down = down.normalized()
	_drop_dir = xf.basis.transposed() * down
	var at := xf * hub
	# Quay quanh trục này thì đáy bánh luôn đẩy xe về phía đầu xe, dù xe đang lật.
	var ahead := (-xf.basis.z).rotated(xf.basis.y, angle).slide(axis)
	var spin_axis := (-down).cross(ahead).normalized()

	var hits: Array[Dictionary] = []
	var reach := radius + TRAVEL
	var space := state.get_space_state()
	_ray.from = at
	for a in FAN:
		_ray.to = at + down.rotated(axis, a) * reach
		var hit := space.intersect_ray(_ray)
		if hit.is_empty():
			continue
		var normal := (hit.normal as Vector3).slide(axis)
		if normal.length_squared() < 0.04:
			continue
		hit.normal = normal.normalized()
		hit.gap = reach - at.distance_to(hit.position)
		hits.append(hit)
		if a == 0.0:
			_drop = clampf(TRAVEL - hit.gap, 0.0, TRAVEL)
	if hits.is_empty():
		_roll_speed = lerpf(_roll_speed, signf(pull) * 25.0, 0.1)
		return

	# Mặt đất và vật cản trước mặt là hai chỗ tựa khác nhau; các tia còn lại chạm cùng
	# một mặt thì bỏ, nếu không lò xo sẽ bị cộng dồn.
	var first := hits[0]
	for h in hits:
		if h.gap > first.gap:
			first = h
	var second := {}
	for h in hits:
		if h.normal.dot(first.normal) < 0.75 and (second.is_empty() or h.gap > second.gap):
			second = h
	grounded = true
	_press(state, first, share, pull, axis, spin_axis)
	if not second.is_empty():
		_press(state, second, share, pull, axis, spin_axis)


func _press(state: PhysicsDirectBodyState3D, hit: Dictionary, share: float, pull: float,
		axis: Vector3, spin_axis: Vector3) -> void:
	var point: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	var arm := point - state.transform.origin
	var v := state.get_velocity_at_local_position(arm)
	var other := hit.collider as RigidBody3D
	if other != null:
		var com := other.global_transform * other.center_of_mass
		v -= other.linear_velocity + other.angular_velocity.cross(point - com)

	# Lò xo + giảm chấn, tính theo phần khối lượng gánh nên xe mấy bánh cũng nhún như nhau.
	var stiffness := share * GRAVITY / SAG
	var gap: float = hit.gap
	var weight := stiffness * gap * (1.0 + gap / radius)
	weight -= 2.0 * DAMPING * sqrt(stiffness * share) * v.dot(normal)
	weight = clampf(weight, 0.0, share * GRAVITY * 6.0)

	var along := spin_axis.cross(normal)
	var speed := v.dot(along)
	_roll_speed = speed / radius
	var drive := pull
	if is_zero_approx(pull):
		drive = -speed * share * 1.5            # nhả ga thì trôi chậm lại
	elif pull * speed < 0.0:
		drive -= speed * share * 5.0            # ga ngược chiều = phanh
	var side := -v.dot(axis) * share * SIDE_GRIP / state.step
	var tyre := Vector2(drive, side).limit_length(grip * weight)

	var force := along * tyre.x + axis * tyre.y
	var raise := maxf(0.0, (state.center_of_mass + state.transform.origin - point).y) * LIFT
	state.apply_force(normal * weight, arm)
	state.apply_force(force, arm + Vector3.UP * raise)
	if other != null:
		other.apply_force(-(normal * weight + force), point - other.global_position)


## Cập nhật hình bánh xe: nhún, bẻ lái, lăn.
func animate(delta: float) -> void:
	if block.spin == null:
		return
	_roll = fposmod(_roll - _roll_speed * delta * signf(axle.x + 0.001), TAU)
	var to_block := block.basis.transposed()
	var turn := Basis((to_block * Vector3.UP).normalized(), _angle)
	block.spin.basis = turn * Basis(Vector3.RIGHT, _roll)
	block.spin.position = block.spin.position.lerp(to_block * _drop_dir * _drop, 0.5)
