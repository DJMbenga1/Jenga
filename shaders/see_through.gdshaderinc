// Takes the roof off the floor the viewed worker is on. Cutaway (scripts/camera/cutaway.gd) sets the values.

global uniform vec3 see_dir;      // From the scene towards the camera.
global uniform vec4 see_room_min; // Where the building is cut off, and whether it is.
global uniform vec4 see_room_max; // The other corner. Its height is that of the cut.

// 4 x 4 ordered dither. A formula, because a constant table costs several milliseconds a frame here.
float dither2(vec2 p) {
	p = floor(p);
	return fract(p.x * 0.5 + p.y * p.y * 0.75);
}

float dither4(vec2 p) {
	return dither2(p * 0.5) * 0.25 + dither2(p) + 0.03;
}

#ifndef NO_VEIL
// Whether this is above the cut. `at` is VERTEX as the fragment stage has it. (Handing over a
// world position of its own costs 2 ms a frame.)
bool see_through(vec3 at, mat4 inv_view) {
	if (see_room_min.w < 0.5) {
		return false;
	}
	vec3 eye = inv_view[2].xyz;
	if (dot(eye, see_dir) < 0.9995) {
		return false;  // The shadows, and other cameras such as the duck monitor.
	}
	vec3 w = (inv_view * vec4(at, 1.0)).xyz;
	return w.y > see_room_max.y && all(greaterThan(w.xz, see_room_min.xz)) && all(lessThan(w.xz, see_room_max.xz));
}
#endif
