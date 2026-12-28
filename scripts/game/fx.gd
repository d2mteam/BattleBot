class_name Fx
extends RefCounted

## Hiệu ứng hình ảnh: nổ, tia lửa, vệt đạn, chớp nòng, bụi, vỡ khối, khói.
## Gọi thẳng, không cần tạo gì trước: Fx.explosion(world, pos, 3.0)
##
## Mỗi hiệu ứng là MỘT mesh gồm nhiều mảnh, nướng sẵn một lần rồi dùng chung. Shader
## assets/fx/burst.gdshader tự tính đường bay từng mảnh theo "tuổi", nên một hiệu ứng
## chỉ tốn một lệnh vẽ và một lần cập nhật mỗi khung hình.
##
## Muốn đổi màu: sửa RAMPS. Muốn đổi số mảnh, tốc độ, cỡ: sửa các hàm _bake_*().

enum Kind { EXPLOSION, SPARKS, TRACER, MUZZLE, DUST, BREAK }

## Tuổi thọ (giây) của từng loại, theo thứ tự trong Kind.
const LIFE: Array[float] = [1.2, 0.38, 0.06, 0.05, 0.6, 0.95]
## Số lượng tối đa cùng lúc; vượt quá thì bỏ qua hiệu ứng mới. 0 = không giới hạn.
const CAP: Array[int] = [0, 24, 16, 8, 16, 24]
## Bán kính vùng vẽ (m, trước khi nhân cỡ), để không bị cắt mất khi tâm ra ngoài khung hình.
const BOUNDS: Array[float] = [2.6, 2.5, 1.0, 1.0, 1.6, 4.0]

const SHADER: Shader = preload("res://assets/fx/burst.gdshader")
const NO_FLOOR := -10000.0
const ALL := 999.0  # hiện hết các mảnh trong mesh

# Kiểu bay của mảnh, khớp với các hằng số cùng tên trong shader.
enum { BLOB, STREAK, CHUNK, FLASH, RING, BEAM }
# Hàng trong bảng màu.
enum Look { FLASH, FIRE, SMOKE, EMBER, SPARK, PUFF, BLOCK, DARK, RING, BEAM, HEAVY, LIGHT }

## Màu theo tuổi của mảnh: [mốc 0..1, màu, độ tự phát sáng]. Lửa tự sáng, khói bụi ăn nắng.
const RAMPS := {
	Look.FLASH: [[0.0, "ffffff", 1.0], [0.3, "fff3b0", 1.0], [0.65, "ffc933", 1.0], [1.0, "ff8a1f", 1.0]],
	Look.FIRE: [[0.0, "fff6bf", 1.0], [0.2, "ffd23f", 1.0], [0.45, "ff8a1f", 1.0],
			[0.7, "e5401c", 0.9], [0.88, "7d2b2b", 0.4], [1.0, "40303a", 0.0]],
	Look.SMOKE: [[0.0, "ff9a3c", 1.0], [0.14, "c4502a", 0.7], [0.32, "5a4b55", 0.0],
			[1.0, "9a909c", 0.0]],
	Look.EMBER: [[0.0, "fff2a8", 1.0], [0.35, "ffc233", 1.0], [1.0, "f0561d", 1.0]],
	Look.SPARK: [[0.0, "ffffff", 1.0], [0.4, "fff0dc", 1.0], [1.0, "ff9a70", 1.0]],
	Look.PUFF: [[0.0, "f2e8d5", 0.1], [1.0, "d8cab2", 0.0]],
	Look.BLOCK: [[0.0, "ffffff", 0.0], [1.0, "ffffff", 0.0]],
	Look.DARK: [[0.0, "343943", 0.0], [1.0, "343943", 0.0]],
	Look.RING: [[0.0, "fffbe6", 1.0], [1.0, "ffb24a", 1.0]],
	Look.BEAM: [[0.0, "ffffff", 1.0], [1.0, "ffe0c0", 1.0]],
	Look.HEAVY: [[0.0, "ffc04a", 1.0], [0.12, "ee5a20", 0.9], [0.28, "3f343c", 0.0],
			[1.0, "6a606e", 0.0]],
	Look.LIGHT: [[0.0, "cfcad0", 0.0], [1.0, "f2efec", 0.1]],
}

