class_name Weapon
extends RefCounted

## Vũ khí gắn với một khối. Xe gọi tick() mỗi nhịp vật lý.

var car: Vehicle
var block: Block
var def: PartDef
## Đang đánh trúng địch ở cự ly gần (máy lái dựa vào đây để biết đừng lùi ra).
var busy := false


static func create(p_car: Vehicle, p_block: Block) -> Weapon:
	var w: Weapon
	match p_block.def.kind:
		PartDef.Kind.GUN:
			w = MachineGun.new()
		PartDef.Kind.CANNON:
			w = Cannon.new()
		PartDef.Kind.LASER:
			w = Laser.new()
		PartDef.Kind.SAW:
			w = GearSaw.new()
		PartDef.Kind.BOMB:
			w = BombRack.new()
		PartDef.Kind.ROCKET:
			w = RocketPod.new()
		PartDef.Kind.FLAME:
			w = Flamer.new()
		PartDef.Kind.TESLA:
			w = Tesla.new()
		PartDef.Kind.PUNCH:
			w = Punch.new()
		PartDef.Kind.MINE:
			w = MineLayer.new()
		_:
			return null
	w.car = p_car
	w.block = p_block
	w.def = p_block.def
	return w


func tick(_delta: float) -> void:
	pass
