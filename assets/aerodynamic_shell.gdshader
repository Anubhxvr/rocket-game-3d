shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float intensity = 0.0;
uniform bool compression = false;
uniform sampler2D screen_image : hint_screen_texture, filter_linear;
void fragment() {
	float waves = sin(UV.x * 113.0 + UV.y * 37.0 - TIME * 19.0);
	float breakup = 0.72 + 0.28 * waves * sin(UV.x * 61.0 + TIME * 11.0);
	float edge = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 1.8);
	float fade = sin(clamp(UV.y, 0.0, 1.0) * 3.14159);
	vec2 bend = vec2(sin(UV.x * 6.283), cos(UV.x * 6.283)) * intensity * edge * 0.003;
	vec3 background = textureLod(screen_image, SCREEN_UV + bend, 0.0).rgb;
	ALBEDO = compression ? mix(background, vec3(0.65, 0.85, 1.0), 0.09) : vec3(0.88, 0.95, 1.0);
	ALPHA = intensity * edge * fade * breakup * (compression ? 0.48 : 0.5);
}
