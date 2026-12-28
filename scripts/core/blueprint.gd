class_name Blueprint
extends RefCounted

## Bản vẽ một chiếc xe: món nào, ở ô nào, xoay hướng nào. Chỉ có dữ liệu, không có node.
## Xưởng lắp ráp và trận đấu dùng chung các luật ở đây.
##
## Vị trí luôn là tọa độ ô số nguyên; mét chỉ được suy ra từ ô, không bao giờ ngược lại,
## nên khối không thể lệch lưới dần.


class Placed:
	extends RefCounted

	var uid: int
	var def: PartDef
	var cell: Vector3i
	var rot: int
	## Các ô đang chiếm, tâm và kích thước hộp bao (mét) trong hệ của xe.
	var cells: Array[Vector3i] = []
	var center: Vector3
	var size: Vector3

	func _init(p_uid: int, p_def: PartDef, p_cell: Vector3i, p_rot: int) -> void:
		uid = p_uid
		def = p_def
		cell = p_cell
		rot = p_rot
		cells = Blueprint.cells_of(def, cell, rot)
		var low := Vector3(cells[0])
		var high := low
		for c in cells:
			low = low.min(Vector3(c))
			high = high.max(Vector3(c))
		center = (low + high) * 0.5 * CELL
		size = (high - low + Vector3.ONE) * CELL

	func key() -> String:
		return "%s|%s|%d" % [def.id, cell, rot]


const CELL := 0.5
const LOW := Vector3i(-6, -2, -7)   ## khung lắp; dài hơn nữa thì đuôi xe chạm gai ở điểm xuất phát
const HIGH := Vector3i(6, 6, 7)
const CORE := &"core"
const CORE_UID := 0

## Số điểm được dùng để lắp, người chơi tự chọn trong xưởng. 0 = không giới hạn.
static var budget := 0

var title := "Xe mới"
var paint := Color("3D7BFF")    ## màu sơn thân
var trim := Color("FFC233")     ## màu viền: mâm bánh, nắp, đĩa cưa
var parts: Dictionary[int, Placed] = {}

var _grid: Dictionary[Vector3i, int] = {}
var _next_uid := 0


func _init() -> void:
	place(CORE, Vector3i.ZERO, 0)


static func cells_of(def: PartDef, cell: Vector3i, rot: int) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for c in def.cells:
		out.append(cell + GridRot.turn(rot, c))
	return out


# ------------------------------------------------------------------ luật đặt khối
## Trả về lý do không đặt được, hoặc "" nếu đặt được.
func check(id: StringName, cell: Vector3i, rot: int) -> String:
	var def := PartLibrary.find(id)
	if def == null:
		return "Không có món này"
	var cells := cells_of(def, cell, rot)
	for c in cells:
		if c != c.clamp(LOW, HIGH):
			return "Ra ngoài khung lắp"
		if _grid.has(c):
			return "Vướng khối khác"
	if budget > 0 and cost() + def.cost > budget:
		return "Không đủ điểm"
	for c in cells:
		for d in GridRot.DIRS:
			var other: int = _grid.get(c + d, -1)
			if other >= 0 and _open(def, cell, rot, c, d) \
					and _open_placed(parts[other], c + d, -d):
				return ""
	return "Chỗ này không gắn được"


func place(id: StringName, cell: Vector3i, rot: int) -> Placed:
	var p := Placed.new(_next_uid, PartLibrary.find(id), cell, rot)
	_next_uid += 1
	parts[p.uid] = p
	for c in p.cells:
		_grid[c] = p.uid
	return p


func remove(uid: int) -> bool:
	if uid == CORE_UID or not parts.has(uid):
		return false
	for c in parts[uid].cells:
		_grid.erase(c)
	parts.erase(uid)
	return true


func at(cell: Vector3i) -> Placed:
	return parts.get(_grid.get(cell, -1))


## Ô và hướng của bản đối xứng trái/phải.
static func mirror(def: PartDef, cell: Vector3i, rot: int) -> Array:
	return [Vector3i(-cell.x, cell.y, cell.z), GridRot.mirrored(rot, def.mirror_axis)]


static func _open(def: PartDef, anchor: Vector3i, rot: int, cell: Vector3i, dir: Vector3i) -> bool:
	if def.anchor_only and cell != anchor:
		return false
	return GridRot.turn_back(rot, dir) in def.open_faces()


static func _open_placed(p: Placed, cell: Vector3i, dir: Vector3i) -> bool:
	return _open(p.def, p.cell, p.rot, cell, dir)


# ------------------------------------------------------------------ liên kết
## Khối nào đang nối với khối nào.
func links() -> Dictionary[int, PackedInt32Array]:
	var out: Dictionary[int, PackedInt32Array] = {}
	for uid in parts:
		out[uid] = PackedInt32Array()
	for p: Placed in parts.values():
		for c in p.cells:
			for d in GridRot.DIRS:
				var other: int = _grid.get(c + d, -1)
				if other <= p.uid or other in out[p.uid]:
					continue
				if _open_placed(p, c, d) and _open_placed(parts[other], c + d, -d):
					out[p.uid].append(other)
					out[other].append(p.uid)
	return out


