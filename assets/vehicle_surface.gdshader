shader_type spatial;
uniform float char_fraction = 0.0;
uniform float skin_temperature = 290.0;
uniform bool heat_shield = false;
uniform bool panel_heatshield = false;
varying vec3 local;
void vertex() {
	local = VERTEX;
	// Illustrative steel thermal strain (17 ppm/K), capped before the material-failure regime.
	float strain = clamp((skin_temperature - 290.0) * 0.000017, 0.0, 0.02);
	VERTEX *= 1.0 + strain;
}
void fragment() {
	float ring = abs(fract(local.y * 0.5 + 0.5) - 0.5);
	float seam = 1.0 - smoothstep(0.012, 0.012 + max(fwidth(local.y) * 0.5, 0.008), ring);
	bool shield = panel_heatshield || (heat_shield && local.z > 0.7);
	float panel = sin(floor(local.y * 0.5) * 9.73) * 0.025;
	float brushing = sin(UV.x * 1800.0) * 0.008;
	vec3 steel = vec3(0.63, 0.68, 0.71) + panel * 0.3 + brushing - seam * 0.055;
	vec2 tiles = vec2(UV.x * 64.0 + mod(floor(local.y * 2.0), 2.0) * 0.5, local.y * 2.0);
	vec2 edge = abs(fract(tiles) - 0.5);
	float grout = smoothstep(0.45, 0.49, max(edge.x, edge.y));
	ALBEDO = shield ? mix(vec3(0.035,0.043,0.05), vec3(0.012), grout) : steel;
	float patch = 0.6 + 0.4 * sin(local.y * 1.7 + UV.x * 47.0);
	// Keep patch variation after severe heating instead of saturating every steel plate.
	float scorch = smoothstep(0.02, 0.35, char_fraction) * (0.45 + 0.55 * patch);
	ALBEDO = mix(ALBEDO, vec3(0.075,0.048,0.033), scorch * 0.92);
	EMISSION = vec3(1.0,0.15,0.015) * smoothstep(900.0,1800.0,skin_temperature);
	METALLIC = shield ? 0.08 : mix(0.62,0.22,scorch);
	ROUGHNESS = shield ? 0.88 : mix(0.32 + seam * 0.16, 0.85, scorch);
}
