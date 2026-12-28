class_name PartMaterials
extends RefCounted
## Khoác vật liệu cho linh kiện và cấp các lớp phủ hiệu ứng (trúng đạn, cháy sém, rời xe).
## Mọi vật liệu ở đây đều DÙNG CHUNG: một trận có khoảng 80 khối, nếu mỗi khối giữ một bản
## riêng thì GPU không gộp được lệnh vẽ. Đừng sửa thuộc tính của vật liệu trả về.

const DIR: String = "res://assets/materials/parts/"
const TEAM: StringName = &"team"
## Tên vật liệu trong file GLB; tên lạ thì giữ nguyên vật liệu gốc.
const NAMES: Array[StringName] = [
	TEAM, &"steel", &"dark", &"rubber", &"yellow",
	&"orange", &"red", &"brass", &"glass", &"lamp",
]

## Hai màu này đổi theo màu viền người chơi chọn.
const TRIMS: Array[StringName] = [&"yellow", &"orange"]

const SCORCH_STEPS: int = 3
## Vượt số này là do kéo bảng chọn màu; lúc đó mới dọn các màu trung gian không ai dùng.
const MAX_TEAM_COLORS: int = 16

const SOOT: String = "res://assets/textures/parts/soot.jpg"

## Muội lan dần từ các đốm: `amount` hạ ngưỡng của ảnh nhiễu. Lấy tọa độ theo vật thể để
## vết cháy quay cùng bánh xe thay vì trượt trên mặt lốp.
const SCORCH_CODE: String = "
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;
uniform sampler2D soot : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float amount = 0.5;
uniform float max_alpha = 0.8;
varying vec3 pos;
varying vec3 weight;
void vertex() {
	pos = VERTEX * 1.3 + 0.37;
	weight = pow(abs(NORMAL), vec3(4.0));
	weight /= weight.x + weight.y + weight.z;
}
void fragment() {
	float n = texture(soot, pos.zy).r * weight.x
			+ texture(soot, pos.xz).r * weight.y
			+ texture(soot, pos.xy).r * weight.z;
	float edge = 1.0 - amount;
	ALBEDO = vec3(0.010, 0.008, 0.007);
	ALPHA = smoothstep(edge - 0.22, edge + 0.22, n) * max_alpha;
}
"

## Nhấp nháy bằng TIME của shader nên không cần script nào chạy mỗi khung hình.
const ORPHAN_CODE: String = "
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;
uniform vec3 tint : source_color = vec3(1.0, 0.05, 0.03);
void fragment() {
	float beat = 0.5 + 0.5 * sin(TIME * 7.0);
	ALBEDO = tint * (1.0 + beat);
	ALPHA = mix(0.30, 0.80, beat);
}
"

static var _shared: Dictionary[StringName, Material] = {}
static var _teams: Dictionary[int, StandardMaterial3D] = {}
static var _scorch_shader: Shader = null


## Gắn vật liệu cho mọi MeshInstance3D từ `root` trở xuống. Gọi lại với màu khác để đổi màu.
## Không đưa màu viền thì giữ vàng và cam như trong mô hình.
static func dress(root: Node3D, team_color: Color, trim_color := Color.TRANSPARENT) -> void:
	for mi: MeshInstance3D in _meshes(root):
		if mi.mesh == null:
			continue
		for i: int in mi.mesh.get_surface_count():
			var source: Material = mi.mesh.surface_get_material(i)
			if source == null:
				continue
			var name := StringName(source.resource_name)
			if name == TEAM:
				mi.set_surface_override_material(i, _team(team_color))
			elif name in TRIMS and trim_color.a > 0.0:
				mi.set_surface_override_material(i, _team(trim_color))
			elif name in NAMES:
				mi.set_surface_override_material(i, _base(name))


## Bóng mờ xem trước chỗ đặt: xanh lá là đặt được, đỏ là không.
static func apply_ghost(root: Node3D, ok: bool) -> void:
	var ghost: Material = _ghost(ok)
	for mi: MeshInstance3D in _meshes(root):
		mi.material_override = ghost


