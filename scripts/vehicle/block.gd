class_name Block
extends Node3D

## Một linh kiện đã gắn lên xe: mô hình + máu + các hình va chạm.
##
## CollisionShape3D phải là con trực tiếp của vật thể vật lý, nên chúng nằm cạnh Block
## chứ không nằm trong Block; mỗi hình giữ meta "block" để tra ngược từ chỗ trúng đạn.

const FLASH_TIME := 0.08

var placed: Blueprint.Placed
var def: PartDef
var hp := 0.0
var alive := true

## Các node con trong file GLB, có món không có.
var spin: Node3D
var aim: Node3D
var muzzle: Node3D
var shell: Node3D
var smoke: Node3D

var _shapes: Array[CollisionShape3D] = []
var _meshes: Array[MeshInstance3D] = []
var _flash := 0.0


## `per_cell`: dùng hộp vừa khít từng ô thay cho hình va chạm thật, để xưởng biết chính xác
## chuột đang chỉ vào mặt nào của ô nào.
static func create(p: Blueprint.Placed, host: CollisionObject3D, color: Color, trim: Color,
		per_cell := false) -> Block:
	var b := Block.new()
	b.placed = p
	b.def = p.def
	b.hp = p.def.hp
	b.transform = Transform3D(GridRot.basis(p.rot), Vector3(p.cell) * Blueprint.CELL)
	var model := p.def.model.instantiate() as Node3D
	PartMaterials.dress(model, color, trim)
	b.add_child(model)
	b.spin = model.find_child("Spin", true, false)
	b.aim = model.find_child("Aim", true, false)
	b.muzzle = model.find_child("Muzzle", true, false)
	b.shell = model.find_child("Shell", true, false)
	b.smoke = model.find_child("Smoke", true, false)
	for m in model.find_children("*", "MeshInstance3D", true, false):
		b._meshes.append(m)
	b.set_process(false)
	host.add_child(b)
	if per_cell:
		var box := BoxShape3D.new()
		box.size = Vector3.ONE * Blueprint.CELL
		for c in p.def.cells:
			b._add_shape(host, box, Transform3D(Basis.IDENTITY, Vector3(c) * Blueprint.CELL))
	else:
		for i in p.def.shapes.size():
			b._add_shape(host, p.def.shapes[i], p.def.shape_transforms[i])
	return b


## Khối ứng với chỉ số hình va chạm mà truy vấn vật lý trả về.
static func from_shape(host: CollisionObject3D, shape_index: int) -> Block:
	if shape_index < 0:
		return null
	var node := host.shape_owner_get_owner(host.shape_find_owner(shape_index)) as Node
	return node.get_meta(&"block") if node != null and node.has_meta(&"block") else null


## Tâm khối trong không gian thế giới (nhiều ô thì lấy giữa hộp bao).
func middle() -> Vector3:
	return (get_parent() as Node3D).global_transform * placed.center


## Chuyển khối sang vật thể khác, ví dụ khi cụm này rụng khỏi xe.
func move_to(host: CollisionObject3D) -> void:
	for s in _shapes:
		s.reparent(host)
	reparent(host)


func repaint(color: Color, trim: Color) -> void:
	PartMaterials.dress(self, color, trim)


func wear() -> float:
	return 1.0 - clampf(hp / def.hp, 0.0, 1.0)


func show_hit() -> void:
	_flash = FLASH_TIME
	_overlay(PartMaterials.flash())
	set_process(true)


## Phủ vật liệu lên trên vật liệu gốc; null = bỏ phủ.
func tint(material: Material) -> void:
	_overlay(material)


func vanish() -> void:
	alive = false
	for s in _shapes:
		s.queue_free()
	_shapes.clear()
	queue_free()


func _process(delta: float) -> void:
	_flash -= delta
	if _flash <= 0.0:
		_overlay(PartMaterials.scorch(wear()))
		set_process(false)


func _overlay(material: Material) -> void:
	for m in _meshes:
		m.material_overlay = material


func _add_shape(host: CollisionObject3D, shape: Shape3D, local: Transform3D) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = transform * local
	node.set_meta(&"block", self)
	host.add_child(node)
	_shapes.append(node)
