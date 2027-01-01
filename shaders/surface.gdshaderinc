// One material for every building component and prop. Vertex colour = tint, vertex alpha = pattern.

#include "see_through.gdshaderinc"
#include "sway.gdshaderinc"

instance uniform float damage = 0.0;
// rgb + strength. Used for target highlighting and the strain visualisation.
instance uniform vec4 overlay = vec4(0.0);

// Displacement at mid-span in local space, and which axes count as span (1 / half size, 0 = none).
instance uniform vec3 bend = vec3(0.0);
instance uniform vec3 bend_span = vec3(0.0);

#ifdef HOLES
// Two bits for every cell of a wall, floor or column: sound, cracked, about to go, gone. And their grid: cells
// across, cells up (negative when the member lies flat), half sizes. The pattern is Fracture.seed_of().
instance uniform ivec4 cells = ivec4(0);
instance uniform vec4 gone_grid = vec4(1.0);
#endif

#ifdef CHUNK
// Pieces of all walls share their shapes. Their two colours come with the instance: the vertex colour only says
// which of the two (red: outside, green: inside).
instance uniform vec3 paint_outside : source_color = vec3(1.0);
instance uniform vec3 paint_inside : source_color = vec3(1.0);
#endif

varying vec3 lp;
varying vec3 ln;
varying vec3 world_at;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	float n = hash21(p);
	return vec2(n, hash21(p + n + 7.1));
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x),
			mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}

// Distance to the nearest Voronoi border.
float cracks(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	vec2 best = vec2(0.0);
	float d = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 r = g + hash22(n + g) - f;
			float l = dot(r, r);
			if (l < d) { d = l; best = r; }
		}
	}
	d = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 r = g + hash22(n + g) - f;
			if (dot(best - r, best - r) > 0.0001) {
				d = min(d, dot(0.5 * (best + r), normalize(r - best)));
			}
		}
	}
	return d;
}

float line(float v, float width) {
	float w = fwidth(v) + 0.0001;
	return 1.0 - smoothstep(width - w, width + w, v);
}

#ifdef HOLES
int state_of(int id) {
	// (Picking a component by number is something the shader compiler cannot simplify.)
	int four = id < 32 ? (id < 16 ? cells.x : cells.y) : (id < 48 ? cells.z : cells.w);
	return (four >> ((id & 15) * 2)) & 3;
}

// x: 3 where the cell is gone. y: how cracked the seam next to it is. z: distance to that seam.
vec3 broken(vec3 p) {
	vec2 n = vec2(gone_grid.x, abs(gone_grid.y));
	vec2 cell = 2.0 * gone_grid.zw / n;
	vec2 uv = gone_grid.y < 0.0 ? p.xz : p.xy;
	vec2 q = clamp(uv / gone_grid.zw * 0.5 + 0.5, vec2(0.0), vec2(0.9999)) * n;
	vec2 base = floor(q);
	float best = 1e9;
	float next = 1e9;
	int id = 0;
	int beside = 0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 k = base + vec2(float(x), float(y));
			if (k.x < 0.0 || k.y < 0.0 || k.x > n.x - 0.5 || k.y > n.y - 0.5) {
				continue;
			}
			vec2 j = fract((k.y * 8.0 + k.x + 1.0) * vec2(0.7548777, 0.5698403)) - 0.5;
			vec2 d = (k + 0.5 + j * 0.62 - q) * cell;
			float l = dot(d, d);
			int here = int(k.y * n.x + k.x + 0.5);
			if (l < best) {
				next = best;
				beside = id;
				best = l;
				id = here;
			} else if (l < next) {
				next = l;
				beside = here;
			}
		}
	}
	int own = state_of(id);
	return vec3(float(own), float(max(own, state_of(beside))), (sqrt(next) - sqrt(best)) * 0.5);
}
#endif

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	vec3 along = clamp(vec3(1.0) - lp * lp * bend_span * bend_span, vec3(0.0), vec3(1.0));
	VERTEX += bend * along.x * along.y * along.z;
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (sway.x != 0.0 || sway.y != 0.0) {
		vec3 off = swayed(world_at);
		world_at += off;
		VERTEX += in_model(off, MODEL_MATRIX);
	}
}

