shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_premul_alpha;
// Round 16 Layer 2 deck sprite: Mobile High/Balanced. Soft depth fade uses the
// depth texture; no depth write and no shadows. Premultiplied alpha.

uniform sampler2D puff_atlas : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear, repeat_disable;
uniform float soft_distance_m = 420.0;
uniform float near_fade_m = 260.0;
uniform vec3 sun_color = vec3(1.0);
uniform float sun_tint_amount = 0.22;
uniform float time_sec = 0.0;

varying vec4 v_custom;
varying vec4 v_color;
varying vec2 v_cell_uv;
varying float v_view_depth;

void vertex() {
	vec3 center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 cam_right = INV_VIEW_MATRIX[0].xyz;
	vec3 cam_up = INV_VIEW_MATRIX[1].xyz;
	float roll = INSTANCE_CUSTOM.y;
	float cr = cos(roll);
	float sr = sin(roll);
	vec2 local = vec2(VERTEX.x * sx, VERTEX.y * sy);
	vec2 rot = vec2(local.x * cr - local.y * sr, local.x * sr + local.y * cr);
	vec3 world = center + cam_right * rot.x + cam_up * rot.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	v_custom = INSTANCE_CUSTOM;
	v_color = COLOR;
	float variant = floor(clamp(INSTANCE_CUSTOM.x, 0.0, 3.0));
	float cx = mod(variant, 2.0);
	float cy = floor(variant / 2.0);
	vec2 uv = UV;
	uv.y = 1.0 - uv.y;
	v_cell_uv = (uv + vec2(cx, cy)) * 0.5;
	v_view_depth = -(VIEW_MATRIX * vec4(world, 1.0)).z;
}

void fragment() {
	vec4 tex = texture(puff_atlas, v_cell_uv);
	float alpha = tex.a * v_color.a * v_custom.w;
	if (alpha < 0.002) {
		discard;
	}
	// Premultiplied lighting: top-lit puff tinted by the scene sun.
	vec3 sun_tint = mix(vec3(1.0), sun_color, sun_tint_amount);
	vec3 rgb = tex.rgb * sun_tint * v_custom.z;
	// Soft depth against opaque geometry; no depth write, no shadow read.
	float raw_depth = texture(depth_tex, SCREEN_UV).r;
	vec4 upos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	float scene_depth = -upos.z / max(upos.w, 0.0001);
	float soft = clamp((scene_depth - v_view_depth) / max(soft_distance_m, 1.0), 0.0, 1.0);
	float near_f = clamp(v_view_depth / max(near_fade_m, 1.0), 0.0, 1.0);
	alpha *= soft * near_f;
	ALBEDO = rgb * alpha;
	ALPHA = alpha;
}
