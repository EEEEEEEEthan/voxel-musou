shader_type sky;

uniform sampler2D clouds : repeat_enable, filter_linear;
uniform vec3 zenith : source_color;
uniform vec3 horizon : source_color;
uniform vec3 cloud_color : source_color;
uniform vec3 glow : source_color;
uniform vec3 sun_dir;

void sky() {
	vec3 dir = EYEDIR;
	float h = max(0.0, dir.y);
	float d = distance(dir, sun_dir);
	vec3 col = mix(horizon, zenith, smoothstep(0.0, 0.85, pow(h, 0.72)));

	// 天穹投影到分层的云海；将采样点吸附到格点，保留方块轮廓。
	vec2 uv = dir.xz / (h + 0.12) * vec2(0.13, 0.28);
	float n = texture(clouds, floor(uv * 320.0) / 320.0).r;
	float veil = smoothstep(0.04, 0.24, h);
	vec3 cloud = mix(glow, cloud_color, smoothstep(0.49, 0.67, n));
	col = mix(col, cloud, smoothstep(0.47, 0.55, n) * veil * 0.67);
	col = mix(col, glow, 0.65 * exp(-d * 4.3));
	col += glow * (0.33 * exp(-d * 12.0) + 0.11 * exp(-abs(dir.y - sun_dir.y) * 95.0 - d * 3.0));
	col = mix(col, vec3(1.0, 1.0, 0.91), 1.0 - smoothstep(0.050, 0.052, d));
	COLOR = col;
}
