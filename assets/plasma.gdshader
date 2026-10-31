shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;
uniform float intensity = 0.0;
void fragment() {
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	float flow = 0.65 + 0.35 * sin(UV.y * 75.0 - TIME * 28.0 + sin(UV.x * 30.0));
	ALBEDO = mix(vec3(1.0,0.15,0.025),vec3(0.3,0.45,1.0),UV.y);
	ALPHA = intensity * (0.15 + 0.7 * rim) * flow;
}
