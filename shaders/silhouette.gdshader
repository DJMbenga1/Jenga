shader_type spatial;
render_mode unshaded, depth_test_inverted, depth_draw_never, shadows_disabled, cull_back;
// A worker behind something: once a little larger as a light outline, then in the colour of their company. The
// workers' own material marks where they can be seen (WorkerVisual.toy_material()), and this stays out of there.

stencil_mode read, compare_not_equal, 1;

uniform vec4 paint : source_color = vec4(1.0);
// Metres.
uniform float grow = 0.0;

void vertex() {
	VERTEX += NORMAL * grow;
}

void fragment() {
	ALBEDO = paint.rgb * (0.82 + 0.18 * clamp(dot(NORMAL, VIEW), 0.0, 1.0));
	ALPHA = paint.a;
}