shader_type spatial;
render_mode depth_draw_never, unshaded;
#include "res://stains.gdshaderinc"

void fragment() {
	vec4 mark = blood_mark();
	ALBEDO = mark.rgb;
	ALPHA = mark.a;
}
