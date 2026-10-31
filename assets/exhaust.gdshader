shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
void fragment() {
	float tail = 1.0 - UV.y;
	float edge = pow(max(0.0, sin(UV.x * 3.14159265)), 0.35);
	float diamonds = pow(max(0.0, sin(UV.y * 46.0 - TIME * 8.0)), 8.0);
	float pulse = 0.9 + 0.1 * sin(TIME * 53.0 + UV.y * 17.0);
	ALBEDO = mix(vec3(0.24,0.43,1.0), vec3(1.0,0.62,0.28), UV.y) + vec3(diamonds * 0.5);
	ALPHA = smoothstep(0.0, 0.2, tail) * edge * pulse * 0.8;
}