void fragment() {
	if (see_through(VERTEX, INV_VIEW_MATRIX)) {
		discard;
	}
#ifdef HOLES
	vec3 seam = broken(lp);
	if (seam.x > 2.5) {
		discard;
	}
#endif
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
#ifdef CHUNK
	if (COLOR.b < 0.01) {
		tint = COLOR.r > COLOR.g ? paint_outside : paint_inside;
	}
#endif
	int pattern = int(COLOR.a * 15.0 + 0.5);
	vec3 an = abs(ln);
	vec2 uv = an.y > an.x && an.y > an.z ? lp.xz : (an.x > an.z ? lp.zy : lp.xy);
	bool top = an.y > 0.6;
	float rough = 0.62;
	float spec = 0.35;
	float n = noise(uv * 2.3 + 11.0);

	if (pattern == 1) { // concrete
		tint *= 0.9 + 0.16 * n;
		tint *= 1.0 - 0.16 * step(0.86, noise(uv * 16.0));
		rough = 0.92;
		spec = 0.15;
	} else if (pattern == 2) { // brick
		if (!top) {
			vec2 b = uv / vec2(0.44, 0.17);
			b.x += 0.5 * mod(floor(b.y), 2.0);
			vec2 id = floor(b);
			vec2 f = fract(b);
			float edge = min(min(f.x, 1.0 - f.x) * 0.44, min(f.y, 1.0 - f.y) * 0.17);
			float mortar = line(edge, 0.013);
			tint *= 0.82 + 0.34 * hash21(id);
			tint *= 0.86 + 0.24 * noise(uv * 0.42 + 5.0);
			tint = mix(tint, vec3(0.5, 0.28, 0.2), 0.55 * step(0.955, hash21(id + 7.0)));
			tint = mix(tint, vec3(0.62, 0.52, 0.44), mortar * 0.75);
		}
		rough = 0.9;
		spec = 0.12;
	} else if (pattern == 3) { // wood grain running along local Z (or the long side)
		vec2 g = an.x > 0.6 ? lp.yz : (an.y > 0.6 ? lp.xz : lp.xy);
		float grain = noise(vec2(g.x * 22.0, g.y * 1.6));
		tint *= 0.78 + 0.36 * grain;
		rough = 0.7;
	} else if (pattern == 4) { // painted steel with rivets
		vec2 r = vec2(fract(uv.x / 0.4) - 0.5, abs(uv.y) - 0.13);
		float d = length(vec2(r.x * 0.4, r.y));
		tint *= 1.0 + 0.35 * line(d, 0.022) - 0.25 * line(abs(d - 0.03), 0.006);
		tint *= 0.93 + 0.12 * n;
		rough = 0.42;
		spec = 0.55;
	} else if (pattern == 5 && top) { // tile
		vec2 t = uv / 0.45;
		vec2 f = fract(t);
		float e = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)) * 0.45;
		float check = mod(floor(t.x) + floor(t.y), 2.0);
		tint *= mix(0.86, 1.06, check);
		tint = mix(tint, tint * 0.6, line(e, 0.01));
		rough = 0.3;
		spec = 0.5;
	} else if (pattern == 6) { // plaster
		tint *= 0.96 + 0.06 * n;
		rough = 0.88;
		spec = 0.15;
	} else if (pattern == 7 && top) { // floor boards
		float row = uv.y / 0.24;
		float shift = hash21(vec2(floor(row), 3.0));
		float col = uv.x / 1.5 + shift;
		float e = min(min(fract(row), 1.0 - fract(row)) * 0.24, min(fract(col), 1.0 - fract(col)) * 1.5);
		tint *= 0.84 + 0.26 * hash21(vec2(floor(row), floor(col)));
		tint *= 0.92 + 0.14 * noise(vec2(uv.x * 2.0, uv.y * 26.0));
		tint = mix(tint, tint * 0.45, line(e, 0.008));
		rough = 0.55;
	} else if (pattern == 8) { // hazard stripes
		float s = step(0.5, fract((uv.x + uv.y) / 0.5));
		tint = mix(vec3(0.04, 0.035, 0.05), vec3(0.95, 0.55, 0.02), s);
	} else if (pattern == 9 && top) { // carpet
		tint *= 0.86 + 0.2 * noise(uv * 34.0);
		rough = 1.0;
		spec = 0.0;
	} else if (pattern == 10) { // grass
		tint *= 0.86 + 0.24 * noise(uv * 0.7) + 0.08 * noise(uv * 6.0);
		rough = 1.0;
		spec = 0.05;
	}

	if (damage > 0.02) {
		float c = cracks(uv * 1.9 + 3.7);
		float reach = smoothstep(0.0, 0.25, damage * 1.35 - noise(uv * 0.9 + 20.0));
		float dark = line(c, 0.012 + 0.05 * damage) * reach;
		tint = mix(tint, vec3(0.035, 0.028, 0.035), dark * 0.92);
		tint *= 1.0 - 0.22 * damage;
		if (pattern >= 1 && pattern <= 2 || pattern == 6) {
			// The surface spalls off and shows what is inside: rough core and rusty bars.
			float bare = smoothstep(0.02, 0.07, damage * 0.95 - 0.12 - noise(uv * 1.3 + 41.0));
			vec3 core = vec3(0.23, 0.19, 0.17) * (0.7 + 0.6 * noise(uv * 9.0));
			vec2 bar = abs(fract(uv / vec2(0.55, 0.8)) - 0.5) * vec2(0.55, 0.8);
			core = mix(core, vec3(0.36, 0.13, 0.05), line(min(bar.x, bar.y), 0.035) * (pattern == 1 ? 1.0 : 0.0));
			tint = mix(tint, core, bare * 0.9);
		}
	}

#ifdef HOLES
	if (seam.y > 0.5) {
		// The cracks run where it will come apart, not quite straight.
		float open = seam.z + (noise(uv * 9.0) - 0.5) * 0.07;
		tint = mix(tint, vec3(0.03, 0.024, 0.03), line(abs(open), 0.008 + 0.014 * (seam.y - 1.0)) * 0.95);
		if (seam.x > 1.5) {
			float fine = cracks(uv * 3.1 + 9.0);
			tint = mix(tint, vec3(0.05, 0.04, 0.045), line(fine, 0.03) * 0.7) * 0.86;
		}
	}
#endif

	ALBEDO = tint;
	ROUGHNESS = rough;
	SPECULAR = spec;
	if (!FRONT_FACING) { // seen through the dissolved front, the inside reads as solid
		ALBEDO = tint * 0.55;
		EMISSION = tint * 0.12;
		SPECULAR = 0.0;
	}
	ALBEDO = mix(ALBEDO, overlay.rgb, overlay.a);
	EMISSION += overlay.rgb * overlay.a * 0.45;
}
