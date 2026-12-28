class_name Vehicle
extends RigidBody3D

## Cả chiếc xe là MỘT vật thể vật lý; mỗi linh kiện góp hình va chạm và khối lượng.
## Khối hết máu thì bị gỡ ra, phần nào không còn nối về lõi thì rụng thành mảnh vỡ.

signal core_lost(car: Vehicle)
signal block_lost(car: Vehicle, block: Block)
signal fired(recoil: float)
signal wounded(amount: float, at: Vector3)

const LAYER_WORLD := 1
const LAYER_CAR := 2
const LAYER_LOOSE := 4

const STEER_SLOW := 0.62       ## góc bẻ lái khi chậm / khi nhanh (rad)
const STEER_FAST := 0.2
const YAW_RATE := 2.3          ## tốc độ quay thân xe tối đa mà trợ lực lái nhắm tới (rad/s)
const TURN_ACCEL := 13.0       ## gia tốc ngang khi cua (m/s²); cao hơn sức bám của lốp thì xe văng đuôi
const RAM_FROM := 220.0        ## xung lực (N·s) bắt đầu gây sát thương khi húc
const RAM_SCALE := 0.09
const RAM_MAX := 65.0
const SPIKE_DPS := 90.0
const FLIP_WAIT := 4.0
const JAM_REST := 1.3          ## chập điện xong thì miễn nhiễm chừng này giây
const MAX_FLAMES := 6          ## số khối cháy có vẽ lửa cùng lúc
const MAX_PIPES := 4
const COMPACT := 2.4           ## bán kính (m) của xe cỡ thường
const OVERHEAT := 45.0         ## máu lõi mất mỗi giây khi xe hết vũ khí và chỉ còn dưới 2 bánh

var team := 0
var color := Color.WHITE
var trim := Color.WHITE
var title := ""
var blocks: Dictionary[int, Block] = {}
var core: Block
var wheels: Array[Wheel] = []
var weapons: Array[Weapon] = []
var driver: Driver
var target: Vehicle
var dead := false
## Xe hết khả năng đánh thì lõi tự cháy, để trận không kéo dài với hai xe nằm im.
var can_overheat := false

# Lệnh lái, do driver ghi mỗi nhịp vật lý.
var throttle := 0.0            ## -1..1
var steer := 0.0               ## -1 trái .. 1 phải
var trigger := false
var blind_fire := false        ## bắn cả khi súng chưa khóa được mục tiêu
var throw_bomb := false
var aim_point := Vector3.ZERO
var has_aim := false

# Số liệu cho AI và giao diện.
var speed := 0.0
var touching := 0              ## số bánh đang chạm đất
var total_blocks := 0
var bulk := 0.0                ## xe to hơn cỡ thường bao nhiêu mét, tính từ lõi ra
var damage_dealt := 0.0

var _net: Dictionary[int, PackedInt32Array] = {}
var _force := 0.0
var _power := 0.0
var _tank := false             ## không có bánh lái: rẽ bằng chênh lực hai bên
var _bearing := 1.0
var _yaw_inertia := 1.0
var _hits: Array[Dictionary] = []
var _ram_wait: Dictionary[int, float] = {}
var _flip_time := 0.0
var _bomb_wait := 0.0
var _core_smoke: Node3D
var _fires: Dictionary[int, Dictionary] = {}   ## số hiệu khối đang cháy -> thông tin lửa
var _jam := 0.0
var _jam_wait := 0.0
var _pipes: Array[GPUParticles3D] = []


static func create(bp: Blueprint, p_team: int, p_color: Color) -> Vehicle:
	var car := Vehicle.new()
	car.name = "Car%d" % p_team
	car.team = p_team
	car.color = p_color
	car.trim = bp.trim
	car.title = bp.title
	car.collision_layer = LAYER_CAR
	car.collision_mask = LAYER_WORLD | LAYER_CAR | LAYER_LOOSE
	car.can_sleep = false
	car.contact_monitor = true
	car.max_contacts_reported = 24
	car.angular_damp = 0.8
	car.linear_damp = 0.0
	car.physics_material_override = PhysicsMaterial.new()
	car.physics_material_override.friction = 0.35
	car._net = bp.links()
	for p: Blueprint.Placed in bp.parts.values():
		car.bulk = maxf(car.bulk, Vector2(p.center.x, p.center.z).length() - COMPACT)
		var b := Block.create(p, car, p_color, bp.trim)
		car.blocks[p.uid] = b
		if p.def.kind == PartDef.Kind.CORE:
			car.core = b
		elif p.def.kind == PartDef.Kind.WHEEL:
			car.wheels.append(Wheel.new(b, car))
		elif p.def.kind == PartDef.Kind.ENGINE and b.smoke != null and car._pipes.size() < MAX_PIPES:
			var pipe := FxGlow.exhaust(b.smoke, bp.trim)
			if pipe != null:
				car._pipes.append(pipe)
		var weapon := Weapon.create(car, b)
		if weapon != null:
			car.weapons.append(weapon)
	car.total_blocks = car.blocks.size()
	car._drop_loose()
	car._refresh()
	car._bearing = maxf(1.0, car.wheels.size())
	return car


