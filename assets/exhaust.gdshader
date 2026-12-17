shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Additive engine plume cone. Local +Y is the nozzle root (top), -Y is the tip.
// Used by per-engine cores, afterburn cones and the cluster plume. The shader
// carries the 5 shock diamonds, colour ramp, flicker, bend and start-up flash.
uniform vec4 core_color : source_color = vec4(1.0, 0.95, 0.78, 1.0);
uniform vec4 mid_color : source_color = vec4(1.0, 0.54, 0.23, 1.0);
uniform vec4 tail_color : source_color = vec4(0.48, 0.42, 1.0, 1.0);
uniform vec4 outer_color : source_color = vec4(1.0, 0.42, 0.12, 1.0);
uniform float intensity = 1.0;
uniform float alpha = 0.95;
uniform float bend_deg = 0.0;
uniform float diamonds = 5.0;
uniform float expanded_radius = 1.0;
uniform float flicker_amp = 0.12;
uniform float brightness = 1.0;
uniform float startup = 1.0;
uniform float green_flash = 0.0;
uniform float vacuum = 0.0;
uniform float cluster_mode = 0.0;
uniform float flatten = 1.0;
uniform float time_offset = 0.0;
varying float v_along;

void vertex() {
	// CylinderMesh is centred: y=+0.5 is the nozzle root, y=-0.5 is the tip.
	v_along = clamp(VERTEX.y + 0.5, 0.0, 1.0);
	float bend = radians(bend_deg) * (1.0 - v_along) * (1.0 - v_along);
	VERTEX.x += sin(bend) * (0.5 - v_along) * 2.0;
	VERTEX.z *= flatten;
}

void fragment() {
	float flick = 1.0 - flicker_amp + flicker_amp * sin(TIME * 37.0 + time_offset + v_along * 11.0);
	float fade = smoothstep(0.0, 0.35, v_along) * (0.35 + 0.65 * v_along);
	vec3 col = mix(tail_color.rgb, mid_color.rgb, smoothstep(0.0, 0.55, v_along));
	col = mix(col, core_color.rgb, smoothstep(0.55, 1.0, v_along));
	float dia = 0.0;
	if (diamonds > 0.5) {
		float phase = v_along * (diamonds * 2.0 + 1.0);
		dia = pow(max(0.0, sin(phase * 3.14159)), 8.0);
		dia *= smoothstep(0.05, 0.25, v_along) * (1.0 - smoothstep(0.75, 1.0, v_along));
	}
	col += vec3(1.0, 0.92, 0.72) * dia * 0.55;
	col = mix(col, vec3(0.49, 1.0, 0.69), green_flash * 0.85);
	ALBEDO = col * intensity * brightness * flick * (1.0 + dia * 0.5) * 1.35;
	ALPHA = clamp(fade * alpha * flick * startup, 0.0, 1.0);
}