static var _headless := DisplayServer.get_name() == "headless"
static var _live: Array[int] = [0, 0, 0, 0, 0, 0]
static var _meshes: Dictionary[StringName, Mesh] = {}
static var _ball: PackedVector3Array
static var _material: ShaderMaterial


# ------------------------------------------------------------------ gọi từ game
## Nổ. `radius` là bán kính sát thương (2–4 m): vòng sáng trên nền lan tới đúng mức này.
static func explosion(world: Node, pos: Vector3, radius: float) -> void:
	if not _can_spawn(world, Kind.EXPLOSION):
		return
	var shot := _spawn(world, Kind.EXPLOSION, Transform3D(_yaw(), pos), radius)
	shot.set_instance_shader_parameter(&"floor_y", _floor_below(world, pos, radius))
	shot.add_light(Color(1.0, 0.62, 0.28), 9.0, radius * 3.0, 0.4)


## Tia lửa: đạn trúng, cưa nghiến, xe húc nhau. `normal` là hướng bắn ra (0 = lên trên).
static func sparks(world: Node, pos: Vector3, normal: Vector3, amount := 8,
		color := Color(1.0, 0.8, 0.4)) -> void:
	if amount <= 0 or not _can_spawn(world, Kind.SPARKS):
		return
	var shot := _spawn(world, Kind.SPARKS, Transform3D(_facing(normal), pos), _far_scale(world, pos), amount + 1)
	shot.set_instance_shader_parameter(&"tint", color)


## Vệt đạn từ đầu nòng tới chỗ trúng.
static func tracer(world: Node, from: Vector3, to: Vector3,
		color := Color(1.0, 0.85, 0.4)) -> void:
	var path := to - from
	if path.length_squared() < 0.04 or not _can_spawn(world, Kind.TRACER):
		return
	var up := Vector3.UP if absf(path.normalized().y) < 0.98 else Vector3.RIGHT
	var basis := Basis.looking_at(path, up)
	basis.z *= path.length()  # mesh dài đúng 1 m, kéo giãn cho bằng đường đạn
	var shot := _spawn(world, Kind.TRACER, Transform3D(basis, from), _far_scale(world, from.lerp(to, 0.5)))
	shot.set_instance_shader_parameter(&"tint", color)


## Chớp lửa đầu nòng, gắn vào `node` và chĩa theo -Z của nó.
static func muzzle(node: Node3D) -> void:
	if not _can_spawn(node, Kind.MUZZLE):
		return
	var roll := Transform3D(Basis(Vector3.BACK, randf() * TAU), Vector3.ZERO)
	var size := _far_scale(node, node.global_position) * randf_range(0.85, 1.15)
	var shot := _spawn(node, Kind.MUZZLE, roll, size)
	shot.add_light(Color(1.0, 0.75, 0.35), 1.6, 2.5, LIFE[Kind.MUZZLE])


## Bụi bánh xe quay trượt hoặc xe chạm đất. `amount`: 0.3 (nhẹ) tới 2 (mạnh).
static func dust(world: Node, pos: Vector3, amount := 1.0) -> void:
	if amount <= 0.0 or not _can_spawn(world, Kind.DUST):
		return
	_spawn(world, Kind.DUST, Transform3D(_yaw(), pos), clampf(0.6 + 0.4 * amount, 0.6, 1.6),
			clampf(4.0 * amount, 2.0, 8.0))


## Một khối bị phá: vài mảnh cùng màu văng ra, nảy trên nền, kèm cụm bụi nhỏ.
static func block_break(world: Node, pos: Vector3, color: Color) -> void:
	if not _can_spawn(world, Kind.BREAK):
		return
	var shot := _spawn(world, Kind.BREAK, Transform3D(_yaw(), pos), 1.0)
	shot.set_instance_shader_parameter(&"tint", color)
	shot.set_instance_shader_parameter(&"floor_y", _floor_below(world, pos, 4.0))


