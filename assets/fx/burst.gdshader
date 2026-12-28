// Shader chung cho mọi hiệu ứng trong scripts/game/fx.gd.
//
// Mỗi hiệu ứng là MỘT mesh gồm nhiều mảnh rời. Đỉnh của mảnh mang sẵn vận tốc, tuổi
// thọ, loại... nên GPU tự tính đường bay; script chỉ đẩy "tuổi" của cả hiệu ứng.
//
// Mọi thứ đều đặc, không trong suốt: mảnh biến mất bằng cách co nhỏ lại. Hợp với xe
// low-poly, không phải sắp xếp lớp trong suốt, và không tạo màn khói xám che trận đấu.
shader_type spatial;
render_mode skip_vertex_transform, diffuse_lambert_wrap, specular_disabled;

// x: tuổi (giây), y: cỡ, z: số mảnh được hiện, w: hạt giống ngẫu nhiên
instance uniform vec4 fx = vec4(0.0, 1.0, 999.0, 0.0);
instance uniform vec4 tint : source_color = vec4(1.0);
// Độ cao mặt đất, để mảnh vỡ nảy lên và vòng sáng nằm sát nền.
instance uniform float floor_y = -10000.0;

// Mỗi hàng là một dải màu theo tuổi của mảnh; alpha = độ tự phát sáng.
uniform sampler2D ramp : source_color, filter_linear, repeat_disable;
uniform float ramp_rows = 1.0;
uniform float glow = 1.5;

const int BLOB = 0;    // cục lửa, khói, bụi
const int STREAK = 1;  // tia lửa, kéo dài theo hướng bay
const int CHUNK = 2;   // mảnh vỡ, rơi và nảy trên nền
const int FLASH = 3;   // chớp sáng đứng yên
const int RING = 4;    // vòng lan trên mặt đất
const int BEAM = 5;    // vệt đạn

// x: tuổi 0..1, y: hàng màu, z: mức nhuộm theo tint, w: mép mảnh nguội hơn tâm bao nhiêu
varying vec4 look;

mat3 turn(vec3 axis, float a) {
	float s = sin(a);
	float c = cos(a);
	vec3 k = axis * (1.0 - c);
	return mat3(
			vec3(c + axis.x * k.x, axis.y * k.x + axis.z * s, axis.z * k.x - axis.y * s),
			vec3(axis.x * k.y - axis.z * s, c + axis.y * k.y, axis.z * k.y + axis.x * s),
			vec3(axis.x * k.z + axis.y * s, axis.y * k.z - axis.x * s, c + axis.z * k.z));
}

// Phồng nhanh, hơi quá cỡ một chút rồi co dần về 0.
float puff(float u, float grow, float hold) {
	float a = min(u / grow, 1.0) - 1.0;
	float b = clamp((u - hold) / (1.0 - hold), 0.0, 1.0);
	return max(1.0 + 2.7 * a * a * a + 1.7 * a * a, 0.0) * (1.0 - b * b);
}