## Đặt xe lên mặt đất (y = 0) tại điểm xuất phát.
func place_at(spawn: Transform3D) -> void:
	var low := 0.0
	for b: Block in blocks.values():
		low = minf(low, b.placed.center.y - b.placed.size.y * 0.5)
	for w in wheels:
		low = minf(low, w.hub.y - w.radius - Wheel.TRAVEL + Wheel.SAG)
	global_transform = spawn.translated(Vector3.UP * (0.02 - low))
	reset_physics_interpolation()


## Trọng tâm trong không gian thế giới.
func middle() -> Vector3:
	return global_transform * center_of_mass


func core_ratio() -> float:
	return 0.0 if dead else clampf(core.hp / core.def.hp, 0.0, 1.0)


func body_ratio() -> float:
	return float(blocks.size()) / maxi(total_blocks, 1)


func count(kind: PartDef.Kind) -> int:
	var n := 0
	for b: Block in blocks.values():
		if b.def.kind == kind:
			n += 1
	return n


## Số món bắn từ xa còn lại.
func shooters() -> int:
	var n := 0
	for b: Block in blocks.values():
		n += 1 if b.def.shoots() else 0
	return n


## Số vũ khí phải áp sát mới dùng được, và số vũ khí tầm gần.
func brawlers() -> int:
	var n := 0
	for b: Block in blocks.values():
		n += 1 if b.def.brawls() else 0
	return n


func short_arms() -> int:
	var n := 0
	for b: Block in blocks.values():
		n += 1 if b.def.short_range() else 0
	return n


func aim_at_target() -> void:
	has_aim = target != null and not target.dead
	if has_aim:
		aim_point = target.core.middle()


# ------------------------------------------------------------------ sát thương
## Ghi nhận sát thương; khối chỉ thật sự vỡ ở đầu nhịp sau, để không đổi hình xe
## giữa lúc bộ máy vật lý đang duyệt qua nó.
func hurt(block: Block, amount: float, from: Vehicle = null, quiet := false) -> void:
	if dead or block == null or not block.alive or amount <= 0.0:
		return
	_hits.append({"block": block, "amount": amount, "from": from, "quiet": quiet})


## Làm một khối bốc cháy; đang cháy sẵn thì cháy lâu thêm.
func ignite(block: Block, seconds: float, dps: float, from: Vehicle) -> void:
	if dead or block == null or not block.alive:
		return
	var uid := block.placed.uid
	if not _fires.has(uid):
		_fires[uid] = {"look": Fx.attach_smoke(block, true) if _fires.size() < MAX_FLAMES else null}
	_fires[uid].merge({"left": seconds, "dps": dps, "from": from}, true)


## Chập điện: đứng máy và ngưng bắn trong chốc lát.
func jam(seconds: float) -> void:
	if _jam_wait <= 0.0:
		_jam = seconds
		_jam_wait = seconds + JAM_REST


func _burn(delta: float) -> void:
	for uid: int in _fires.keys():
		var fire := _fires[uid]
		fire.left -= delta
		if blocks.has(uid) and fire.left > 0.0:
			hurt(blocks[uid], fire.dps * delta, fire.from if is_instance_valid(fire.from) else null, true)
			continue
		if is_instance_valid(fire.look):
			fire.look.queue_free()
		_fires.erase(uid)


## Tháo một khối ra khỏi xe mà không phá nó (bom được ném đi).
func release(block: Block) -> void:
	blocks.erase(block.placed.uid)
	block.vanish()
	_drop_loose()
	_refresh()


func _physics_process(delta: float) -> void:
	if dead:
		return
	if driver != null:
		driver.think(self, delta)
	_jam_wait -= delta
	if _jam > 0.0:
		_jam -= delta
		throttle = 0.0
		trigger = false
	_burn(delta)
	for pipe in _pipes:
		if is_instance_valid(pipe):
			pipe.emitting = throttle > 0.2
	_bomb_wait -= delta
	_purr()
	for w in weapons.duplicate():
		w.tick(delta)
	for w in wheels:
		w.animate(delta)
	for uid in _ram_wait.keys():
		_ram_wait[uid] -= delta
		if _ram_wait[uid] <= 0.0:
			_ram_wait.erase(uid)
	if can_overheat and wheels.size() < 2 and weapons.is_empty():
		hurt(core, OVERHEAT * delta)
	_flush_hits()
	if not dead:
		_unflip(delta)
		if global_position.y < -8.0:
			_blow_up()


