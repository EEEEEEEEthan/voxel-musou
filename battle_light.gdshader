shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_test_disabled, depth_draw_never;

uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_nearest;
uniform float danger;
uniform vec2 sun_uv;
uniform vec3 sunlight : source_color;
uniform vec3 aura : source_color;
uniform bool detailed;
uniform float burst;
uniform float surge;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

// Reverse Z. Compare relative depths so distant ranks don't turn into black noise.
float depth_at(vec2 uv) {
	return textureLod(depth_map, uv, 0.0).r;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 aspect = vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
	vec2 p = (uv - 0.5) * aspect;
	float radius = length(p);
	float ink = 0.0;
	float rays = 0.0;
	if (detailed) {
		vec2 dx = vec2(max(1.0, VIEWPORT_SIZE.y / 750.0), 0.0) / VIEWPORT_SIZE.x;
		vec2 dy = dx.yx * aspect.x;
		float z = depth_at(uv);
		float far_z = min(min(depth_at(uv+dx), depth_at(uv-dx)),
		                  min(depth_at(uv+dy), depth_at(uv-dy)));
		ink = smoothstep(0.045, 0.19, (z-far_z)/max(z,0.00001))
		      * smoothstep(0.0005, 0.004, z) * 0.43;
		vec2 toward = sun_uv - uv;
		float range_fade = 1.0-smoothstep(0.08,0.85,length(toward*aspect));
		if (range_fade > 0.0) {
			// Jitter the taps along each shaft to break up repeated silhouettes.
			float jitter = fract(52.982 * fract(dot(FRAGCOORD.xy,vec2(0.06711,0.00584))));
			for (int i=0; i<6; i++) {
				float t = (float(i)+jitter)/6.0;
				vec2 q = uv+toward*t*0.88;
				if (q.y<0.0 || q.y>1.0 || q.x<0.0 || q.x>1.0) { break; }
				rays += (1.0-step(0.00001,depth_at(q))) * (1.0-t*0.65);
			}
			rays *= range_fade * 0.056;
		}
	}
	float vignette = smoothstep(0.32,1.05,radius)*(0.11+burst*0.44);
	float streaks = 0.0;
	if (burst>0.0 && radius>0.25) {
		float lane = floor(atan(p.y,p.x)*97.0);
		float hash = fract(sin(lane*73.17)*4375.17);
		float trail = fract(hash*6.0+radius*1.6-surge*2.2);
		streaks = smoothstep(0.25,0.85,radius)*smoothstep(0.77,1.0,hash)
		        * smoothstep(0.25,1.0,trail)*burst*0.8;
	}
	vec3 color = textureLod(scene,uv,0.0).rgb;
	float value = dot(color,vec3(0.2126,0.7152,0.0722));
	// Cool shadows and warm highlights. Blood is composited separately after grading.
	color *= mix(vec3(0.90,0.98,1.07),vec3(1.045,1.015,0.95),smoothstep(0.13,0.83,value));
	color *= 1.0-ink-vignette;
	color += sunlight*rays + aura*streaks;
	if (danger>0.0) {
		float grey = dot(color,vec3(0.2126,0.7152,0.0722));
		color = mix(color,vec3(grey),danger*0.97);
		color *= 1.0-0.22*danger*smoothstep(0.31,0.91,radius);
	}
	ALBEDO = color;
	ALPHA = 1.0;
}
