class_name FxGlow
extends RefCounted

## Hiệu ứng rực sáng: lửa phun, tia điện, vệt tên lửa, lửa ống xả, pháo hoa, chữ bay.
## Phần nổ, tia lửa, khói thì ở Fx. Chạy headless thì các hàm ở đây không làm gì.
##
## Màu nhân lên quá 1.0 để ăn vào phần tỏa sáng (glow) của Environment.

const MAX_WORDS := 26
const FIRE: Array[Color] = [Color("FFF7C2"), Color("FFC93A"), Color("FF7A1A"), Color("D9301C"), Color("4A1E2A")]
const PARTY: Array[Color] = [Color("3D7BFF"), Color("FF5FB0"), Color("FFC233"), Color("36C46B"),
		Color("9B4DFF"), Color("FF7A1F"), Color("1FC8D6")]

static var _headless := DisplayServer.get_name() == "headless"
static var _paints: Dictionary[Color, StandardMaterial3D] = {}
static var _words := 0


# ------------------------------------------------------------------ gắn vào vũ khí, động cơ
## Luồng lửa phun theo -Z của `node`. Bật tắt bằng `emitting`.
static func flame(node: Node3D) -> GPUParticles3D:
	return _jet(node, 90, 0.5, 11.0, 9.0, 0.13, 5.5, FIRE, 1.7)


## Lửa ống xả của động cơ, phụt ra sau.
static func exhaust(node: Node3D, color: Color) -> GPUParticles3D:
	var hues: Array[Color] = [Color.WHITE, color.lightened(0.3), color, Color(color, 0.0)]
	var jet := _jet(node, 14, 0.22, 3.2, 10.0, 0.1, 0.35, hues, 2.2)
	if jet != null:
		jet.rotation = Vector3(0.5, PI, 0.0)
	return jet


## Vệt sáng kéo sau tên lửa. Khi tên lửa mất thì gọi let_go() để vệt tan dần.
static func trail(node: Node3D, color: Color) -> GPUParticles3D:
	var hues: Array[Color] = [Color.WHITE, Color("FFD23F"), color, Color(color.darkened(0.5), 0.0)]
	var jet := _jet(node, 46, 0.55, 0.6, 25.0, 0.13, 0.5, hues, 1.9)
	if jet != null:
		jet.emitting = true
	return jet


static func let_go(jet: GPUParticles3D, world: Node) -> void:
	if not is_instance_valid(jet) or not world.is_inside_tree():
		return
	jet.reparent(world)
	jet.emitting = false
	world.get_tree().create_timer(jet.lifetime + 0.1).timeout.connect(jet.queue_free)


static func _jet(node: Node3D, amount: int, life: float, speed: float, spread: float, size: float,
		grow: float, hues: Array[Color], bright: float) -> GPUParticles3D:
	if _headless:
		return null
	var move := ParticleProcessMaterial.new()
	move.direction = Vector3.FORWARD
	move.spread = spread
	move.initial_velocity_min = speed * 0.8
	move.initial_velocity_max = speed * 1.15
	move.gravity = Vector3(0, 1.6, 0)
	move.scale_min = size * 0.7
	move.scale_max = size * 1.3
	var swell := Curve.new()
	swell.max_value = maxf(1.0, grow)
	swell.add_point(Vector2(0, 1))
	swell.add_point(Vector2(1, grow))
	move.scale_curve = CurveTexture.new()
	move.scale_curve.curve = swell
	move.color_ramp = _ramp(hues)
	var jet := GPUParticles3D.new()
	jet.process_material = move
	jet.amount = amount
	jet.lifetime = life
	jet.local_coords = false
	jet.emitting = false
	jet.draw_pass_1 = _blob(bright)
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jet.visibility_aabb = AABB(Vector3.ONE * -8.0, Vector3.ONE * 16.0)
	node.add_child(jet)
	return jet


# ------------------------------------------------------------------ một lần rồi thôi
## Tia sét ngoằn ngoèo nối hai điểm.
static func bolt(world: Node, from: Vector3, to: Vector3, color: Color, width := 0.05) -> void:
	if _headless or not is_instance_valid(world) or not world.is_inside_tree():
		return
	var zap := Zap.new(color)
	zap.top_level = true
	world.add_child(zap)
	zap.strike(from, to, width, 0.22)
	var tween := zap.create_tween()
	for i in 3:
		tween.tween_interval(0.045)
		tween.tween_callback(zap.strike.bind(from, to, width * (0.8 - i * 0.2), 0.22))
	tween.tween_callback(zap.queue_free)


