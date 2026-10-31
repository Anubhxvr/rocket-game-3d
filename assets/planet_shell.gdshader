shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D day_map : source_color, filter_linear_mipmap;
uniform int kind = 3;
uniform vec3 tint : source_color = vec3(0.2, 0.5, 1.0);
varying vec3 world_pos;
varying vec3 world_normal;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec4 tex = texture(day_map, UV);
	float sun = dot(normalize(world_normal), normalize(-world_pos));
	float daylight = smoothstep(-0.08, 0.12, sun);
	ALBEDO = vec3(0.95) * (0.04 + max(0.0, sun));
	ALPHA = smoothstep(0.15, 0.85, tex.r) * 0.8;
	if (kind == 4) {
		float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 3.0);
		ALBEDO = tint;
		EMISSION = tint * 0.25;
		ALPHA = rim * (0.1 + 0.55 * daylight);
	}
	if (kind == 5) {
		ALBEDO = tex.rgb * (0.2 + 0.8 * abs(sun));
		ALPHA = tex.a;
	}
}
