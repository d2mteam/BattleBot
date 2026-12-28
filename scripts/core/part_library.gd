class_name PartLibrary
extends RefCounted

## Đọc mọi file .tres trong data/parts/. Thêm món mới = thả thêm file vào đó.

const FOLDER := "res://data/parts/"

static var _parts: Dictionary[StringName, PartDef] = {}


static func find(id: StringName) -> PartDef:
	_load_all()
	return _parts.get(id)


## Các món hiện trong bảng chọn, theo thứ tự.
static func palette() -> Array[PartDef]:
	_load_all()
	var out: Array[PartDef] = []
	for def: PartDef in _parts.values():
		if def.order >= 0:
			out.append(def)
	out.sort_custom(func(a: PartDef, b: PartDef) -> bool: return a.order < b.order)
	return out


static func _load_all() -> void:
	if not _parts.is_empty():
		return
	for file in ResourceLoader.list_directory(FOLDER):
		var def := load(FOLDER + file) as PartDef
		if def != null:
			_parts[def.id] = def
