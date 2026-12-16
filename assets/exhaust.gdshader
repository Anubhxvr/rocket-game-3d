shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Additive engine plume cone. Local Y is negative below the nozzle: +Y top is the
// nozzle root, -Y bottom is the tip. Used by the outer plume cone on every tier and
// by the High-tier inner cone.
uniform vec4 core_color : source_color = vec4(1.0, 0.92, 0.70, 1.0);
uniform vec4 outer_color : source_color = vec4(1.0, 0.42, 0.12, 1.0);
uniform float intensity = 1.0;
varying float v_along;

void vertex() {
	v_along = clamp(VERTEX.y / 7.0 * 0.5 + 0.5, 0.0, 1.0);
}

void fragment() {
	float flicker = 0.84 + 0.16 * sin(TIME * 38.0 + v_along * 9.0);
	// v_along: 1 at the nozzle root, 0 at the plume tip.
	float fade = smoothstep(0.0, 0.5, v_along) * (0.35 + 0.65 * v_along);
	vec3 col = mix(outer_color.rgb, core_color.rgb, smoothstep(0.45, 1.0, v_along));
	ALBEDO = col * intensity * flicker * 1.35;
	ALPHA = clamp(fade * flicker, 0.0, 1.0);
}