void vertex() {
	int kind = int(CUSTOM2.w + 0.5);
	float t = fx.x - INSTANCE_CUSTOM.x;
	if (INSTANCE_CUSTOM.y > 0.0) {
		// Khói liên tục (MultiMesh): mỗi cụm có mốc giờ riêng, lặp lại theo chu kỳ.
		t = mod(t, INSTANCE_CUSTOM.y);
	}
	t -= CUSTOM2.x;
	float u = t / CUSTOM2.y;

	mat3 body = mat3(MODEL_MATRIX);
	vec3 origin = MODEL_MATRIX[3].xyz;
	float size = fx.y;
	float dice = fract(sin(UV.x * 12.9898 + fx.w * 78.233 + INSTANCE_CUSTOM.z) * 43758.5453);

	vec3 vel = body * CUSTOM0.xyz * size * mix(0.8, 1.2, dice);
	float drag = CUSTOM0.w;
	float gravity = CUSTOM1.w;
	float slow = exp(-drag * t);
	float run = drag > 0.001 ? (1.0 - slow) / drag : t;

	vec3 start = origin + body * CUSTOM1.xyz * size;
	vec3 p = start + vel * run - vec3(0.0, 0.5 * gravity * t * t, 0.0);
	vec3 v = VERTEX * size;
	vec3 n = NORMAL;
	look = vec4(u, UV.y, UV2.x, 0.0);

	if (t < 0.0 || u >= 1.0 || UV.x >= fx.z) {
		p = origin; // dồn cả mảnh vào một điểm = không vẽ
	} else if (kind == BLOB) {
		vec3 axis = normalize(vec3(CUSTOM0.z, 0.6, -CUSTOM0.x) + 0.01);
		mat3 r = turn(axis, CUSTOM2.z * run + dice * 6.283);
		p += r * v * puff(u, 0.28, 0.4) * mix(0.85, 1.15, fract(dice * 7.0));
		n = r * n;
		look.w = UV2.y;
	} else if (kind == STREAK) {
		vec3 now = vel * slow - vec3(0.0, gravity * t, 0.0);
		vec3 along = normalize(now + vec3(0.0, 0.0001, 0.0));
		vec3 side = normalize(cross(along, abs(along.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		vec3 up = cross(side, along);
		p += (side * v.x + up * v.y) * (1.0 - u * u) + along * v.z * (1.0 - 0.6 * u);
	} else if (kind == CHUNK) {
		float fall = max(start.y - 0.5 * length(VERTEX) * size - floor_y, 0.0);
		float hit = (vel.y + sqrt(vel.y * vel.y + 2.0 * gravity * fall)) / gravity;
		float air = min(t, hit);
		float late = max(t - hit, 0.0);
		// Chạm đất: nảy một lần rồi nằm yên.
		float hop = 0.38 * (gravity * hit - vel.y);
		float rest = min(late, 2.0 * hop / gravity);
		p = start + vec3(vel.x, 0.0, vel.z) * (air + 0.45 * rest);
		p.y += vel.y * air - 0.5 * gravity * air * air + hop * rest - 0.5 * gravity * rest * rest;
		vec3 axis = normalize(vec3(CUSTOM0.z, 0.35, -CUSTOM0.x) + 0.01);
		mat3 r = turn(axis, CUSTOM2.z * (air + 0.5 * rest) + dice * 6.283);
		p += r * v * (1.0 - smoothstep(0.7, 1.0, u));
		n = r * n;
	} else if (kind == FLASH) {
		p += body * v * mix(0.75, 1.1, sqrt(u)) * (1.0 - u * u * u);
		look.x = clamp(u * 0.6 + UV2.y, 0.0, 1.0);
	} else if (kind == RING) {
		float open = 1.0 - pow(1.0 - u, 3.0);
		float wide = CUSTOM1.x * size * (1.0 - u);
		float r = mix(0.2, 1.0, open) * CUSTOM1.y * size + VERTEX.y * wide;
		p = vec3(origin.x + VERTEX.x * r, floor_y + 0.02 + (1.0 - abs(VERTEX.y)) * wide * 0.5,
				origin.z + VERTEX.z * r);
	} else { // BEAM: đuôi đuổi theo đầu đạn dọc trục -Z của node
		float tail = smoothstep(0.1, 1.0, u);
		float head = min(0.45 + u * 2.2, 1.0);
		vec3 centre = origin + body * vec3(0.0, 0.0, -mix(tail, head, VERTEX.z));
		p = centre + body * vec3(v.xy * (1.0 - 0.5 * u), 0.0);
	}

	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
}

void fragment() {
	// Mặt nghiêng khỏi camera lấy màu "nguội" hơn: mỗi mặt phẳng ra một tông, kiểu low-poly.
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float x = clamp(look.x + edge * look.w, 0.0, 1.0);
	vec4 c = textureLod(ramp, vec2(x, (look.y + 0.5) / ramp_rows), 0.0);
	vec3 colour = c.rgb * mix(vec3(1.0), tint.rgb, look.z);
	ALBEDO = colour * (1.0 - c.a);
	EMISSION = colour * c.a * glow;
	ROUGHNESS = 1.0;
}
