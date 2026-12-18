shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;
uniform vec3 halo_color : source_color = vec3(1.0, 0.72, 0.42);
void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.2);
	ALBEDO = halo_color * rim * 1.6;
	ALPHA = clamp(rim * 0.8, 0.0, 1.0);
}