## Tiếng máy: đạp ga thì to, chạy nhanh thì rú cao. Xe nặng kêu trầm hơn xe nhẹ.
func _purr() -> void:
	var gas := absf(throttle)
	var pace := clampf(absf(speed) / 14.0, 0.0, 1.0)
	var body := clampf(remap(mass, 150.0, 900.0, 1.15, 0.8), 0.7, 1.2)
	Sfx.hold(core, &"engine", 0.4 + 0.45 * gas + 0.15 * pace, body * (0.7 + 0.3 * gas + 0.85 * pace))


## Bom ném lần lượt từng quả.
func take_bomb_turn() -> bool:
	if not throw_bomb or _bomb_wait > 0.0:
		return false
	_bomb_wait = 0.7
	return true


func _flush_hits() -> void:
	if _hits.is_empty():
		return
	var queue := _hits
	_hits = []
	var broken: Array[Block] = []
	var total := 0.0
	var worst := {}
	for h in queue:
		var b: Block = h.block
		if not b.alive or b.hp <= 0.0:
			continue
		if h.from != null and h.from != self:
			h.from.damage_dealt += minf(h.amount, b.hp)
		total += minf(h.amount, b.hp)
		if worst.is_empty() or h.amount > worst.amount:
			worst = h
		b.hp -= h.amount
		if not h.quiet:
			b.show_hit()
		if b.hp <= 0.0:
			broken.append(b)
	if total > 0.0:
		wounded.emit(total, (worst.block as Block).middle())
	if core.hp <= 0.0:
		_blow_up()
		return
	if core.wear() > 0.6 and _core_smoke == null:
		_core_smoke = Fx.attach_smoke(core, true)
	if broken.is_empty():
		return
	for b in broken:
		blocks.erase(b.placed.uid)
		Fx.block_break(get_parent(), b.middle(), color)
		Sfx.play(get_parent(), &"break", b.middle())
		if b.def.kind == PartDef.Kind.BOMB:
			Explosion.boom.call_deferred(get_parent(), b.middle(), b.def, null, Explosion.COOK_OFF)
		block_lost.emit(self, b)
		b.vanish()
	_drop_loose()
	_refresh()


## Các cụm không còn nối về lõi rơi ra thành mảnh vỡ.
func _drop_loose() -> void:
	var held := Blueprint.reach(_net, core.placed.uid, blocks)
	while held.size() < blocks.size():
		var start := -1
		for uid in blocks:
			if not held.has(uid):
				start = uid
				break
		var lump: Array[Block] = []
		for uid in Blueprint.reach(_net, start, blocks):
			lump.append(blocks[uid])
		for b in lump:
			blocks.erase(b.placed.uid)
			block_lost.emit(self, b)
		if is_inside_tree():
			Debris.spawn(self, lump)
		else:
			for b in lump:
				b.vanish()


## Tính lại mọi thứ phụ thuộc vào việc xe còn những khối nào.
func _refresh() -> void:
	var list: Array[Blueprint.Placed] = []
	_force = 0.0
	_power = 0.0
	for b: Block in blocks.values():
		list.append(b.placed)
		_force += b.def.drive_force
		_power += b.def.drive_power
	var props := Blueprint.mass_props(list)
	mass = props.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = props.com
	inertia = props.inertia
	_yaw_inertia = props.inertia.y

	wheels = wheels.filter(func(w: Wheel) -> bool: return blocks.has(w.block.placed.uid))
	weapons = weapons.filter(func(w: Weapon) -> bool: return blocks.has(w.block.placed.uid))
	var steering := 0
	for w in wheels:
		var ahead := center_of_mass.z - w.hub.z
		w.steer_gain = 1.0 if ahead > 0.2 else (-0.35 if ahead < -0.2 else 0.0)
		steering += 1 if w.steer_gain > 0.0 else 0
	_tank = steering == 0 or steering == wheels.size()


func _blow_up() -> void:
	dead = true
	trigger = false
	throttle = 0.0
	if _core_smoke != null:
		_core_smoke.queue_free()
	var center := core.middle()
	var drift := linear_velocity
	Fx.explosion(get_parent(), center, 3.6)
	Sfx.play(get_parent(), &"core_boom", center)
	for b: Block in blocks.values():
		if b == core:
			b.vanish()
			continue
		var out := (b.middle() - center).normalized() + Vector3.UP * 0.7
		var piece := Debris.spawn(self, [b] as Array[Block])
		piece.linear_velocity = drift * 0.5 + out * randf_range(3.0, 7.0)
		piece.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	blocks.clear()
	_fires.clear()
	wheels.clear()
	weapons.clear()
	collision_layer = 0
	collision_mask = 0
	freeze = true
	core_lost.emit(self)


