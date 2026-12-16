shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Additive engine exhaust cone. Local Y spans the cone height: +7 is the nozzle root, -7 the tip.
uniform vec4 core_color : source_color = vec4(1.0, 0.90, 0.66, 1.0);
uniform vec4 outer_color : source_color = vec4(1.0, 0.42, 0.12, 1.0);
uniform float intensity = 1.0;
varying float v_along;

void vertex() {
	v_along = clamp(VERTEX.y / 14.0 + 0.5, 0.0, 1.0);
}

void fragment() {
	float flicker = 0.82 + 0.18 * sin(TIME * 38.0 + v_along * 9.0);
	float fade = smoothstep(0.0, 0.35, v_along) * (0.35 + 0.65 * v_along);
	vec3 col = mix(outer_color.rgb, core_color.rgb, pow(v_along, 1.6));
	ALBEDO = col * intensity * flicker;
	ALPHA = clamp(fade * flicker, 0.0, 1.0);
}