## Chữ hoặc số nảy lên rồi tan.
static func word(world: Node, at: Vector3, text: String, color: Color, size := 1.0) -> void:
	if _headless or _words >= MAX_WORDS or not is_instance_valid(world) or not world.is_inside_tree():
		return
	_words += 1
	var tag := Label3D.new()
	tag.text = text
	tag.font = UiStyle.title_font()
	tag.font_size = 96
	tag.outline_size = 30
	tag.modulate = color
	tag.outline_modulate = Color(UiStyle.INK, 0.95)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.fixed_size = true  # đứng xa hay gần chữ vẫn to như nhau
	tag.pixel_size = 0.00055 * size
	tag.top_level = true
	tag.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	tag.tree_exited.connect(func() -> void: _words -= 1)
	world.add_child(tag)
	tag.global_position = at + Vector3(randf_range(-0.25, 0.25), 0.4, randf_range(-0.25, 0.25))
	tag.scale = Vector3.ONE * 0.3
	var tween := tag.create_tween().set_parallel()
	tween.tween_property(tag, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(tag, "global_position:y", tag.global_position.y + 1.1, 0.85).set_ease(Tween.EASE_OUT)
	for part: String in ["modulate:a", "outline_modulate:a"]:
		tween.tween_property(tag, part, 0.0, 0.3).set_delay(0.55)
	tween.chain().tween_callback(tag.queue_free)


## Pháo giấy nhiều màu phụt lên từ `at`.
static func confetti(world: Node, at: Vector3) -> void:
	var paper := QuadMesh.new()
	paper.size = Vector2(0.16, 0.1)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	paper.material = paint
	var move := _burst(PARTY, 11.0, 24.0, Vector3(0, -5.0, 0))
	move.damping_min = 2.0
	move.damping_max = 4.0
	move.particle_flag_rotate_y = true
	move.angle_max = 360.0
	move.angular_velocity_min = -500.0
	move.angular_velocity_max = 500.0
	_pop(world, at, paper, move, 130, 4.0)


## Pháo hoa nổ tròn trên trời.
static func firework(world: Node, at: Vector3, color: Color) -> void:
	var hues: Array[Color] = [color, color.lightened(0.5)]
	var move := _burst(hues, 9.0, 180.0, Vector3(0, -3.5, 0))
	move.damping_min = 5.0
	move.damping_max = 7.0
	move.scale_min = 0.12
	move.scale_max = 0.24
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(0.6, 0.8))
	shrink.add_point(Vector2(1, 0))
	move.scale_curve = CurveTexture.new()
	move.scale_curve.curve = shrink
	_pop(world, at, _blob(2.6), move, 90, 1.5)


static func _burst(hues: Array[Color], speed: float, spread: float, fall: Vector3) -> ParticleProcessMaterial:
	var move := ParticleProcessMaterial.new()
	move.direction = Vector3.UP
	move.spread = spread
	move.initial_velocity_min = speed * 0.55
	move.initial_velocity_max = speed
	move.gravity = fall
	move.color_initial_ramp = _ramp(hues, true)
	return move


static func _pop(world: Node, at: Vector3, mesh: Mesh, move: ParticleProcessMaterial, amount: int, life: float) -> void:
	if _headless or not is_instance_valid(world) or not world.is_inside_tree():
		return
	var puff := GPUParticles3D.new()
	puff.process_material = move
	puff.draw_pass_1 = mesh
	puff.amount = amount
	puff.lifetime = life
	puff.one_shot = true
	puff.explosiveness = 0.96
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.visibility_aabb = AABB(Vector3.ONE * -16.0, Vector3.ONE * 32.0)
	puff.finished.connect(puff.queue_free)
	world.add_child(puff)
	puff.global_position = at
	puff.emitting = true


# ------------------------------------------------------------------ vật liệu dùng chung
## Vật liệu tự sáng; `color` có thể vượt 1.0.
static func glow(color: Color) -> StandardMaterial3D:
	if not _paints.has(color):
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		paint.albedo_color = color
		_paints[color] = paint
	return _paints[color]


static func _blob(bright: float) -> Mesh:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = Color(bright, bright, bright)
	var ball := SphereMesh.new()
	ball.radial_segments = 8
	ball.rings = 4
	ball.material = paint
	return ball


static func _ramp(hues: Array[Color], steps := false) -> GradientTexture1D:
	var band := Gradient.new()
	var marks := PackedFloat32Array()
	for i in hues.size():
		marks.append(float(i) / (hues.size() if steps else maxi(1, hues.size() - 1)))
	band.offsets = marks
	band.colors = PackedColorArray(hues)
	if steps:
		band.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var strip := GradientTexture1D.new()
	strip.gradient = band
	return strip


## Tia điện: hai dải chéo nhau chạy gấp khúc. Gọi strike() lần nữa để tia giật sang hình khác.
class Zap extends MeshInstance3D:
	var _paint: Color

	func _init(color: Color) -> void:
		_paint = Color(color.r * 2.6, color.g * 2.6, color.b * 2.6)
		mesh = ImmediateMesh.new()
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	## Hai điểm tính theo hệ của node này. `wild`: lệch ra bao nhiêu so với đường thẳng.
	func strike(from: Vector3, to: Vector3, width: float, wild: float) -> void:
		var path := to - from
		var steps := clampi(int(path.length() / 0.14), 4, 24)
		var ahead := path.normalized()
		var side := ahead.cross(Vector3.UP if absf(ahead.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(ahead)
		var joints := PackedVector3Array()
		for i in steps + 1:
			var bend := wild * minf(1.0, path.length()) * float(i > 0 and i < steps)
			joints.append(from + path * i / steps + (side * randf_range(-1, 1) + up * randf_range(-1, 1)) * bend)
		var ink := mesh as ImmediateMesh
		ink.clear_surfaces()
		for way: Vector3 in [side, up]:
			ink.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, FxGlow.glow(_paint))
			for p in joints:
				ink.surface_add_vertex(p + way * width * 0.5)
				ink.surface_add_vertex(p - way * width * 0.5)
			ink.surface_end()
