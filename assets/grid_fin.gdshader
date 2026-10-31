shader_type spatial;
render_mode cull_disabled;
void fragment() {
	vec2 cell = abs(fract(UV * vec2(5.0, 9.0)) - 0.5);
	bool rim = min(min(UV.x, 1.0-UV.x), min(UV.y, 1.0-UV.y)) < 0.055;
	if (!rim && max(cell.x, cell.y) < 0.39) { discard; }
	ALBEDO = vec3(0.15,0.19,0.21);
	METALLIC = 0.65;
	ROUGHNESS = 0.5;
}
