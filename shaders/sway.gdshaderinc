// The whole building swings a little when something heavy hits it (Building.sway). Purely visual, and the
// same for everything inside the footprint, so nothing slides against anything else.

global uniform vec4 sway;  // offset of the roof in x and z, height of the roof, half width of the building

vec3 swayed(vec3 world) {
	float up = clamp(world.y / max(sway.z, 1.0), 0.0, 1.25);
	float inside = 1.0 - smoothstep(sway.w + 1.0, sway.w + 3.0, max(abs(world.x), abs(world.z) * 1.33));
	inside *= 1.0 - smoothstep(sway.z + 5.0, sway.z + 10.0, world.y);
	return vec3(sway.x, 0.0, sway.y) * pow(up, 1.4) * inside;
}

// Turns an offset in the world into one of the model, whose axes may be scaled but not skewed.
vec3 in_model(vec3 offset, mat4 model) {
	mat3 m = mat3(model);
	return offset * m / vec3(dot(m[0], m[0]), dot(m[1], m[1]), dot(m[2], m[2]));
}
