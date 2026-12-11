shader_type canvas_item;
render_mode unshaded;
uniform vec4 world_to_uv;

varying float light_change;

void vertex() {
	UV = UV * world_to_uv.xy + world_to_uv.zw;
	light_change = 2.0 * (COLOR.r - 128.0 / 255.0);
	COLOR = vec4(1.0);
}

void fragment() {
	// Keep texture detail on sunlit snow and sand as they approach white.
	vec3 headroom = min(COLOR.rgb, vec3(1.0) - COLOR.rgb);
	COLOR.rgb += min(light_change, 0.0) * COLOR.rgb + max(light_change, 0.0) * headroom;
}
