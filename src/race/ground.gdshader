shader_type canvas_item;
// A world's ground from up to three of its textures, each where the land grows it (Terrain): the field holds how
// damp each spot lies, the damp texture shows above `damp_at` and the dry one below `dry_at`, and a fine grain makes
// each boundary ragged. Every pixel is a texel of one texture, so the palettes stay as they are. The base texture
// is the node's own, drawn in its tint (modulate and vertex colours, as for any ground mesh); the others are drawn
// in that tint times their own.

uniform sampler2D damp_tex : repeat_enable, filter_nearest;
uniform sampler2D dry_tex : repeat_enable, filter_nearest;
uniform sampler2D field : filter_linear;
uniform sampler2D grain : repeat_enable, filter_nearest;
uniform vec4 field_rect;           // the ground the field covers, in world pixels: position, then size
uniform float tex_scale = 1.0;     // texels per world pixel, as the ground's texture_scale
uniform vec4 damp_tint = vec4(1.0);
uniform vec4 dry_tint = vec4(1.0);
uniform float damp_at = 2.0;       // out of reach: no damp texture
uniform float dry_at = -1.0;       // out of reach: no dry texture
uniform float grain_reach = 0.0;   // how far the grain moves a boundary, in the field's units
uniform float grain_span = 256.0;  // world pixels across one repeat of the grain
uniform bool relief = false;
uniform vec4 relief_tint = vec4(1.0);

// Alpine faces shed their snow on steep slopes and expose the scree texture.
uniform float crag_height_per_pixel = 0.0;
uniform vec3 crag_sun;

varying vec2 world;
varying vec3 crag_position;
varying float snow_cover;
varying vec4 shade;

void vertex() {
	// On the relief mesh UV is the world point before height moves the vertex.
	world = (MODEL_MATRIX * vec4(relief ? UV : VERTEX, 0.0, 1.0)).xy;
	crag_position = vec3(world, (VERTEX.y - UV.y) * crag_height_per_pixel);
	snow_cover = COLOR.g;
	shade = COLOR;
	if (relief) {
		shade = relief_tint;
		shade.rgb *= 1.0 + (COLOR.r - 128.0 / 255.0) * 1.6;
	}
}

void fragment() {
	// Whole world pixels, so a boundary steps as the art's pixels do whatever the zoom.
	vec2 p = floor(world) + 0.5;
	float damp = texture(field, (p - field_rect.xy) / field_rect.zw).r;
	float grain_value = (texture(grain, p / grain_span).r - 0.5) * 2.0;
	damp += grain_value * grain_reach;
	vec2 uv = p * tex_scale;
	vec4 tint = shade;
	bool exposed_rock = false;
	if (crag_height_per_pixel != 0.0) {
		vec3 face = normalize(cross(dFdx(crag_position), dFdy(crag_position)));
		face *= sign(face.z);
		float light = dot(face, crag_sun) - crag_sun.z;
		tint.rgb = mix(tint.rgb, relief_tint.rgb * (1.0 + clamp(light * 0.75, -0.49, 0.32)), 0.43);
		exposed_rock = mix(snow_cover, face.z, 0.25) < 0.76 + grain_value * 0.12;
	}
	if (damp > damp_at && !exposed_rock) {
		COLOR = texture(damp_tex, uv / vec2(textureSize(damp_tex, 0))) * damp_tint * tint;
	} else if (damp < dry_at || exposed_rock) {
		COLOR = texture(dry_tex, uv / vec2(textureSize(dry_tex, 0))) * dry_tint * tint;
	} else {
		COLOR = texture(TEXTURE, uv / vec2(textureSize(TEXTURE, 0))) * tint;
	}
}
