shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;
uniform vec3 glow_color : source_color = vec3(0.30, 0.58, 1.0);
void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.4);
	ALBEDO = glow_color * rim * 0.85;
	ALPHA = clamp(rim * 0.9, 0.0, 1.0);
}
