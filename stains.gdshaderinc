// Surface-local cells keep the stains attached through swings and knockdowns.
uniform bool crowd = false;
uniform bool head = false;
uniform vec3 marks;
varying vec3 local_pos;
varying flat vec3 wear;
varying flat float charge;

float noise_cell(vec3 cell) {
	vec3 h = fract(cell * vec3(0.1031,0.1030,0.0973));
	h += dot(h, h.yxz+33.33);
	return fract((h.x+h.y)*h.z);
}

void vertex() {
	local_pos = VERTEX;
	charge = crowd ? INSTANCE_CUSTOM.a : 0.0;
	wear = crowd ? INSTANCE_CUSTOM.rgb : marks;
}

vec4 blood_mark() {
	float amount = min(1.0, wear.x+wear.y);
	if (amount > 0.0) {
		vec3 p = local_pos + vec3(wear.z*7.31,0.53,1.21);
		vec3 cell = floor(p*34.0);
		float fleck = noise_cell(cell);
		float patch = noise_cell(floor(cell/vec3(3.0,4.0,3.0)));
		float mask = fleck*0.44 + patch*0.56;
		float threshold = 0.088+amount*0.27;
		if (head) {
			threshold *= 0.78;
			if (local_pos.y>0.17 && local_pos.y<0.38 && local_pos.z< -0.29) {
				threshold = 0.0;
			}
		}
		float coverage = 1.0-smoothstep(threshold,threshold+0.025,mask);
		vec3 stain = mix(vec3(0.25,0.013,0.042),vec3(0.64,0.033,0.058),fleck);
		return vec4(stain,coverage*0.9);
	}
	return vec4(0.0);
}