static func clear_override(root: Node3D) -> void:
	for mi: MeshInstance3D in _meshes(root):
		mi.material_override = null


## Lớp phủ trắng, gắn vào material_overlay khoảng 0.08 s khi khối trúng đòn.
static func flash() -> Material:
	if not _shared.has(&"_flash"):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1.5, 1.45, 1.35, 0.8) # trên 1.0 để tone mapping không kéo về xám
		_shared[&"_flash"] = m
	return _shared[&"_flash"]


## `level` là mức hư hại 0..1. Dưới 0.25 trả về null, sau đó đậm dần qua 3 nấc.
static func scorch(level: float) -> Material:
	var step: int = clampi(int(level * 4.0), 0, SCORCH_STEPS) # ngưỡng 0.25, 0.5, 0.75
	if step == 0:
		return null
	var key := StringName("_scorch%d" % step)
	if not _shared.has(key):
		if _scorch_shader == null:
			_scorch_shader = Shader.new()
			_scorch_shader.code = SCORCH_CODE
		var t: float = float(step - 1) / (SCORCH_STEPS - 1)
		var m := ShaderMaterial.new()
		m.shader = _scorch_shader
		m.set_shader_parameter(&"soot", load(SOOT))
		m.set_shader_parameter(&"amount", lerpf(0.42, 0.85, t))
		m.set_shader_parameter(&"max_alpha", lerpf(0.62, 0.88, t))
		_shared[key] = m
	return _shared[key]


## Lớp phủ đỏ nhấp nháy cho khối chưa nối vào xe.
static func orphan() -> Material:
	if not _shared.has(&"_orphan"):
		var m := ShaderMaterial.new()
		m.shader = Shader.new()
		m.shader.code = ORPHAN_CODE
		_shared[&"_orphan"] = m
	return _shared[&"_orphan"]


static func _meshes(root: Node3D) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		found.append(root)
	# owned = false: node được thêm bằng code không có owner nhưng vẫn phải khoác vật liệu
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		found.append(node as MeshInstance3D)
	return found


## Nạp lúc cần chứ không preload: lần `--import` đầu tiên file .tres có thể chưa sẵn sàng.
static func _base(name: StringName) -> Material:
	if not _shared.has(name):
		_shared[name] = load(DIR + name + ".tres") as Material
	return _shared[name]


static func _team(color: Color) -> StandardMaterial3D:
	var key: int = color.to_rgba32()
	if not _teams.has(key):
		if _teams.size() >= MAX_TEAM_COLORS:
			_drop_unused_teams()
		var m := _base(TEAM).duplicate() as StandardMaterial3D
		m.albedo_color = Color(color, 1.0)
		_teams[key] = m
	return _teams[key]


## Thả từng vật liệu ra, cái nào vẫn còn khối giữ thì cất lại. Không được bỏ vật liệu đang
## dùng: khi đó node giữ tham chiếu cuối và engine báo lỗi "material is null" lúc xóa node.
static func _drop_unused_teams() -> void:
	for key: int in _teams.keys():
		var held: WeakRef = weakref(_teams[key])
		_teams.erase(key)
		var in_use := held.get_ref() as StandardMaterial3D
		if in_use != null:
			_teams[key] = in_use


static func _ghost(ok: bool) -> Material:
	var key: StringName = &"_ghost_ok" if ok else &"_ghost_bad"
	if not _shared.has(key):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.25, 1.0, 0.45, 0.45) if ok else Color(1.0, 0.16, 0.12, 0.6)
		m.emission_enabled = true
		m.emission = Color(m.albedo_color, 1.0)
		m.emission_energy_multiplier = 0.45
		m.roughness = 0.6
		# Bóng đỏ thường nằm trùng khít lên khối đã có; phình ra 6 mm để hai mặt khỏi nhấp nháy.
		m.grow = true
		m.grow_amount = 0.006
		_shared[key] = m
	return _shared[key]
