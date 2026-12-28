class_name PartIcons
extends Node

## Chụp từng khối thành ảnh nhỏ cho bảng chọn trong xưởng.
## Chụp thẳng từ mô hình của game nên sửa mô hình là ảnh tự đổi theo.

const MATERIALS := "res://scripts/game/part_materials.gd"
const TEAM_COLOR := Color("3D7BFF")
## Nhìn từ phía trước bên phải, hơi cao (đầu xe hướng -Z).
const VIEW_FROM := Vector3(1.0, 0.72, -1.15)
const FILL := 0.96


## Trả về {id: ImageTexture}. Gọi bằng await, sau khi đã thêm nút này vào cây cảnh.
func render(parts: Array[PartDef], size := 160) -> Dictionary:
	var icons := {}
	# Chạy --headless thì không có gì để chụp; thẻ khối vẫn dùng được khi thiếu ảnh.
	if DisplayServer.get_name() == "headless":
		return icons
	var studio := _build_studio(size * 2)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.basis = Basis.looking_at(-VIEW_FROM)
	studio.add_child(camera)
	add_child(studio)
	for part in parts:
		if not part.model:
			continue
		var model := part.model.instantiate()
		studio.add_child(model)
		_dress(model)
		_aim(camera, model)
		studio.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var image := studio.get_texture().get_image()
		# Chụp to gấp đôi rồi thu lại cho viền mịn.
		image.shrink_x2()
		image.generate_mipmaps()
		icons[part.id] = ImageTexture.create_from_image(image)
		model.free()
	studio.queue_free()
	return icons


func _build_studio(size: int) -> SubViewport:
	var studio := SubViewport.new()
	studio.size = Vector2i(size, size)
	studio.own_world_3d = true
	studio.transparent_bg = true
	studio.msaa_3d = Viewport.MSAA_4X
	studio.render_target_update_mode = SubViewport.UPDATE_DISABLED

	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("C9D6F2")
	env.ambient_light_energy = 0.32
	# Kim loại cần có gì đó để phản chiếu, không thì đen kịt.
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment = env
	studio.add_child(world)

	studio.add_child(_lamp(Vector3(0.25, 1.0, -0.9), 0.85, Color("FFF6E6")))
	# Đèn viền từ phía sau tách khối tối màu ra khỏi nền thẻ cũng tối.
	studio.add_child(_lamp(Vector3(0.6, 0.5, 1.0), 0.6, Color("BFD4FF")))
	return studio


func _lamp(from: Vector3, energy: float, color: Color) -> DirectionalLight3D:
	var lamp := DirectionalLight3D.new()
	lamp.basis = Basis.looking_at(-from)
	lamp.light_energy = energy
	lamp.light_color = color
	return lamp


func _dress(model: Node) -> void:
	if ResourceLoader.exists(MATERIALS):
		load(MATERIALS).dress(model, TEAM_COLOR)


## Đặt camera sao cho mô hình vừa khít khung. Đo theo từng đỉnh vì hộp bao của bánh xe rộng hơn hình thật nhiều.
func _aim(camera: Camera3D, model: Node) -> void:
	var to_view := camera.basis.inverse()
	var low := Vector3.INF
	var high := -Vector3.INF
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not node.mesh:
			continue
		var place := Transform3D(to_view, Vector3.ZERO) * node.global_transform
		for surface in node.mesh.get_surface_count():
			var points: PackedVector3Array = node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for point in place * points:
				low = low.min(point)
				high = high.max(point)
	if not low.is_finite():
		return
	var span := high - low
	var center := (low + high) / 2.0
	camera.size = maxf(maxf(span.x, span.y), 0.01) / FILL
	camera.position = camera.basis * Vector3(center.x, center.y, high.z + 1.0)
	camera.far = span.z + 2.0
