class_name Cannon
extends Turret

## Đại bác: bắn chậm, đạn bay cầu vồng rồi nổ lan. Giật mạnh tới mức đẩy lùi cả xe,
## nên xe nhẹ gắn đại bác sẽ mất đà mỗi lần bắn. Nổ quá gần thì xe mình cũng dính.

const SPEED := 24.0
const BALL := 0.12

var _wait := 0.0


func _init() -> void:
	turn_speed = 1.8
	slide = 0.24
	climb = 0.09
	settle = 4.0


func tick(delta: float) -> void:
	_wait -= delta
	track(delta)
	if wants_fire() and _wait <= 0.0:
		_wait = 1.0 / def.rate
		_fire()


func aim_at() -> Vector3:
	var time := block.aim.global_position.distance_to(car.aim_point) / SPEED
	var lead := car.target.linear_velocity * time
	return car.aim_point + Vector3(lead.x, 4.9 * time * time, lead.z)


func _fire() -> void:
	var from := block.muzzle.global_position
	var dir := -block.muzzle.global_basis.orthonormalized().z
	BombShell.launch(car, def, from, dir * SPEED + car.linear_velocity, _make_ball(), BALL, 0.0)
	Fx.muzzle(block.muzzle)
	Fx.dust(car.get_parent(), from, 1.6)
	Sfx.play(car.get_parent(), &"cannon", from)
	kick_back(dir)


func _make_ball() -> Node3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("2A2D35")
	paint.emission_enabled = true
	paint.emission = Color("FF7A2F")
	paint.emission_energy_multiplier = 1.6  # nóng đỏ cho dễ thấy khi đang bay
	var ball := MeshInstance3D.new()
	ball.mesh = SphereMesh.new()
	(ball.mesh as SphereMesh).radius = BALL
	(ball.mesh as SphereMesh).height = BALL * 2.0
	ball.material_override = paint
	return ball
