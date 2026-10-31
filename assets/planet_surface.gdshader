shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D day_map : source_color, filter_linear_mipmap;
uniform sampler2D night_map : source_color, filter_linear_mipmap;
uniform int kind = 0;
uniform vec3 tint : source_color = vec3(0.2, 0.5, 1.0);
varying vec3 world_pos;
varying vec3 world_normal;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 color = texture(day_map, UV).rgb;
	float sun = dot(normalize(world_normal), normalize(-world_pos));
	float daylight = smoothstep(-0.08, 0.12, sun);
	float illumination = 0.015 + 0.985 * max(0.0, sun);
	ALBEDO = color * illumination;
	if (kind == 1) {
		ALBEDO = color * (1.0 + 0.1 * sin(TIME * 0.4 + UV.y * 100.0));
		EMISSION = color * 0.6;
	}
	if (kind == 2) {
		ALBEDO += texture(night_map, UV).rgb * (1.0 - daylight) * 1.6;
		float ocean = smoothstep(color.r * 1.5, color.r * 1.5 + 0.08, color.b);
		float glint = pow(max(dot(reflect(-normalize(-world_pos), normalize(world_normal)), normalize(CAMERA_POSITION_WORLD - world_pos)), 0.0), 70.0);
		ALBEDO += vec3(0.45, 0.6, 0.75) * glint * ocean * daylight;
	}
}
