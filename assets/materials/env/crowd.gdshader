// Khán giả nhún nhảy, mỗi người một nhịp. Màu áo lấy từ màu của từng bản trong MultiMesh.
shader_type spatial;

uniform float hop = 0.32;

void vertex() {
	float beat = float(INSTANCE_ID) * 1.73;
	float wave = 0.55 + 0.45 * sin(TIME * 0.9 + MODEL_MATRIX[3].x * 0.25);  // sóng người chạy dọc khán đài
	VERTEX.y += abs(sin(TIME * (3.6 + fract(beat) * 1.6) + beat)) * hop * wave;
}

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * 1.25;
	ROUGHNESS = 0.8;
}