## Loang từ `start`, chỉ đi qua các khối còn trong `alive`.
static func reach(net: Dictionary[int, PackedInt32Array], start: int, alive: Dictionary) -> Dictionary[int, bool]:
	var seen: Dictionary[int, bool] = {start: true}
	var queue: Array[int] = [start]
	while not queue.is_empty():
		for next in net[queue.pop_back()]:
			if alive.has(next) and not seen.has(next):
				seen[next] = true
				queue.append(next)
	return seen


## Các khối đang lơ lửng, không nối về lõi.
func loose() -> Array[int]:
	var held := reach(links(), CORE_UID, parts)
	var out: Array[int] = []
	for uid in parts:
		if not held.has(uid):
			out.append(uid)
	return out


# ------------------------------------------------------------------ số liệu
func cost() -> int:
	var sum := 0
	for p: Placed in parts.values():
		sum += p.def.cost
	return sum


func count(kind: PartDef.Kind) -> int:
	var n := 0
	for p: Placed in parts.values():
		if p.def.kind == kind:
			n += 1
	return n


## Khối lượng, trọng tâm và quán tính (đường chéo) cộng từ từng món.
## Để Godot tự tính theo thể tích thì động cơ đặc sẽ nặng bằng khung rỗng.
static func mass_props(list: Array[Placed]) -> Dictionary:
	var total := 0.0
	var com := Vector3.ZERO
	for p in list:
		total += p.def.mass
		com += p.center * p.def.mass
	com /= maxf(total, 0.001)
	var inertia := Vector3.ZERO
	for p in list:
		var s := p.size * p.size / 12.0
		var d := (p.center - com) * (p.center - com)
		var t := s + d
		inertia += p.def.mass * Vector3(t.y + t.z, t.x + t.z, t.x + t.y)
	return {"mass": total, "com": com, "inertia": inertia}


## Số liệu cho bảng thông tin trong xưởng.
func stats() -> Dictionary:
	var hp := 0.0
	var dps := 0.0
	var force := 0.0
	var power := 0.0
	var armed := false
	var list: Array[Placed] = []
	for p: Placed in parts.values():
		list.append(p)
		hp += p.def.hp
		force += p.def.drive_force
		power += p.def.drive_power
		dps += p.def.dps()
		armed = armed or p.def.armed()
	var props := mass_props(list)

	var warnings := PackedStringArray()
	var floating := loose().size()
	if floating > 0:
		warnings.append("%d khối chưa nối vào lõi" % floating)
	if count(PartDef.Kind.WHEEL) == 0:
		warnings.append("Chưa có bánh xe")
	if count(PartDef.Kind.ENGINE) == 0:
		warnings.append("Chưa có động cơ, xe sẽ bò rất chậm")
	if not armed:
		warnings.append("Chưa có vũ khí")
	if budget > 0 and cost() > budget:
		warnings.append("Xe đang vượt mức %d điểm" % budget)
	return {
		"cost": cost(), "budget": budget, "blocks": parts.size(),
		"mass": props.mass, "com": props.com, "hp": hp, "dps": dps,
		"top_speed": Drivetrain.top_speed(props.mass, force, power) * 3.6
				if count(PartDef.Kind.WHEEL) > 0 else 0.0,
		"warnings": warnings, "can_fight": floating == 0,
	}


# ------------------------------------------------------------------ lưu / đọc
func to_dict() -> Dictionary:
	var list: Array = []
	for p: Placed in parts.values():
		if p.uid != CORE_UID:
			list.append([String(p.def.id), p.cell.x, p.cell.y, p.cell.z, p.rot])
	return {"title": title, "paint": paint.to_html(false), "trim": trim.to_html(false), "parts": list}


static func from_dict(data: Dictionary) -> Blueprint:
	var bp := Blueprint.new()
	bp.title = str(data.get("title", bp.title))
	bp.paint = Color.from_string(str(data.get("paint", "")), bp.paint)
	bp.trim = Color.from_string(str(data.get("trim", "")), bp.trim)
	for row: Array in data.get("parts", []):
		var def := PartLibrary.find(StringName(str(row[0])))
		var cell := Vector3i(int(row[1]), int(row[2]), int(row[3]))
		var rot := clampi(int(row[4]), 0, 23)
		# File có thể cũ hoặc bị sửa tay: bỏ qua món không còn hoặc đè lên nhau.
		if def == null or cells_of(def, cell, rot).any(func(c: Vector3i) -> bool: return bp._grid.has(c)):
			continue
		bp.place(def.id, cell, rot)
	return bp


func save(path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(to_dict()))
	return true


static func open(path: String) -> Blueprint:
	if not FileAccess.file_exists(path):
		return null
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return from_dict(data) if data is Dictionary else null
