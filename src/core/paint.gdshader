shader_type canvas_item;
// Repaints the red body panels of a car sprite in the driver's colour (hue, saturation, value).
// Only strongly saturated red pixels change, so tyres, glass, stripes and lights keep their colours.

uniform vec3 target = vec3(0.0, 0.8, 0.85);
varying vec4 tint;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec3 h = rgb2hsv(c.rgb);
	float red = min(h.x, 1.0 - h.x);
	if (red < 0.05 && h.y > 0.45) {
		float sat = target.y;
		h.x = target.x;
		h.y = clamp(h.y * sat / 0.8, 0.0, 1.0);
		// Light paints (white, yellow) need brighter panels; dark ones darker.
		h.z = clamp(h.z * (0.55 + 0.6 * target.z) + (1.0 - sat) * 0.25, 0.0, 1.0);
	}
	COLOR = vec4(hsv2rgb(h), c.a) * tint;
}
