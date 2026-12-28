extends Node3D

## Đèn sân khấu: bốn cột sáng ở góc sân quét qua lại. Chỉ để trang trí.

const COLORS: Array[Color] = [Color("26CCFF"), Color("FF3D9E"), Color("FFC233"), Color("9B4DFF")]
const CORNER := 15.5
const HEIGHT := 8.5

var _lamps: Array[SpotLight3D] = []
var _clock := 0.0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	for i in 4:
		var lamp := SpotLight3D.new()
		lamp.light_color = COLORS[i]
		lamp.light_energy = 26.0
		lamp.light_specular = 0.4
		lamp.spot_range = 32.0
		lamp.spot_angle = 11.0
		lamp.spot_angle_attenuation = 0.6
		lamp.position = Vector3(CORNER if i % 2 == 0 else -CORNER, HEIGHT, CORNER if i < 2 else -CORNER)
		add_child(lamp)
		var beam := MeshInstance3D.new()
		beam.mesh = CylinderMesh.new()
		(beam.mesh as CylinderMesh).top_radius = 0.12
		(beam.mesh as CylinderMesh).bottom_radius = 1.5
		(beam.mesh as CylinderMesh).height = 9.0
		(beam.mesh as CylinderMesh).cap_top = false
		(beam.mesh as CylinderMesh).cap_bottom = false
		beam.material_override = _haze(COLORS[i])
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.rotation.x = PI * 0.5
		beam.position.z = -4.5
		lamp.add_child(beam)
		_lamps.append(lamp)


func _process(delta: float) -> void:
	_clock += delta
	for i in _lamps.size():
		var turn := _clock * (0.5 + i * 0.07) + i * 1.6
		var spot := Vector3(sin(turn) * 9.0, 0.0, cos(turn * 0.8) * 9.0)
		_lamps[i].look_at(global_transform * spot)


## Cột sáng mờ dần về phía mặt đất.
func _haze(color: Color) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = "
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color;
void fragment() {
	float rim = abs(dot(normalize(NORMAL), VIEW));
	ALBEDO = tint;
	ALPHA = pow(1.0 - UV.y * 2.0 * step(UV.y, 0.5), 2.0) * rim * rim * 0.2;
}
"
	paint.set_shader_parameter(&"tint", color)
	return paint
