class_name BuildMode
extends Node3D

## Xưởng lắp xe. Chuột chỉ vào mặt một khối -> món đang cầm bám vào ô kế bên.
## Mọi luật (chồng nhau, không đủ điểm, không gắn được) nằm trong Blueprint.

signal test_requested(mine: Blueprint)
signal fight_requested(mine: Blueprint, foe: Blueprint)

const GARAGE := preload("res://scenes/garage.tscn")
const PICK_LAYER := 16
const SAVE_DIR := "user://garage/"
const CURRENT := SAVE_DIR + "current.json"
const SETTINGS := SAVE_DIR + "settings.cfg"
const SLOTS := 3
const UNDO_MAX := 60
const HOTKEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]
const KEY_TURN := 2.2       ## tốc độ xoay góc nhìn bằng phím mũi tên (rad/s)
const FLOOR_Y := -1.25      ## camera xuống thấp hơn mức này là đang nhìn gầm xe

const SAMPLES: Array[Dictionary] = [
	{"key": "starter", "title": "Xe Cơ Bản", "hint": "Bốn bánh, một súng, một nêm. Dễ sửa."},
	{"key": "bomber", "title": "Cảm Tử", "hint": "Dễ. Ném ba quả bom rồi húc."},
	{"key": "laser", "title": "Tia Chớp", "hint": "Vừa. Tháp laze, chạy nhanh."},
	{"key": "rocket", "title": "Bão Tên Lửa", "hint": "Vừa. Mỗi loạt tám quả."},
	{"key": "saw", "title": "Nhím Cưa", "hint": "Khó. Lao vào mà nghiền."},
	{"key": "fort", "title": "Pháo Đài", "hint": "Khó. Đại bác, bọc giáp dày."},
	{"key": "flame", "title": "Rồng Lửa", "hint": "Khó. Hai súng phun lửa."},
	{"key": "boxer", "title": "Võ Sĩ", "hint": "Rất khó. Găng đấm, súng điện."},
	{"key": "boss", "title": "Trùm Voi Thép", "hint": "329 điểm, có đủ mọi thứ."},
]
const MIRROR_FOE := {"key": "mine", "title": "Chính xe bạn", "hint": "Bản sao của xe đang lắp."}

static var _icons: Dictionary = {}

var bp: Blueprint
var held: StringName = &"frame"
var mirror := true

var _shelf := StaticBody3D.new()
var _blocks: Dictionary[String, Block] = {}
var _ghosts: Array[Node3D] = []
var _ghost_ok: Array = [null, null]
var _spot: Dictionary = {}
var _over: Block
var _twist := 0
var _tilt := 0
var _painted: Array[Color] = []
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _mouse := Vector2(-1, -1)
var _hud := BuildHud.new()
var _rig := OrbitCamera.new()
var _balance := Node3D.new()
var _under_light := DirectionalLight3D.new()
var _under: Array[Node3D] = []  ## bàn xoay và căn phòng, ẩn đi khi nhìn gầm xe