## Khói liên tục bốc từ `node` (động cơ hỏng; heavy = lõi sắp nổ, có lửa). Người gọi tự
## free node trả về; free `node` thì khói cũng mất theo. Trả về null khi chạy headless.
static func attach_smoke(node: Node3D, heavy: bool) -> Node3D:
	if _headless or not _usable(node):
		return null
	var smoke := _Smoke.new(heavy)
	node.add_child(smoke)
	return smoke


## Số hiệu ứng một lần đang sống (không tính khói liên tục).
static func active_count() -> int:
	var total := 0
	for n in _live:
		total += n
	return total


## Gọi một lần lúc tải trận. Lần chạy đầu tiên trên một máy, GPU phải biên dịch shader và
## khựng cỡ 2 giây; hàm này dồn cú khựng đó vào lúc tải thay vì vào phát nổ đầu tiên.
## Chưa có camera hoặc `world` đang ẩn cũng gọi được: nó tự đợi tới khung được vẽ đầu tiên.
static func warm_up(world: Node) -> void:
	if _headless or not is_instance_valid(world):
		return
	if not world.is_node_ready():
		world.ready.connect(warm_up.bind(world), CONNECT_ONE_SHOT)
		return
	if not _usable(world):
		return
	for key: StringName in [&"explosion", &"sparks", &"tracer", &"muzzle", &"dust", &"break",
			&"smoke_light", &"smoke_heavy"]:
		_mesh(key)
	world.add_child(_WarmUp.new())


# ------------------------------------------------------------------ tạo hiệu ứng
static func _usable(node: Node) -> bool:
	# is_node_ready(): cha còn đang dựng cây thì add_child sẽ báo lỗi, nên bỏ qua luôn.
	return is_instance_valid(node) and node.is_inside_tree() and node.is_node_ready() \
			and not node.is_queued_for_deletion()


static func _can_spawn(parent: Node, kind: Kind) -> bool:
	if _headless or not _usable(parent):
		return false
	return CAP[kind] == 0 or _live[kind] < CAP[kind]


static func _spawn(parent: Node, kind: Kind, at: Transform3D, size: float,
		count := ALL) -> _Shot:
	var shot := _Shot.new()
	shot.kind = kind
	shot.state = Vector4(0.0, size, count, randf() * 10.0)
	shot.mesh = _mesh(StringName(str(Kind.keys()[kind]).to_lower()))
	shot.top_level = kind != Kind.MUZZLE  # chớp nòng bám theo súng, còn lại đứng yên
	shot.transform = at
	shot.custom_aabb = AABB(Vector3.ONE * -BOUNDS[kind] * size, Vector3.ONE * 2.0 * BOUNDS[kind] * size)
	shot.set_instance_shader_parameter(&"fx", shot.state)
	_live[kind] += 1
	parent.add_child(shot)
	return shot


## Hiệu ứng nhỏ được phóng to dần khi camera ở xa hơn 9 m, để đứng xa 20 m vẫn thấy.
static func _far_scale(node: Node, pos: Vector3) -> float:
	var cam := node.get_viewport().get_camera_3d()
	return clampf(cam.global_position.distance_to(pos) / 9.0, 1.0, 2.0) if cam else 1.0


static func _yaw() -> Basis:
	return Basis(Vector3.UP, randf() * TAU)


## Hệ trục có +Y trùng `normal`, xoay ngẫu nhiên quanh nó.
static func _facing(normal: Vector3) -> Basis:
	var y := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.UP).normalized()
	return Basis(x, y, x.cross(y)).rotated(y, randf() * TAU)


## Độ cao mặt nền ngay dưới `pos`; bỏ qua xe và mảnh vỡ. Không có nền thì trả về NO_FLOOR.
static func _floor_below(world: Node, pos: Vector3, depth: float) -> float:
	var space := world.get_viewport().find_world_3d().direct_space_state
	if space == null:
		return NO_FLOOR
	var ray := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.5, pos + Vector3.DOWN * depth)
	for i in 6:
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			break
		if hit.collider is RigidBody3D or hit.collider is CharacterBody3D:
			ray.exclude = ray.exclude + [hit.rid]
			continue
		return hit.position.y
	return NO_FLOOR


