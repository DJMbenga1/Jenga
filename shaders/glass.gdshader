shader_type spatial;
render_mode blend_mix, cull_back;
// Window panes.

#include "see_through.gdshaderinc"
#include "sway.gdshaderinc"

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 off = swayed(at);
	at += off;
	VERTEX += in_model(off, MODEL_MATRIX);
}

void fragment() {
	if (see_through(VERTEX, INV_VIEW_MATRIX)) {
		discard;
	}
	ALBEDO = vec3(0.342, 0.787, 0.912);
	ALPHA = 0.42;
	ROUGHNESS = 0.08;
	SPECULAR = 0.9;
	EMISSION = vec3(0.025, 0.08, 0.105);
}