func _ready() -> void:
	var garage := GARAGE.instantiate()
	add_child(garage)
	_under = [garage.get_node("Turntable"), garage.get_node("Room")]
	var env := (garage.get_node("WorldEnvironment") as WorldEnvironment).environment
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("6B7890")
	_under_light.rotation.x = PI * 0.4  # hắt từ dưới lên
	_under_light.light_energy = 0.9
	add_child(_under_light)
	_shelf.collision_layer = PICK_LAYER
	_shelf.collision_mask = 0
	add_child(_shelf)
	_make_balance_marker()

	_rig.yaw = 0.65 + PI  # nhìn từ phía trước chếch phải, thấy rõ đầu xe
	_rig.pitch = 0.42
	_rig.distance = 5.6
	_rig.min_pitch = -85.0
	_rig.max_pitch = 85.0
	_rig.max_distance = 12.0
	add_child(_rig)

	Sfx.music(&"garage")
	add_child(_hud)
	var foes: Array[Dictionary] = SAMPLES.slice(1)
	foes.append(MIRROR_FOE)
	_hud.setup(PartLibrary.palette(), SAMPLES, foes)
	_hud.part_selected.connect(hold)
	_hud.mirror_toggled.connect(func(on: bool) -> void: mirror = on)
	_hud.undo_pressed.connect(undo)
	_hud.redo_pressed.connect(redo)
	_hud.clear_pressed.connect(func() -> void:
		var blank := Blueprint.new()
		blank.paint = bp.paint
		blank.trim = bp.trim
		_replace(blank))
	_hud.paint_chosen.connect(_set_paint)
	_hud.preset_chosen.connect(func(key: String) -> void: _replace(sample(key)))
	_hud.slot_saved.connect(_save_slot)
	_hud.slot_loaded.connect(_load_slot)
	_hud.test_pressed.connect(_start_test)
	_hud.fight_pressed.connect(_start_fight)
	_hud.budget_chosen.connect(_set_budget)
	_hud.set_mirror(mirror)
	_show_slots()

	var settings := ConfigFile.new()
	settings.load(SETTINGS)  # chưa có file thì giữ mặc định: không giới hạn
	Blueprint.budget = settings.get_value("garage", "budget", 0)

	bp = Blueprint.open(CURRENT)
	if bp == null:
		bp = sample("starter")
	_sync()
	hold(held)
	_load_icons()


static func sample(key: String) -> Blueprint:
	return Blueprint.open("res://data/blueprints/%s.json" % key)


# ------------------------------------------------------------------ điều khiển
func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = event.position


func _unhandled_input(event: InputEvent) -> void:
	if _rig.handle(event):
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_aim()
			if not event.pressed:
				_rig.grab(false)
			elif _over == null:
				_rig.grab(true)  # bấm vào chỗ trống rồi kéo thì xoay góc nhìn
			else:
				place()
		elif event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed and not _rig.dragged:
			_aim()
			remove()
	elif event is InputEventKey and event.pressed and not event.echo:
		_key(event)


func _key(event: InputEventKey) -> void:
	if event.ctrl_pressed:
		if event.keycode == KEY_Z:
			redo() if event.shift_pressed else undo()
		elif event.keycode == KEY_Y:
			redo()
		return
	match event.keycode:
		KEY_R:
			_twist = posmod(_twist + (-1 if event.shift_pressed else 1), 4)
			Sfx.ui(&"turn")
		KEY_T:
			_tilt += 1
			Sfx.ui(&"turn")
		KEY_M:
			mirror = not mirror
			_hud.set_mirror(mirror)
		KEY_X, KEY_DELETE:
			remove()
		KEY_Q:
			_hud.next_tab()
		KEY_ESCAPE:
			hold(&"")
		KEY_F:
			_start_test()
		KEY_ENTER, KEY_KP_ENTER:
			_start_fight(_hud.selected_enemy())
		_:
			var i := HOTKEYS.find(event.keycode)
			var list := _hud.parts_shown()
			if i >= 0 and i < list.size():
				hold(list[i].id)


func hold(id: StringName) -> void:
	held = id
	_twist = 0
	_tilt = 0
	for g in _ghosts:
		g.queue_free()
	_ghosts.clear()
	_ghost_ok = [null, null]
	if id != &"":
		for i in 2:
			var g := PartLibrary.find(id).model.instantiate() as Node3D
			g.visible = false
			add_child(g)
			_ghosts.append(g)
	_hud.set_selected(id)


# ------------------------------------------------------------------ ngắm và đặt
func _process(delta: float) -> void:
	_rig.turn(
			(float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT))) * KEY_TURN * delta,
			(float(Input.is_key_pressed(KEY_UP)) - float(Input.is_key_pressed(KEY_DOWN))) * KEY_TURN * delta)
	var below := _rig.camera.global_position.y < FLOOR_Y
	_under_light.visible = below
	for node in _under:
		node.visible = not below
	_aim()
	_show_ghosts()