# ------------------------------------------------------------------ vật lý
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if dead:
		return
	_drive(state)
	_read_contacts(state)


func _drive(state: PhysicsDirectBodyState3D) -> void:
	touching = 0
	for w in wheels:
		touching += 1 if w.grounded else 0
	var nose := -state.transform.basis.z
	speed = state.linear_velocity.dot(nose)
	if wheels.is_empty():
		return
	# Số bánh thật sự đang gánh xe. Xe gắn bánh cả trên lẫn dưới chỉ dùng một nửa.
	var n := float(wheels.size())
	_bearing = lerpf(_bearing, clampf(touching, maxf(1.0, n * 0.5), n), 0.25)
	var share := mass / _bearing
	var full := Drivetrain.pull(absf(speed), _force, _power)
	var pull := throttle * full / maxf(1.0, touching)
	var upright := signf(state.transform.basis.y.y + 0.001)
	var lock := lerpf(STEER_SLOW, STEER_FAST, clampf(absf(speed) / 12.0, 0.0, 1.0))
	for w in wheels:
		var angle := 0.0
		var p := pull
		if _tank:
			p -= steer * upright * signf(w.hub.x) * full * 0.6 / maxf(1.0, touching)
		else:
			angle = -steer * upright * lock * w.steer_gain
		w.simulate(state, share, p, angle)

	if touching == 0:
		return
	var flat := Vector3(state.linear_velocity.x, 0.0, state.linear_velocity.z)
	state.apply_central_force(-flat.normalized() * Drivetrain.drag(flat.length(), mass)
			* clampf(flat.length(), 0.0, 1.0))
	# Trợ lực lái: xe tự lắp có thể có tỉ lệ rất lạ, phần này giữ cho xe nào cũng rẽ được.
	var way := signf(speed) if absf(speed) > 0.8 else (signf(throttle) if throttle != 0.0 else 1.0)
	var want := -steer * YAW_RATE * way * clampf(absf(speed) / 4.0 + absf(throttle) * 0.3, 0.0, 1.0)
	if _tank:
		want = -steer * YAW_RATE
	var limit := TURN_ACCEL / maxf(absf(speed), 1.0)
	want = clampf(want, -limit, limit)
	var lack := want - state.angular_velocity.y
	var help := clampf(lack * 7.0, -9.0, 9.0) * minf(1.0, touching / 2.0)
	if absf(steer) > 0.05 or absf(state.angular_velocity.y) > 1.0:
		state.apply_torque(Vector3.UP * help * _yaw_inertia)


func _read_contacts(state: PhysicsDirectBodyState3D) -> void:
	var push: Dictionary[Block, float] = {}
	var where: Dictionary[Block, int] = {}
	var foe: Vehicle = null
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i) as Node
		if other == null:
			continue
		if other.is_in_group(&"hazard"):
			hurt(Block.from_shape(self, state.get_contact_local_shape(i)), SPIKE_DPS * state.step)
		elif other is Vehicle:
			foe = other
			var b := Block.from_shape(self, state.get_contact_local_shape(i))
			if b != null:
				push[b] = push.get(b, 0.0) + state.get_contact_impulse(i).length()
				where[b] = i
	for b in push:
		if push[b] < RAM_FROM or _ram_wait.has(b.placed.uid):
			continue
		_ram_wait[b.placed.uid] = 0.3
		hurt(b, minf((push[b] - RAM_FROM) * RAM_SCALE, RAM_MAX), foe)
		Fx.sparks(get_parent(), state.get_contact_collider_position(where[b]),
				state.get_contact_local_normal(where[b]), 12)
		var force := clampf(push[b] / (RAM_FROM * 5.0), 0.25, 1.0)
		Sfx.play(get_parent(), &"crash", state.get_contact_collider_position(where[b]), linear_to_db(force))


## Xe nằm ngửa mà bánh không chạm đất quá lâu thì hích cho lật lại,
## để trận đấu không kẹt với hai xe nằm im.
func _unflip(delta: float) -> void:
	var stuck := global_basis.y.y < 0.35 and touching < 2 and linear_velocity.length() < 2.0
	_flip_time = _flip_time + delta if stuck else 0.0
	if _flip_time < FLIP_WAIT:
		return
	_flip_time = 0.0
	flip_upright()


func flip_upright() -> void:
	var up := global_basis.y
	var axis := up.cross(Vector3.UP)
	axis = global_basis.z if axis.length() < 0.05 else axis.normalized()
	linear_velocity = Vector3(linear_velocity.x, 4.6, linear_velocity.z)
	angular_velocity = axis * up.angle_to(Vector3.UP) / 0.8