# Một hiệu ứng đang diễn ra; tự xóa khi hết tuổi.
class _Shot extends MeshInstance3D:
	const MAX_STEP := 0.1  # khung bị khựng cũng không làm hiệu ứng nhảy cóc quá xa
	const MIN_SPEED := 0.1  # Engine.time_scale = 0 thì vẫn nhích dần để còn tự xóa

	var kind := Kind.EXPLOSION
	var state := Vector4.ZERO  # tuổi, cỡ, số mảnh, hạt giống: xem `fx` trong shader
	var _lamp: OmniLight3D
	var _lamp_energy := 0.0
	var _lamp_life := 1.0
	var _clock := 0

	func _init() -> void:
		# Hiệu ứng chỉ dài chừng một giây: cứ chạy nốt khi game tạm dừng, để không có quả
		# cầu lửa đứng im che màn hình.
		process_mode = Node.PROCESS_MODE_ALWAYS
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	func add_light(color: Color, energy: float, reach: float, life: float) -> void:
		_lamp = OmniLight3D.new()
		_lamp.light_color = color
		_lamp.light_energy = energy
		_lamp.light_specular = 0.2
		_lamp.omni_range = reach
		_lamp.position.y = 0.12 * reach
		_lamp_energy = energy
		_lamp_life = life
		add_child(_lamp)

	func _process(delta: float) -> void:
		var now := Time.get_ticks_usec()
		if _clock > 0:  # khung đầu tiên luôn được vẽ ở tuổi 0
			var real := minf((now - _clock) * 1e-6, MAX_STEP)
			state.x += clampf(delta, real * MIN_SPEED, MAX_STEP)
		_clock = now
		if state.x >= Fx.LIFE[kind]:
			queue_free()
			return
		set_instance_shader_parameter(&"fx", state)
		if _lamp:
			var fade := maxf(1.0 - state.x / _lamp_life, 0.0)
			_lamp.light_energy = _lamp_energy * fade * fade
			_lamp.visible = fade > 0.0

	func _exit_tree() -> void:
		# `world` bị gỡ khỏi cây (đổi màn): ngoài cây không có _process nên phải xóa ngay.
		if not is_queued_for_deletion():
			queue_free()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			Fx._live[kind] -= 1


# Khói liên tục: vài cụm dùng xoay vòng. Mỗi cụm ghi lại chỗ nó sinh ra (tọa độ thế giới)
# nên xe chạy thì khói kéo thành vệt phía sau.
class _Smoke extends MultiMeshInstance3D:
	const PUFFS := 10
	var _every := 0.15
	var _next := 0
	var _clock := 0.0

	func _init(heavy: bool) -> void:
		_every = 0.12 if heavy else 0.16
		top_level = true
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_custom_data = true
		multimesh.mesh = Fx._mesh(&"smoke_heavy" if heavy else &"smoke_light")
		multimesh.instance_count = PUFFS
		multimesh.visible_instance_count = 0

	func _process(delta: float) -> void:
		_clock += minf(delta, 0.1)
		while _clock >= _next * _every:
			_puff(_next)
			_next += 1
			if _next == PUFFS:
				_next = 0
				_clock -= PUFFS * _every
		set_instance_shader_parameter(&"fx", Vector4(_clock, 1.0, Fx.ALL, 0.0))

	func _puff(i: int) -> void:
		var at := (get_parent() as Node3D).get_global_transform_interpolated().origin
		multimesh.set_instance_transform(i, Transform3D(Fx._yaw(), at))
		multimesh.set_instance_custom_data(i, Color(i * _every, PUFFS * _every, randf() * 10.0))
		multimesh.visible_instance_count = maxi(multimesh.visible_instance_count, i + 1)
		custom_aabb = AABB(at - Vector3(8, 2, 8), Vector3(16, 8, 16))


