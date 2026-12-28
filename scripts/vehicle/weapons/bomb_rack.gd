class_name BombRack
extends Weapon

## Giá bom dùng một lần: ném cả quả bom về phía mục tiêu theo đường vòng cung.
## Bom bị phá khi còn trên xe thì Vehicle cho nổ tại chỗ.


const FUSE := 0.7


func tick(_delta: float) -> void:
	if not car.take_bomb_turn():
		return
	var from := block.middle() + Vector3.UP * 0.35
	var to := from - car.global_basis.z * 6.0
	var lead := Vector3.ZERO
	if car.has_aim:
		to = car.aim_point
		lead = car.target.linear_velocity
	var gap := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var time := clampf(gap.length() / 9.0, 0.45, 1.1)
	var velocity := gap / time + Vector3(lead.x, 0.0, lead.z) * 0.8
	velocity = velocity.limit_length(16.0)
	velocity.y = (to.y - from.y) / time + 0.5 * 9.8 * time
	var look := def.model.instantiate() as Node3D
	PartMaterials.dress(look, car.color, car.trim)
	look.find_child("Body", true, false).free()  # giá đỡ ở lại, chỉ quả bom bay
	BombShell.launch(car, def, from, velocity, look, 0.2, FUSE)
	Sfx.play(car.get_parent(), &"bomb_throw", from)
	car.release(block)
