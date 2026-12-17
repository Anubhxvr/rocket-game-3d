shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Round 15 Layer 1 orbital cloud shell. Compatibility-safe: no depth/screen reads.

uniform sampler2D cloud_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;
uniform float use_detail = 0.0;
uniform float coverage = 0.55;
uniform vec3 day_col = vec3(1.0);
uniform vec3 night_col = vec3(0.1);
uniform vec3 terminator_col = vec3(1.0, 0.5, 0.3);
uniform vec3 sun_dir = vec3(0.0, 0.5, 0.8);
uniform vec3 sun_color = vec3(1.0);
uniform float shell_alpha = 0.7;
uniform float scroll_uv_s = 0.0001;
uniform float time_sec = 0.0;
uniform float altitude_fade = 0.0;

varying vec3 v_world_normal;

void vertex() {
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = vec2(UV.x + time_sec * scroll_uv_s, UV.y);
	vec4 base = texture(cloud_tex, uv);
	float cov = clamp(base.r * mix(0.82, 1.18, coverage), 0.0, 1.0);
	float mask = smoothstep(0.12, 0.72, cov);
	if (use_detail > 0.5) {
		vec4 det = texture(detail_tex, uv * vec2(2.0, 2.0) + vec2(0.013, 0.007));
		mask = clamp(mask * mix(0.76, 1.22, det.g), 0.0, 1.0);
		mask = smoothstep(0.18, 0.86, mask + (det.r - 0.5) * 0.10);
	}
	vec3 n = normalize(v_world_normal);
	vec3 s = normalize(sun_dir);
	float ndl = dot(n, s);
	float lit = smoothstep(-0.15, 0.35, ndl);
	vec3 col = mix(night_col, day_col, lit);
	float term_band = 1.0 - smoothstep(0.0, 0.30, abs(ndl + 0.05));
	col = mix(col, terminator_col, term_band * 0.35);
	col *= mix(vec3(1.0), sun_color, 0.18);
	ALBEDO = col;
	ALPHA = clamp(mask * shell_alpha * altitude_fade, 0.0, 1.0);
}
