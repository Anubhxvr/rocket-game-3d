shader_type spatial;
render_mode cull_disabled;
// Colours default to the original Earth sea look; PlanetTheme sets deep/shallow per planet.
uniform vec3 deep_color = vec3(0.025, 0.12, 0.17);
uniform vec3 shallow_color = vec3(0.07, 0.26, 0.31);
uniform float wave_scale = 1.0;
uniform float sparkle = 0.25;
// 1.0 on the Low quality preset: flat cheap sea, no waves or fresnel.
uniform float low_detail = 0.0;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (low_detail > 0.5) {
		ALBEDO = mix(deep_color, shallow_color, 0.35);
		ROUGHNESS = 0.85;
		METALLIC = 0.0;
	} else {
	float t = TIME * wave_scale;
	float w1 = sin(world.x * 0.09 + t * 0.7) * sin(world.z * 0.13 + t * 0.5);
	float w2 = sin(world.x * 0.31 - t * 1.1 + world.z * 0.17) * 0.5;
	float ripple = clamp(w1 * 0.6 + w2 * 0.4, -1.0, 1.0);
	float band = ripple * 0.15 + 0.5;
	vec3 base = mix(deep_color, shallow_color, band);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	base = mix(base, shallow_color * 1.35, fresnel * 0.30);
	// Small glints on wave crests; cheap, no textures or extra passes.
	float glint = smoothstep(0.90, 1.0, ripple) * sparkle;
	base += vec3(0.35, 0.48, 0.52) * glint;
	ALBEDO = base;
	ROUGHNESS = mix(0.68, 0.38, band);
	METALLIC = 0.15;
	}
}