# Vẽ thử ở cỡ 0 (người chơi không thấy gì) cho GPU biên dịch shader, rồi tự xóa.
class _WarmUp extends Node3D:
	var _drawn := 0

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		var one := MeshInstance3D.new()
		one.mesh = Fx._mesh(&"sparks")
		var many := MultiMeshInstance3D.new()  # khói dùng MultiMesh: một biến thể shader khác
		many.multimesh = MultiMesh.new()
		many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		many.multimesh.use_custom_data = true
		many.multimesh.mesh = Fx._mesh(&"smoke_light")
		many.multimesh.instance_count = 1
		for g: GeometryInstance3D in [one, many]:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			g.custom_aabb = AABB(Vector3.ONE * -1e4, Vector3.ONE * 2e4)  # camera nhìn đâu cũng vẽ
			g.set_instance_shader_parameter(&"fx", Vector4.ZERO)
			add_child(g)
		var lamp := OmniLight3D.new()  # có đèn điểm trong cảnh cũng sinh thêm biến thể
		lamp.light_energy = 0.0
		add_child(lamp)

	func _process(_delta: float) -> void:
		if is_visible_in_tree() and get_viewport().get_camera_3d():
			_drawn += 1
		if _drawn > 5:
			queue_free()


# ------------------------------------------------------------------ công thức từng hiệu ứng
static func _mesh(key: StringName) -> Mesh:
	if not _meshes.has(key):
		var bake := _Baker.new()
		match key:
			&"explosion": _bake_explosion(bake)
			&"sparks": _bake_sparks(bake)
			&"tracer": _bake_tracer(bake)
			&"muzzle": _bake_muzzle(bake)
			&"dust": _bake_dust(bake)
			&"break": _bake_break(bake)
			&"smoke_light": _bake_smoke_light(bake)
			&"smoke_heavy": _bake_smoke_heavy(bake)
		_meshes[key] = bake.finish(_get_material())
	return _meshes[key]


## Kích thước tính theo bán kính nổ = 1; lúc gọi mới nhân lên.
static func _bake_explosion(b: _Baker) -> void:
	b.add(_star(), FLASH, Look.FLASH, {size = 1.0, life = 0.1, tip = 0.5})
	b.add(_ring(40), RING, Look.RING, {at = Vector3(0.2, 1.0, 0.0), life = 0.42})
	# Quả cầu lửa bung nhanh rồi co hết trước 0.6 s để lộ xe bên trong. Cục to nằm gần tâm,
	# cục nhỏ văng xa: viền lồi lõm như súp lơ thay vì tròn vo.
	b.add(_ico(), BLOB, Look.FIRE, {size = 0.34, vel = Vector3(0, 1.0, 0), drag = 3.0, life = 0.4, extra = 0.25})
	for i in 14:
		var far := fposmod(i * 0.382, 1.0)
		b.add(_cloud(), BLOB, Look.FIRE, {size = lerpf(0.33, 0.17, far), index = i + 1,
				vel = _spread(i, -0.15, 0.95) * lerpf(3.0, 5.6, far), drag = 7.0, spin = 1.5, gravity = -1.0,
				birth = 0.02 * far, life = lerpf(0.5, 0.36, far), extra = 0.25})
	# Khói: ít cụm, bị hất lên trên đầu xe cho đỡ che trận đấu.
	for i in 7:
		b.add(_cloud(), BLOB, Look.SMOKE, {size = b.rng.randf_range(0.13, 0.22), index = i + 20,
				vel = _spread(i, 0.35, 0.95) * b.rng.randf_range(2.6, 4.2), drag = 4.0, spin = 1.0,
				gravity = -2.6, birth = b.rng.randf_range(0.1, 0.18), life = b.rng.randf_range(0.65, 0.95), extra = 0.1})
	for i in 14:
		b.add(_dart(), STREAK, Look.EMBER, {size = Vector3(0.075, 0.075, 0.42), index = i + 40,
				vel = _spread(i, 0.0, 0.95) * b.rng.randf_range(3.6, 5.6), drag = 1.8, gravity = 9.0,
				birth = 0.03, life = b.rng.randf_range(0.4, 0.75)})


