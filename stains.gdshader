shader_type spatial;
#include "res://stains.gdshaderinc"

void fragment() {
	vec4 mark = blood_mark();
	vec3 base = mix(COLOR.rgb,mark.rgb,mark.a);
	if (charge > 0.0) {
		float rim = pow(1.0-clamp(dot(NORMAL, VIEW),0.0,1.0),2.0);
		vec3 gold = vec3(1.0,0.54,0.035);
		base = mix(base,gold,charge*0.69);
		EMISSION = gold * charge * (0.48 + 1.45*rim);
	}
	ALBEDO = base;
	ROUGHNESS = 0.82;
}
