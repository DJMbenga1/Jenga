shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The inspector. A little glow keeps the duck unmistakably yellow in its own shadow.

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
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 0.28;
	SPECULAR = 0.55;
	CLEARCOAT = 0.4;
	CLEARCOAT_ROUGHNESS = 0.5;
	EMISSION = vec3(0.058, 0.018, 0.0005);
}