static func _bake_sparks(b: _Baker) -> void:
	b.add(_star(), FLASH, Look.FLASH, {size = 0.24, life = 0.07, tip = 0.5})
	for i in 16:
		b.add(_dart(), STREAK, Look.SPARK, {size = Vector3(0.075, 0.075, 0.4), index = i + 1, tint = 1.0,
				vel = _spread(i, 0.45, 0.98) * b.rng.randf_range(3.5, 7.5), drag = 3.0, gravity = 11.0,
				life = b.rng.randf_range(0.22, 0.38)})


static func _bake_tracer(b: _Baker) -> void:
	b.add(_beam(), BEAM, Look.BEAM, {size = Vector3(0.075, 0.075, 1.0), tint = 1.0, life = 0.06})


static func _bake_muzzle(b: _Baker) -> void:
	b.add(_spike(Vector3.FORWARD, 0.72, 0.13), FLASH, Look.FLASH, {life = 0.05, tip = 1.1})
	for i in 5:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, 0.95).rotated(Vector3.BACK, TAU * i / 5.0)
		b.add(_spike(dir, 0.36, 0.08), FLASH, Look.FLASH, {life = 0.05, tip = 2.4})


static func _bake_dust(b: _Baker) -> void:
	for i in 8:
		var dir := _spread(i, 0.05, 0.6)
		b.add(_ico(), BLOB, Look.PUFF, {size = b.rng.randf_range(0.1, 0.18), index = i, at = dir * 0.05,
				vel = dir * b.rng.randf_range(1.6, 3.0), drag = 5.0, gravity = -1.2,
				birth = 0.012 * i, life = b.rng.randf_range(0.36, 0.5), extra = 0.2})


static func _bake_break(b: _Baker) -> void:
	b.add(_star(), FLASH, Look.FLASH, {size = 0.6, life = 0.07, tip = 0.5})
	for i in 8:
		var dir := _spread(i, 0.0, 0.9)
		var edge := b.rng.randf_range(0.13, 0.23)
		var dark := i % 4 == 3
		b.add(_box(), CHUNK, Look.DARK if dark else Look.BLOCK, {size = Vector3(edge, edge * 0.7, edge * 1.1),
				index = i, tint = 0.0 if dark else 1.0, at = dir * 0.12,
				vel = Vector3(dir.x * 2.8, 1.8 + dir.y * 3.0, dir.z * 2.8), gravity = 13.0,
				spin = b.rng.randf_range(7.0, 14.0), life = b.rng.randf_range(0.75, 0.95)})
	for i in 5:
		b.add(_ico(), BLOB, Look.PUFF, {size = b.rng.randf_range(0.17, 0.26), index = i + 20,
				vel = _spread(i, -0.2, 0.7) * b.rng.randf_range(2.0, 3.2), drag = 6.0,
				life = b.rng.randf_range(0.28, 0.42), extra = 0.2})


static func _bake_smoke_light(b: _Baker) -> void:
	b.add(_cloud(), BLOB, Look.LIGHT, {size = 0.15, vel = Vector3(0.25, 1.3, 0.0), drag = 0.8, spin = 1.0,
			life = 1.4, extra = 0.1})


static func _bake_smoke_heavy(b: _Baker) -> void:
	b.add(_cloud(), BLOB, Look.HEAVY, {size = 0.23, vel = Vector3(0.35, 1.9, 0.0), drag = 0.7, spin = 1.2,
			birth = 0.06, life = 1.1, extra = 0.06})
	b.add(_cloud(), BLOB, Look.FIRE, {size = 0.2, index = 1, vel = Vector3(-0.7, 1.3, 0.3), drag = 2.0,
			life = 0.42, extra = 0.25})


# ------------------------------------------------------------------ hình khối và vật liệu
## Hướng thứ i, rải đều quanh trục Y; lấy bao nhiêu hướng đầu tiên cũng vẫn đều.
static func _spread(i: int, low: float, high: float) -> Vector3:
	var y := lerpf(low, high, fposmod(i * 0.618 + 0.35, 1.0))
	var r := sqrt(1.0 - y * y)
	return Vector3(cos(i * 2.4) * r, y, sin(i * 2.4) * r)


