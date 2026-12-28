class_name Battle
extends Node3D

## Một trận đấu (hoặc buổi lái thử): dựng sân, thả hai xe, tính giờ, phân thắng thua.
## Chạy được cả khi không có giao diện (with_ui = false) để giả lập trận cho nhanh.

signal finished(winner: int)       ## 0 = người chơi, 1 = địch, -1 = hòa
signal leave_pressed
signal rematch_pressed

const ARENA := preload("res://scenes/arena.tscn")
const SPARE_COLORS: Array[Color] = [Color("E5484D"), Color("3D7BFF")]  ## cho địch, khi trùng màu với mình
const WORD_EVERY := 0.3            ## gom sát thương trong chừng này giây rồi mới hiện một con số
const SLOW := 0.22                 ## lõi nổ thì quay chậm còn chừng này
const SLOW_SOUND := 0.6            ## tiếng cũng trầm và chậm lại chừng này
const CLOSE_AT := 45.0             ## giây thứ mấy thì tường gai bắt đầu ép vào
const END_AT := 90.0
const CLOSE_SPEED := 0.32
const CLOSE_STOP := 4.5            ## mũi gai dừng cách tâm sân chừng này
const COUNTDOWN := 3

var with_ui := true
var testing := false               ## lái thử: có bia tập bắn, không tính thắng thua
var auto := true
var cars: Array[Vehicle] = []
var clock := 0.0
var running := false
var winner := -2

var _blueprints: Array[Blueprint] = []
var _arena: Node3D
var _crushers: Array[Node3D] = []
var _homes: Array[Vector3] = []
var _travel := 0.0
var _hud: BattleHud
var _rig: OrbitCamera
var _chase := false
var _colors: Array[Color] = []
var _pain: Array[Dictionary] = [{"sum": 0.0, "wait": 0.0, "at": Vector3.ZERO}, {"sum": 0.0, "wait": 0.0, "at": Vector3.ZERO}]


static func create(mine: Blueprint, foe: Blueprint, p_testing := false) -> Battle:
	var b := Battle.new()
	b.testing = p_testing
	b._blueprints = [mine, foe]
	b._arena = ARENA.instantiate()
	b.add_child(b._arena)
	b._colors = [mine.paint, foe.paint]
	if _alike(mine.paint, foe.paint):
		b._colors[1] = SPARE_COLORS[1 if _alike(mine.paint, SPARE_COLORS[0]) else 0]
	var mine_car := Vehicle.create(mine, 0, b._colors[0])
	b.cars.append(mine_car)
	var foe_car := Vehicle.create(foe, 1, b._colors[1])
	b.cars.append(foe_car)
	mine_car.target = foe_car
	foe_car.target = mine_car
	return b