## Tìm khối và ô mà chuột đang chỉ vào.
func _aim() -> void:
	_spot = {}
	_over = null
	if get_viewport().gui_get_hovered_control() != null or _rig.turning():
		return
	var from := _rig.camera.project_ray_origin(_mouse)
	var ray := PhysicsRayQueryParameters3D.create(
			from, from + _rig.camera.project_ray_normal(_mouse) * 40.0, PICK_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return
	_over = Block.from_shape(_shelf, hit.shape)
	if _over == null or held == &"":
		return
	var normal := Vector3i((hit.normal as Vector3).round())
	var inside: Vector3 = (hit.position - hit.normal * 0.1) / Blueprint.CELL
	var cell := _over.placed.cells[0]
	for c in _over.placed.cells:
		if inside.distance_squared_to(c) < inside.distance_squared_to(cell):
			cell = c
	_spot = find_spot(PartLibrary.find(held), cell, normal)


## Hướng xoay và ô gốc để món chạm vào mặt `normal` của ô `cell`.
func find_spot(def: PartDef, cell: Vector3i, normal: Vector3i) -> Dictionary:
	var faces: Array[Vector3i] = [def.mount_dir if def.mount_dir != Vector3i.ZERO else -normal]
	for f in def.open_faces():
		if not f in faces:
			faces.append(f)
	var rot := GridRot.facing(faces[posmod(_tilt, faces.size())], -normal, _twist)
	# Món dài nhiều ô: thử từng ô làm chỗ chạm, để động cơ gắn vào mặt nào cũng không đâm xuyên.
	var first := {}
	for c in def.cells:
		if def.anchor_only and c != Vector3i.ZERO:
			continue
		var anchor := cell + normal - GridRot.turn(rot, c)
		var spot := {"cell": anchor, "rot": rot, "error": bp.check(def.id, anchor, rot)}
		if spot.error == "":
			return spot
		if first.is_empty():
			first = spot
	return first


func place() -> void:
	if _spot.is_empty():
		return
	if _spot.error != "":
		_hud.toast(_spot.error, true)
		return
	_remember()
	var def := PartLibrary.find(held)
	bp.place(held, _spot.cell, _spot.rot)
	var twin := Blueprint.mirror(def, _spot.cell, _spot.rot)
	if mirror and bp.check(held, twin[0], twin[1]) == "":
		bp.place(held, twin[0], twin[1])
	Sfx.ui(&"place")
	_sync()


func remove() -> void:
	if _over == null:
		return
	var p := _over.placed
	if p.def.kind == PartDef.Kind.CORE:
		_hud.toast("Không tháo được lõi", true)
		return
	_remember()
	bp.remove(p.uid)
	var other := bp.at(Vector3i(-p.cell.x, p.cell.y, p.cell.z))
	if mirror and other != null and other.def == p.def:
		bp.remove(other.uid)
	Sfx.ui(&"remove")
	_sync()


func _show_ghosts() -> void:
	if _ghosts.is_empty():
		return
	for g in _ghosts:
		g.visible = false
	if _spot.is_empty():
		return
	var def := PartLibrary.find(held)
	_put_ghost(0, _spot.cell, _spot.rot, _spot.error == "")
	var twin := Blueprint.mirror(def, _spot.cell, _spot.rot)
	if mirror and twin[0] != _spot.cell:
		_put_ghost(1, twin[0], twin[1], bp.check(held, twin[0], twin[1]) == "")


func _put_ghost(i: int, cell: Vector3i, rot: int, ok: bool) -> void:
	_ghosts[i].visible = true
	_ghosts[i].transform = Transform3D(GridRot.basis(rot), Vector3(cell) * Blueprint.CELL)
	if _ghost_ok[i] != ok:
		_ghost_ok[i] = ok
		PartMaterials.apply_ghost(_ghosts[i], ok)


# ------------------------------------------------------------------ đồng bộ hình với bản vẽ
func _sync() -> void:
	if _painted != [bp.paint, bp.trim]:
		_painted = [bp.paint, bp.trim]
		for b: Block in _blocks.values():
			b.repaint(bp.paint, bp.trim)
		_hud.set_paint(bp.paint, bp.trim)
	var want: Dictionary[String, Blueprint.Placed] = {}
	for p: Blueprint.Placed in bp.parts.values():
		want[p.key()] = p
	for key in _blocks.keys():
		if not want.has(key):
			_blocks[key].vanish()
			_blocks.erase(key)
	for key in want:
		if _blocks.has(key):
			_blocks[key].placed = want[key]
		else:
			_blocks[key] = Block.create(want[key], _shelf, bp.paint, bp.trim, true)
	var loose := bp.loose()
	for b: Block in _blocks.values():
		b.tint(PartMaterials.orphan() if b.placed.uid in loose else null)

	var stats := bp.stats()
	_hud.set_stats(stats)
	_hud.set_undo(not _undo.is_empty(), not _redo.is_empty())
	_balance.position = Vector3(stats.com)
	bp.save(CURRENT)


func _remember() -> void:
	_undo.append(bp.to_dict())
	if _undo.size() > UNDO_MAX:
		_undo.pop_front()
	_redo.clear()


func undo() -> void:
	if not _undo.is_empty():
		_redo.append(bp.to_dict())
		bp = Blueprint.from_dict(_undo.pop_back())
		_sync()


func redo() -> void:
	if not _redo.is_empty():
		_undo.append(bp.to_dict())
		bp = Blueprint.from_dict(_redo.pop_back())
		_sync()


func _replace(next: Blueprint) -> void:
	if next == null:
		return
	_remember()
	bp = next
	_sync()


func _set_paint(color: Color, is_trim: bool) -> void:
	_remember()
	if is_trim:
		bp.trim = color
	else:
		bp.paint = color
	Sfx.ui(&"spray")
	_sync()


func _set_budget(points: int) -> void:
	Blueprint.budget = points
	var settings := ConfigFile.new()
	settings.load(SETTINGS)  # giữ lại mục âm lượng trong cùng file
	settings.set_value("garage", "budget", points)
	settings.save(SETTINGS)
	_hud.set_stats(bp.stats())


# ------------------------------------------------------------------ lưu, vào trận
func _save_slot(i: int) -> void:
	bp.title = "Xe %d" % (i + 1)
	if bp.save(SAVE_DIR + "slot_%d.json" % i):
		_hud.toast("Đã lưu vào ô %d" % (i + 1))
	_show_slots()


func _load_slot(i: int) -> void:
	var saved := Blueprint.open(SAVE_DIR + "slot_%d.json" % i)
	if saved == null:
		_hud.toast("Ô %d còn trống" % (i + 1), true)
		return
	_replace(saved)


func _show_slots() -> void:
	var names := PackedStringArray()
	for i in SLOTS:
		var saved := Blueprint.open(SAVE_DIR + "slot_%d.json" % i)
		names.append(saved.title if saved != null else "")
	_hud.set_slots(names)


func _ready_to_go() -> bool:
	if bp.stats().can_fight:
		return true
	_hud.toast("Còn khối chưa nối vào lõi (đang tô đỏ)", true)
	return false


func _start_test() -> void:
	if _ready_to_go():
		test_requested.emit(bp)


func _start_fight(enemy_key: String) -> void:
	if not _ready_to_go():
		return
	var foe := Blueprint.from_dict(bp.to_dict()) if enemy_key == MIRROR_FOE.key else sample(enemy_key)
	if foe != null:
		Sfx.ui(&"start")
		fight_requested.emit(bp, foe)


# ------------------------------------------------------------------ phụ
func _load_icons() -> void:
	if _icons.is_empty():
		var maker := PartIcons.new()
		add_child(maker)
		_icons = await maker.render(PartLibrary.palette())
		maker.queue_free()
	_hud.set_icons(_icons)


## Chấm trọng tâm kèm đường dóng xuống sàn: lệch khỏi giữa các bánh là xe dễ lật.
func _make_balance_marker() -> void:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color("FFC233")
	paint.no_depth_test = true
	paint.render_priority = 10
	var ball := MeshInstance3D.new()
	ball.mesh = SphereMesh.new()
	(ball.mesh as SphereMesh).radius = 0.05
	(ball.mesh as SphereMesh).height = 0.1
	ball.material_override = paint
	_balance.add_child(ball)
	var line := MeshInstance3D.new()
	line.mesh = BoxMesh.new()
	(line.mesh as BoxMesh).size = Vector3(0.012, 1.3, 0.012)
	line.position.y = -0.65
	line.material_override = paint
	_balance.add_child(line)
	add_child(_balance)