## Thêm một tam giác có mặt ngoài quay lưng lại `inside`.
static func _face(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3,
		inside := Vector3.ZERO) -> void:
	if (b - a).cross(c - a).dot(a - inside) > 0.0:  # Godot vẽ mặt có chiều kim đồng hồ
		out.append_array([a, c, b])
	else:
		out.append_array([a, b, c])


static func _ico_faces() -> Array[PackedVector3Array]:
	var g := (1.0 + sqrt(5.0)) / 2.0
	var p: Array[Vector3] = []
	for s: Vector2 in [Vector2(1, g), Vector2(-1, g), Vector2(1, -g), Vector2(-1, -g)]:
		p.append_array([Vector3(s.x, s.y, 0), Vector3(0, s.x, s.y), Vector3(s.y, 0, s.x)])
	var faces: Array[PackedVector3Array] = []
	for i in 12:  # ba đỉnh kề nhau từng đôi (cách nhau đúng 2) là một mặt
		for j in range(i + 1, 12):
			for k in range(j + 1, 12):
				if maxf(p[i].distance_to(p[j]), maxf(p[j].distance_to(p[k]), p[k].distance_to(p[i]))) < 2.1:
					faces.append([p[i].normalized(), p[j].normalized(), p[k].normalized()])
	return faces


## Khối tròn 80 mặt.
static func _ico() -> PackedVector3Array:
	if not _ball.is_empty():
		return _ball
	var out := PackedVector3Array()
	for f in _ico_faces():
		var ab := (f[0] + f[1]).normalized()
		var bc := (f[1] + f[2]).normalized()
		var ca := (f[2] + f[0]).normalized()
		_face(out, f[0], ab, ca)
		_face(out, ab, f[1], bc)
		_face(out, ca, bc, f[2])
		_face(out, ab, bc, ca)
	_ball = out
	return out


## Cụm mây nhỏ: ba khối tròn dính nhau. Bay lẻ loi vẫn ra khói chứ không giống quả bóng.
static func _cloud() -> PackedVector3Array:
	var out := PackedVector3Array()
	for ball: Vector4 in [Vector4(0, 0, 0, 0.8), Vector4(0.62, 0.2, 0.18, 0.55), Vector4(-0.42, 0.32, -0.45, 0.5)]:
		for v in _ico():
			out.append(v * ball.w + Vector3(ball.x, ball.y, ball.z))
	return out


## Ngôi sao 20 gai cho tia chớp.
static func _star() -> PackedVector3Array:
	var out := PackedVector3Array()
	for f in _ico_faces():
		var tip := (f[0] + f[1] + f[2]).normalized()
		for i in 3:
			_face(out, f[i] * 0.45, f[(i + 1) % 3] * 0.45, tip)
	return out


static func _box() -> PackedVector3Array:
	var out := PackedVector3Array()
	for axis in 3:
		for side: float in [-0.5, 0.5]:
			var q: Array[Vector3] = []
			for c: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
				var v := Vector3.ZERO
				v[axis] = side
				v[(axis + 1) % 3] = c.x
				v[(axis + 2) % 3] = c.y
				q.append(v)
			_face(out, q[0], q[1], q[2])
			_face(out, q[0], q[2], q[3])
	return out