static func _alike(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.45


func _ready() -> void:
	var spawns: Array[Node3D] = [_arena.get_node("SpawnA"), _arena.get_node("SpawnB")]
	for i in 2:
		add_child(cars[i])
		cars[i].place_at(spawns[i].global_transform)
		cars[i].core_lost.connect(_on_core_lost)
		cars[i].block_lost.connect(_on_block_lost)
		cars[i].fired.connect(_on_fired.bind(i))
		cars[i].wounded.connect(_on_wounded.bind(i))
		if with_ui:
			_add_underglow(cars[i])
	for c: Node3D in _arena.get_node("Crushers").get_children():
		_crushers.append(c)
		_homes.append(c.position)
	if with_ui:
		_make_ui()
	if with_ui:
		Sfx.music(&"battle")
		if not testing:
			Sfx.bed(self, &"crowd")
	if testing:
		auto = false
		_go()
	elif with_ui:
		_count_down()
	else:
		_go()


func _go() -> void:
	running = true
	for c in cars:
		c.can_overheat = not testing
	_apply_drivers()


func _apply_drivers() -> void:
	if not running:
		return
	cars[0].driver = AiDriver.new() if auto else PlayerDriver.new()
	if testing:
		cars[1].driver = null  # bia tập bắn đứng yên
		cars[1].throttle = 0.0
	elif cars[1].driver == null:
		cars[1].driver = AiDriver.new()


func _physics_process(delta: float) -> void:
	if not running or testing:
		return
	clock += delta
	if clock > CLOSE_AT:
		_close_walls(delta)
	if clock >= END_AT and winner == -2:
		var a := cars[0].core_ratio()
		var b := cars[1].core_ratio()
		_finish(-1 if is_equal_approx(a, b) else (0 if a > b else 1))


func _close_walls(delta: float) -> void:
	if with_ui and _travel == 0.0:
		Sfx.ui(&"siren")
	for i in _crushers.size():
		var c := _crushers[i]
		Sfx.hold(c, &"walls", 1.0 if _travel < 15.0 - CLOSE_STOP else 0.0)
		# Mũi gai lúc đỗ nằm ngang mép sân (15 m).
		_travel = minf(_travel + CLOSE_SPEED * delta / _crushers.size(), 15.0 - CLOSE_STOP)
		c.position = _homes[i] - c.basis.z * _travel


func _on_core_lost(car: Vehicle) -> void:
	if with_ui:
		_rig.shake(1.0)
		_slow_down()
		if not testing:
			Sfx.ui(&"cheer")
		FxGlow.word(self, car.middle() + Vector3.UP * 1.3, "BÙM!", Color("FF7A1F"), 2.6)
	if testing:
		_respawn_dummy(car)
		return
	if winner == -2:
		# Hai lõi nổ gần như cùng lúc thì tính hòa.
		await get_tree().create_timer(0.35).timeout
		if winner == -2:
			_finish(-1 if cars[0].dead and cars[1].dead else (1 if cars[0].dead else 0))


func _on_block_lost(_car: Vehicle, block: Block) -> void:
	if _rig != null:
		_rig.shake(0.35 if block.def.kind != PartDef.Kind.BOMB else 0.7)


## Rung màn hình theo độ giật: mạnh khi mình đang cầm lái, nhẹ khi đứng xem.
func _on_fired(recoil: float, who: int) -> void:
	if _rig != null:
		var near := 1.0 if _chase and who == 0 else 0.45
		_rig.shake(clampf(sqrt(recoil) * 0.034, 0.0, 0.8) * near)


func _on_wounded(amount: float, at: Vector3, who: int) -> void:
	_pain[who].sum += amount
	_pain[who].at = at


## Số sát thương bay lên: vàng là mình gây ra, đỏ là mình phải chịu.
func _show_pain(delta: float) -> void:
	for who in 2:
		var pain := _pain[who]
		pain.wait -= delta
		if pain.wait > 0.0 or pain.sum < 1.0:
			continue
		var big := clampf(pain.sum / 60.0, 0.0, 1.0)
		var color := Color("FFE27A").lerp(Color("FF8A1F"), big) if who == 1 else Color("FF8A8D").lerp(Color("FF3B3B"), big)
		FxGlow.word(self, pain.at, str(roundi(pain.sum)), color, lerpf(0.65, 1.3, big))
		pain.sum = 0.0
		pain.wait = WORD_EVERY


## Quay chậm lúc lõi nổ rồi trở lại bình thường.
func _slow_down() -> void:
	Engine.time_scale = SLOW
	AudioServer.playback_speed_scale = SLOW_SOUND
	var tween := create_tween().set_ignore_time_scale()
	tween.tween_interval(0.55)
	tween.tween_property(Engine, "time_scale", 1.0, 0.5)
	tween.parallel().tween_property(AudioServer, "playback_speed_scale", 1.0, 0.5)


func _exit_tree() -> void:
	if with_ui:
		# Rời trận giữa lúc quay chậm thì xưởng vẫn chạy đúng tốc độ.
		Engine.time_scale = 1.0
		AudioServer.playback_speed_scale = 1.0


## Đèn gầm cùng màu sơn.
func _add_underglow(car: Vehicle) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = car.color.lightened(0.15)
	lamp.light_energy = 2.6
	lamp.omni_range = 2.6 + car.bulk
	lamp.position = Vector3(0, -0.35, 0)
	lamp.light_specular = 0.3
	car.add_child(lamp)
	car.core_lost.connect(func(_c: Vehicle) -> void: lamp.queue_free())


## Pháo giấy bốn góc và pháo hoa trên trời.
func _celebrate() -> void:
	for x: float in [-9.0, 9.0]:
		for z: float in [-9.0, 9.0]:
			FxGlow.confetti(self, Vector3(x, 0.4, z))
	for i in 9:
		if not is_inside_tree():
			return
		var spot := Vector3(randf_range(-13, 13), randf_range(6, 10), randf_range(-13, 13))
		FxGlow.firework(self, spot, FxGlow.PARTY.pick_random())
		Sfx.play(self, &"firework", spot)
		await get_tree().create_timer(randf_range(0.2, 0.5)).timeout


func _finish(who: int) -> void:
	winner = who
	running = false
	for c in cars:
		c.driver = null
		c.throttle = 0.0
		c.steer = 0.0
		c.trigger = false
	for c in _crushers:
		Sfx.hold(c, &"walls", 0.0)
	finished.emit(who)
	if with_ui:
		if who == 0:
			_celebrate()
		await get_tree().create_timer(1.6).timeout
		Sfx.ui([&"win", &"lose", &"draw"][who if who >= 0 else 2])
		_show_result()


## Lái thử: xe nào nổ thì dựng lại xe đó để thử tiếp.
func _respawn_dummy(car: Vehicle) -> void:
	await get_tree().create_timer(2.5).timeout
	var i := cars.find(car)
	var fresh := Vehicle.create(_blueprints[i], i, _colors[i])
	cars[i] = fresh
	cars[1 - i].target = fresh
	fresh.fired.connect(_on_fired.bind(i))
	fresh.wounded.connect(_on_wounded.bind(i))
	if with_ui:
		_add_underglow(fresh)
	fresh.target = cars[1 - i]
	add_child(fresh)
	fresh.place_at((_arena.get_node("SpawnA" if i == 0 else "SpawnB") as Node3D).global_transform)
	fresh.core_lost.connect(_on_core_lost)
	fresh.block_lost.connect(_on_block_lost)
	car.queue_free()
	_apply_drivers()


# ------------------------------------------------------------------ giao diện, camera
func _make_ui() -> void:
	Fx.warm_up(self)
	_rig = OrbitCamera.new()
	_rig.min_distance = 5.0
	_rig.max_distance = 30.0
	_rig.min_pitch = 8.0
	add_child(_rig)
	_chase = testing
	_rig.distance = 6.0 + cars[0].bulk * 2.0
	_aim_camera(1.0)
	_rig.snap()

	_hud = BattleHud.new()
	add_child(_hud)
	_hud.setup("test" if testing else "battle", cars[0].title, cars[1].title, _colors)
	_hud.set_auto(auto)
	_hud.garage_pressed.connect(func() -> void: leave_pressed.emit())
	_hud.rematch_pressed.connect(func() -> void: rematch_pressed.emit())
	_hud.auto_toggled.connect(_toggle_auto)
	_hud.camera_pressed.connect(_toggle_camera)


func _count_down() -> void:
	for n in COUNTDOWN:
		_hud.banner(str(COUNTDOWN - n), 0.7)
		Sfx.ui(&"count")
		await get_tree().create_timer(0.75).timeout
	_hud.banner("ĐẤU!", 0.8, Color("FFC233"))
	Sfx.ui(&"go")
	_go()


func _toggle_auto() -> void:
	auto = not auto
	_chase = not auto
	_hud.set_auto(auto)
	_apply_drivers()


func _toggle_camera() -> void:
	_chase = not _chase


func _unhandled_input(event: InputEvent) -> void:
	if not with_ui:
		return
	if _rig.handle(event):
		return
	if event.is_action_pressed("toggle_auto"):
		_toggle_auto()
	elif event.is_action_pressed("toggle_camera"):
		_toggle_camera()
	elif event.is_action_pressed("flip_car") and not cars[0].dead and not auto:
		if cars[0].global_basis.y.y < 0.6:
			cars[0].flip_upright()
	elif event.is_action_pressed("ui_cancel"):
		leave_pressed.emit()


func _process(delta: float) -> void:
	if not with_ui:
		return
	_aim_camera(delta)
	_show_pain(delta)
	for i in 2:
		_hud.set_side(i, cars[i].core_ratio(), cars[i].body_ratio() if not cars[i].dead else 0.0)
	_hud.set_speed(absf(cars[0].speed) * 3.6 if not cars[0].dead else 0.0)
	_hud.set_weapons(cars[0].shooters(), cars[0].brawlers() + cars[0].count(PartDef.Kind.TESLA),
			cars[0].count(PartDef.Kind.BOMB) + cars[0].count(PartDef.Kind.MINE))
	if not testing:
		_hud.set_time(maxf(0.0, END_AT - clock), clock > CLOSE_AT)


func _aim_camera(delta: float) -> void:
	var a := cars[0].get_global_transform_interpolated() * cars[0].center_of_mass
	var b := cars[1].get_global_transform_interpolated() * cars[1].center_of_mass
	if _chase:
		_rig.focus = a + Vector3.UP * 0.6
		if _rig.distance > 14.0 + cars[0].bulk:
			_rig.distance = 8.0 + cars[0].bulk * 2.0
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			var nose := -cars[0].global_basis.z
			if Vector2(nose.x, nose.z).length() > 0.3:
				_rig.yaw = lerp_angle(_rig.yaw, atan2(-nose.x, -nose.z), 1.0 - exp(-3.0 * delta))
				_rig.pitch = lerpf(_rig.pitch, 0.42, 1.0 - exp(-2.0 * delta))
		return
	# Toàn cảnh: nhìn vào giữa hai xe, từ phía vuông góc với đường nối hai xe.
	var gap := b - a
	gap.y = 0.0
	_rig.focus = (a + b) * 0.5
	_rig.focus.y = 0.5
	_rig.distance = clampf(gap.length() * 0.85 + 7.0 + maxf(cars[0].bulk, cars[1].bulk), 9.0, 26.0)
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var side := Vector3(gap.z, 0.0, -gap.x).normalized()
		var inward := Vector3(-_rig.focus.x, 0.0, -_rig.focus.z) / 10.0
		var now := Vector3(sin(_rig.yaw), 0.0, cos(_rig.yaw))
		# Gần tường thì đứng ở phía tâm sân, nếu không tường sẽ che mất hai xe.
		if side.dot(inward if inward.length() > 0.4 else now) < 0.0:
			side = -side
		side += inward
		_rig.yaw = lerp_angle(_rig.yaw, atan2(side.x, side.z), 1.0 - exp(-1.2 * delta))
		_rig.pitch = lerpf(_rig.pitch, 0.6, 1.0 - exp(-1.5 * delta))


func _show_result() -> void:
	var heading: String = ["Bạn thắng!", "Bạn thua!", "Hòa!"][winner if winner >= 0 else 2]
	var lines := PackedStringArray([
		"Thời gian: %d giây" % roundi(clock),
		"Sát thương gây ra: %d" % roundi(cars[0].damage_dealt),
		"Sát thương phải chịu: %d" % roundi(cars[1].damage_dealt),
		"Khối còn lại: %d/%d" % [cars[0].blocks.size(), cars[0].total_blocks],
	])
	_hud.show_result(heading, lines, winner == 0)
