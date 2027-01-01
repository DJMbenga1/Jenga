shader_type spatial;
render_mode cull_back, depth_draw_opaque, specular_disabled, shadows_disabled;
// Dust, smoke and fire. Soft-edged clouds made of holes instead of transparency, so nothing has to be
// sorted and the clouds sit properly between floors. Colour alpha is how thick the cloud still is.

#define NO_VEIL
#include "see_through.gdshaderinc"

uniform float glow = 0.0;

varying vec3 lp;
varying float turn;

float hash31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash31(i), hash31(i + vec3(1, 0, 0)), f.x), mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x), mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	lp = VERTEX * 3.4 + vec3(float(INSTANCE_ID) * 3.7);
	VERTEX *= 0.82 + 0.42 * noise3(lp);
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float body = smoothstep(0.05, 0.75, facing) * 1.25 - noise3(lp * 1.6 + 9.0) * 0.55;
	if (body * COLOR.a * 1.25 < dither4(FRAGCOORD.xy)) {
		discard;
	}
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = tint * (0.82 + 0.18 * facing);
	ROUGHNESS = 1.0;
	EMISSION = tint * (0.16 + glow * (0.6 + 1.8 * facing));
}