## Hai hình chóp bốn cạnh úp đáy vào nhau: đuôi ở `tail`, mũi ở `tip`, chỗ phình ở `belly`.
static func _spindle(tail: Vector3, tip: Vector3, belly: float, radius: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var axis := (tip - tail).normalized()
	var x := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized() * radius
	var y := axis.cross(x)
	var mid := tail.lerp(tip, belly)
	var rim: Array[Vector3] = [mid + x, mid + y, mid - x, mid - y]
	for i in 4:
		_face(out, rim[i], rim[(i + 1) % 4], tip, mid)
		_face(out, rim[i], rim[(i + 1) % 4], tail, mid)
	return out


static func _spike(dir: Vector3, length: float, radius: float) -> PackedVector3Array:
	return _spindle(Vector3.ZERO, dir * length, 0.35, radius)


static func _dart() -> PackedVector3Array:
	return _spindle(Vector3(0, 0, -0.7), Vector3(0, 0, 0.3), 0.75, 0.5)


static func _beam() -> PackedVector3Array:
	return _spindle(Vector3.ZERO, Vector3(0, 0, 1), 0.8, 0.5)


## Vòng tròn có gờ: y = -1 mép trong, 0 đỉnh gờ, 1 mép ngoài; shader đặt nó xuống nền.
static func _ring(sides: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in sides:
		var a := Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
		var b := Vector3(cos(TAU * (i + 1) / sides), 0, sin(TAU * (i + 1) / sides))
		for y: float in [-1.0, 0.0]:
			var lo := Vector3.UP * y
			var hi := Vector3.UP * (y + 1.0)
			out.append_array([a + lo, a + hi, b + hi, a + lo, b + hi, b + lo])
	return out


static func _get_material() -> ShaderMaterial:
	if _material == null:
		var img := Image.create_empty(64, Look.size(), false, Image.FORMAT_RGBA8)
		for row: int in RAMPS:
			var g := Gradient.new()
			g.offsets = RAMPS[row].map(func(stop: Array) -> float: return stop[0])
			g.colors = RAMPS[row].map(func(stop: Array) -> Color: return Color(Color(str(stop[1])), stop[2]))
			for x in 64:
				img.set_pixel(x, row, g.sample(x / 63.0))
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.set_shader_parameter(&"ramp", ImageTexture.create_from_image(img))
		_material.set_shader_parameter(&"ramp_rows", float(Look.size()))
	return _material


# Gom nhiều mảnh vào một mesh; ghi lý lịch của mảnh vào từng đỉnh cho shader đọc.
class _Baker:
	var rng := RandomNumberGenerator.new()
	var _verts := PackedVector3Array()
	var _normals := PackedVector3Array()
	var _uv := PackedVector2Array()
	var _uv2 := PackedVector2Array()
	var _c0 := PackedFloat32Array()
	var _c1 := PackedFloat32Array()
	var _c2 := PackedFloat32Array()

	func _init() -> void:
		rng.seed = 11  # lần chạy nào cũng ra cùng một mesh

	## `o`: size, at (chỗ sinh), vel, drag, gravity, birth, life, spin, index, tint (0..1),
	## tip (mũi gai nguội hơn gốc), extra (mép cục khói lửa nguội hơn tâm).
	func add(tris: PackedVector3Array, kind: int, look: int, o: Dictionary) -> void:
		var size: Vector3 = o.size if o.get("size") is Vector3 else Vector3.ONE * float(o.get("size", 1.0))
		var at: Vector3 = o.get("at", Vector3.ZERO)
		var vel: Vector3 = o.get("vel", Vector3.ZERO)
		var a := PackedFloat32Array([vel.x, vel.y, vel.z, o.get("drag", 0.0)])
		var b := PackedFloat32Array([at.x, at.y, at.z, o.get("gravity", 0.0)])
		var c := PackedFloat32Array([o.get("birth", 0.0), o.life, o.get("spin", 0.0), kind])
		var tip: float = o.get("tip", 0.0)
		for i in range(0, tris.size(), 3):
			var n := (tris[i + 2] - tris[i]).cross(tris[i + 1] - tris[i]).normalized()
			for v in tris.slice(i, i + 3):
				_verts.append(v * size)
				_normals.append(n)
				_uv.append(Vector2(o.get("index", 0), look))
				_uv2.append(Vector2(o.get("tint", 0.0), o.get("extra", 0.0) + tip * v.length()))
				_c0.append_array(a)
				_c1.append_array(b)
				_c2.append_array(c)

	func finish(material: Material) -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _verts
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_TEX_UV] = _uv
		arrays[Mesh.ARRAY_TEX_UV2] = _uv2
		arrays[Mesh.ARRAY_CUSTOM0] = _c0
		arrays[Mesh.ARRAY_CUSTOM1] = _c1
		arrays[Mesh.ARRAY_CUSTOM2] = _c2
		var rgba := Mesh.ARRAY_CUSTOM_RGBA_FLOAT
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
				(rgba << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (rgba << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
				| (rgba << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT))
		mesh.surface_set_material(0, material)
		return mesh
