shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Re-entry belly plasma shell. Additive, depth-tested, no depth write.
// alpha = dot(N, wind) * heat^1.5; colour ramps red -> orange -> magenta -> pink-violet.
uniform float heat = 0.0;
uniform float arc_deg = 116.5;
uniform vec3 wind_dir = vec3(0.0, 0.0, 1.0);
uniform vec3 color_red = vec3(1.0, 0.12, 0.05);
uniform vec3 color_orange = vec3(1.0, 0.42, 0.08);
uniform vec3 color_magenta = vec3(0.95, 0.15, 0.55);
uniform vec3 color_violet = vec3(0.72, 0.45, 1.0);
varying vec3 v_normal_world;
varying float v_along;

void vertex() {
	v_normal_world = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_along = clamp(VERTEX.y * 0.5 + 0.5, 0.0, 1.0);
}

void fragment() {
	float facing = clamp(dot(normalize(v_normal_world), normalize(wind_dir)), 0.0, 1.0);
	float h = clamp(heat, 0.0, 1.0);
	float a = facing * pow(h, 1.5);
	vec3 col = mix(color_red, color_orange, smoothstep(0.0, 0.35, h));
	col = mix(col, color_magenta, smoothstep(0.35, 0.7, h));
	col = mix(col, color_violet, smoothstep(0.7, 1.0, h));
	ALBEDO = col * (1.2 + h * 1.5);
	ALPHA = clamp(a * 0.95, 0.0, 1.0);
}
