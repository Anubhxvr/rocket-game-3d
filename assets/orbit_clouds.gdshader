shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;
uniform sampler2D clouds : source_color, filter_linear_mipmap;
void fragment() {
	ALBEDO = vec3(0.95);
	ALPHA = smoothstep(0.15,0.85,texture(clouds,UV).r)*0.8;
}
