shader_type canvas_item;
// The continuous surface beneath a miniature course. Polygon vertices are in local Track pixels, not UVs:
// attach this to the course polygon and keep its texture unused. Every mark is snapped to whole map pixels
// so it stays pixel art as the shared camera zooms. The palette is deliberately quiet beside small bright cars.

// 0 = varnished honey wood, 1 = warm light blue-gray countertop.
uniform int material_kind : hint_enum("Honey Wood", "Blue-Gray Tile") = 0;

varying vec2 map_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec3 honey_wood(vec2 p) {
	const float ROW_H = 14.0;
	float row = floor(p.y / ROW_H);
	float row_shift = floor(hash21(vec2(row, 17.0)) * 79.0);
	float board_width = 52.0 + floor(hash21(vec2(row, 31.0)) * 27.0);
	float board = floor((p.x + row_shift) / board_width);
	float board_start = board * board_width - row_shift;
	float local_x = p.x - board_start;
	float row_y = mod(p.y, ROW_H);
	float board_tone = hash21(vec2(board, row));

	// Only the joint itself is dark; its one-pixel bevels carry the varnish instead of an outline.
	float joint = 1.0 - step(1.0, min(local_x, board_width - local_x));
	float cross_joint = (1.0 - step(1.0, min(row_y, ROW_H - row_y)))
		* step(17.0, hash21(vec2(board + 13.0, row)));
	float seam = max(joint, cross_joint);
	float bevel = max(1.0 - step(1.0, min(row_y, ROW_H - row_y)),
		1.0 - step(1.0, min(local_x, board_width - local_x)));

	// Two-pixel horizontal steps and a long, slightly wandering fibre read as grain at game resolution.
	vec2 fibre_cell = floor(p * vec2(0.125, 0.5));
	float fibre = hash21(fibre_cell + vec2(board * 3.0, row));
	float wave = sin(p.x * 0.21 + row * 1.7 + sin(p.x * 0.047 + board) * 2.0);
	float stepped_wave = floor((wave * 0.5 + 0.5) * 5.0) / 5.0;
	float fine_grain = hash21(floor(p * vec2(0.5, 1.0)) + row_shift);

	vec3 color = vec3(0.73, 0.49, 0.265);
	color += (board_tone - 0.5) * vec3(0.055, 0.043, 0.030);
	color += (stepped_wave - 0.5) * vec3(0.045, 0.031, 0.016);
	color += (fibre - 0.5) * 0.018 + (fine_grain - 0.5) * 0.010;
	color -= bevel * vec3(0.018, 0.014, 0.009);
	// A soft upper-left glint and lower-right shadow give the finish a direction without a specular pass.
	color += (1.0 - step(2.0, row_y)) * vec3(0.025, 0.019, 0.011);
	color -= seam * vec3(0.115, 0.082, 0.045);
	return color;
}

vec3 blue_gray_tile(vec2 p) {
	const float TILE = 56.0;
	vec2 cell = floor(p / TILE);
	vec2 within = mod(p, TILE);
	float tone = hash21(cell + 19.0);
	float edge = min(min(within.x, TILE - within.x), min(within.y, TILE - within.y));
	float grout = 1.0 - step(1.0, edge);
	float bevel = 1.0 - step(2.0, edge);

	vec3 color = vec3(0.655, 0.705, 0.705);
	color += (tone - 0.5) * vec3(0.038, 0.042, 0.043);
	// Barely visible cloudy variation, stepped to one-pixel islands rather than smooth procedural noise.
	float cloud = hash21(floor(p / 7.0));
	color += (cloud - 0.5) * 0.012;
	color -= bevel * vec3(0.016, 0.017, 0.018);
	color += (1.0 - step(1.0, within.y)) * vec3(0.016, 0.017, 0.018);
	color -= grout * vec3(0.075, 0.068, 0.058);

	// Warm ceramic pinpricks: rare, isolated, and low contrast so they never resemble obstacles or debris.
	vec2 pin_cell = floor(p);
	float pin = step(0.986, hash21(pin_cell + 71.0));
	float pin_shape = step(0.35, hash21(pin_cell + 103.0));
	color = mix(color, vec3(0.77, 0.605, 0.455), pin * pin_shape * 0.42);
	return color;
}

void vertex() {
	map_pos = VERTEX;
}

void fragment() {
	vec2 p = floor(map_pos) + 0.5;
	vec3 color = material_kind == 1 ? blue_gray_tile(p) : honey_wood(p);
	// Respect the CanvasItem's normal modulate and vertex-colour pipeline, without sampling TEXTURE.
	COLOR = vec4(color, 1.0) * COLOR;
}
