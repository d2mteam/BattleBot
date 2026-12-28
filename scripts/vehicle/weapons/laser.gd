class_name Laser
extends Turret

## Tháp pháo laze: nạp một nhịp, quét tia liên tục, rồi nghỉ cho nguội. Tia xuyên qua khối
## đầu và đốt tiếp khối phía sau. Lúc đang quét thì nòng xoay chậm, né ngang là thoát được.
## Tháp cao hơn một ô nên bắn qua đầu các khối phía trước, bù lại to và dễ bị nhắm.

const CHARGE := 0.6
const BURN := 1.2
const TURN_IDLE := 3.0
const TURN_BURN := 0.7
const PIERCE := 0.35     ## khối thứ hai chịu chừng này phần sát thương
const COLOR := Color("4FC8FF")
const TUBE_FROM := -0.26   ## ống plasma giữa hai thanh ray, tính theo trục Z của nòng
const TUBE_TO := -1.14
const RAIL := 0.09         ## từ tim ống tới mặt trong thanh ray

enum { READY, CHARGING, BURNING, COOLING }

var _state := READY
var _left := 0.0
var _spark := 0.0
var _beam: MeshInstance3D
var _core: MeshInstance3D
var _orb: MeshInstance3D
var _light: OmniLight3D
var _arcs: Array[FxGlow.Zap] = []
var _flick := 0.0


func _init() -> void:
	turn_speed = TURN_IDLE
	dip = -0.8  # tháp cao nên phải cúi sâu mới bắn được địch đứng sát
	slide = 0.12
	climb = 0.0
	settle = 5.0


func tick(delta: float) -> void:
	if _beam == null:
		_build()
	track(delta)
	_left -= delta
	_crackle(delta)
	match _state:
		READY:
			if wants_fire():
				_enter(CHARGING, CHARGE)
		CHARGING:
			_orb.scale = Vector3.ONE * lerpf(1.0, 0.15, clampf(_left / CHARGE, 0.0, 1.0))
			if _left <= 0.0:
				_enter(BURNING, BURN)
				kick_back(-block.muzzle.global_basis.orthonormalized().z)
		BURNING:
			_burn(delta)
			if _left <= 0.0:
				# def.rate là phần thời gian tia bật, từ đó suy ra thời gian nghỉ.
				_enter(COOLING, BURN / def.rate - BURN - CHARGE)
		COOLING:
			if _left <= 0.0:
				_enter(READY, 0.0)


## Tia điện nhảy giữa hai thanh ray, vòng sáng quay nhanh dần theo mức nạp.
func _crackle(delta: float) -> void:
	var hot := _state == CHARGING or _state == BURNING
	block.spin.rotate_z(delta * (20.0 if hot else 2.0))
	_flick -= delta
	if _flick > 0.0:
		return
	_flick = 0.045 if hot else randf_range(0.1, 0.5)
	for i in _arcs.size():
		_arcs[i].visible = hot or (_state == READY and i == 0 and not _arcs[i].visible)
		var z := randf_range(TUBE_TO, TUBE_FROM)
		if i == 0:
			_arcs[i].strike(Vector3(0, 0.02, TUBE_FROM), Vector3(0, 0.02, TUBE_TO), 0.03, 0.05)
		else:
			_arcs[i].strike(Vector3(0, 0.02 + RAIL, z), Vector3(0, 0.02 - RAIL, z + randf_range(-0.2, 0.2)), 0.02, 0.2)


func _enter(state: int, seconds: float) -> void:
	_state = state
	_left = seconds
	turn_speed = TURN_BURN if state == BURNING else TURN_IDLE
	_orb.visible = state == CHARGING or state == BURNING
	_orb.scale = Vector3.ONE * (1.0 if state == BURNING else 0.15)
	_beam.visible = state == BURNING
	_core.visible = _beam.visible
	_light.visible = _orb.visible
	Sfx.hold(block.muzzle, &"laser", 1.0 if state == BURNING else 0.0)
	if _orb.visible:
		Sfx.play(car.get_parent(), &"laser_charge" if state == CHARGING else &"laser_start",
				block.muzzle.global_position)


func _burn(delta: float) -> void:
	var from := block.muzzle.global_position
	var dir := -block.muzzle.global_basis.orthonormalized().z
	var end := from + dir * def.reach
	var at := from
	var power := 1.0
	var burnt: Array[Block] = []
	var normal := -dir
	var struck := false
	# Tia bắt đầu bên trong một hình thì bỏ qua chính hình đó, nên cứ dò tiếp từ chỗ trúng.
	for step in 6:
		var ray := PhysicsRayQueryParameters3D.create(at, end,
				Vehicle.LAYER_WORLD | Vehicle.LAYER_CAR | Vehicle.LAYER_LOOSE, [car.get_rid()])
		var hit := car.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			break
		var foe := hit.collider as Vehicle
		var b := Block.from_shape(foe, hit.shape) if foe != null else null
		if not struck or b == null:
			normal = hit.normal
		struck = true
		if b == null:
			end = hit.position
			break
		if not b in burnt:
			foe.hurt(b, def.damage * power * delta, car)
			burnt.append(b)
			power = PIERCE
			if burnt.size() == 2:
				end = hit.position
				break
		at = hit.position + dir * 0.03
	_stretch(from.distance_to(end))
	_spark -= delta
	if struck and _spark <= 0.0:
		_spark = 0.06
		Fx.sparks(car.get_parent(), end, normal, 5, COLOR)


# ------------------------------------------------------------------ hình tia
func _stretch(length: float) -> void:
	var flicker := randf_range(0.8, 1.15)
	_beam.scale = Vector3(flicker, flicker, length)
	_core.scale = Vector3(1.0, 1.0, length)
	_beam.position.z = -length * 0.5
	_core.position.z = -length * 0.5


func _build() -> void:
	_beam = _rod(0.2, Color(COLOR.r * 0.7, COLOR.g * 0.7, COLOR.b * 0.9))
	_core = _rod(0.075, Color(1.6, 2.4, 3.0))
	_orb = MeshInstance3D.new()
	_orb.mesh = SphereMesh.new()
	(_orb.mesh as SphereMesh).radius = 0.13
	(_orb.mesh as SphereMesh).height = 0.26
	_orb.material_override = FxGlow.glow(Color(COLOR.r * 1.6, COLOR.g * 1.6, COLOR.b * 2.0))
	_light = OmniLight3D.new()
	_light.light_color = COLOR
	_light.light_energy = 4.0
	_light.omni_range = 5.0
	for node: Node3D in [_beam, _core, _orb, _light]:
		node.visible = false
		if node is GeometryInstance3D:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		block.muzzle.add_child(node)
	for i in 3:
		_arcs.append(FxGlow.Zap.new(COLOR))
		block.aim.add_child(_arcs[i])


## Thanh dài 1 m dọc trục Z, kéo giãn theo độ dài tia.
func _rod(width: float, color: Color) -> MeshInstance3D:
	var rod := MeshInstance3D.new()
	rod.mesh = BoxMesh.new()
	(rod.mesh as BoxMesh).size = Vector3(width, width, 1.0)
	rod.material_override = FxGlow.glow(color)
	return rod
