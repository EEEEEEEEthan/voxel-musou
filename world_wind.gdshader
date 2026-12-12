shader_type spatial;
render_mode unshaded, world_vertex_coords;

uniform float clock;
uniform bool snow;

void vertex() {
	// 整个战场的旗、火、烟、飞灰共用一个批次，不在 CPU 上逐粒更新。
	vec4 fx = INSTANCE_CUSTOM;
	vec3 p = MODEL_MATRIX[3].xyz;
	float phase = fx.z;
	if (fx.x < 0.5) {
		// 顶边缝在横杆上；相邻色块按同一世界坐标变形。
		float drop = max(0.0, fx.y - VERTEX.y);
		float wave = sin(clock * 3.7 + phase - drop * 1.5);
		VERTEX.x += drop * (0.19 + 0.075 * sin(clock * 2.3 + phase - drop));
		VERTEX.z += drop * (0.09 + 0.085 * wave);
		COLOR.rgb *= 0.92 + 0.12 * wave;
	} else if (fx.x < 1.5) {
		float flicker = sin(clock * 10.0 + phase) + sin(clock * 17.0 + phase * 3.0);
		float height = max(0.0, VERTEX.y - fx.y);
		VERTEX.y += height * flicker * 0.19;
		VERTEX.x += height * (0.16 + 0.12 * sin(clock * 8.0 + phase));
	} else if (fx.x < 2.5) {
		float age = fract(clock * 0.085 + phase);
		VERTEX = p + (VERTEX - p) * (0.15 + sin(age * PI));
		VERTEX += vec3(age * age * 7.0 + sin(age * 9.0 + phase * 23.0),
			age * 15.0, sin(age * 8.0 + phase * 31.0)) * fx.y;
		COLOR.rgb = mix(COLOR.rgb, vec3(0.72, 0.66, 0.63), age * 0.76);
	} else if (fx.x < 3.5) {
		vec3 center = vec3(mod(clock * fx.y + p.x + 50.0, 100.0) - 50.0,
			mod(p.y - clock * (snow ? 1.8 : 0.65), 15.0), p.z + sin(clock + phase) * 0.8);
		// 跟随镜头接近时收小，避免飞灰遮住角色。
		VERTEX = center + (VERTEX - p) * smoothstep(1.0, 6.0, distance(CAMERA_POSITION_WORLD, center));
	} else {
		float age = fract(clock * 0.55 + phase);
		VERTEX = p + (VERTEX - p) * (1.0 - age);
		VERTEX += vec3(age * age * 2.6 + sin(age * 6.0 + phase * 15.0) * 0.35,
			age * 4.8, cos(age * 4.0 + phase * 30.0) * 0.5) * fx.y;
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
}
