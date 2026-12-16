shader_type spatial;
// Panel seams and flush heat-shield tiles. Values stay close to the original look.
uniform bool heat_shield = false;
uniform vec3 primary_color = vec3(0.86, 0.88, 0.9);
uniform vec3 secondary_color = vec3(0.1, 0.1, 0.12);
varying vec3 local;

float tile_hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }

void vertex() { local = VERTEX; }

void fragment() {
	float seam = smoothstep(0.025, 0.055, abs(fract(local.y * 0.5) - 0.5));
	float fine = smoothstep(0.015, 0.035, abs(fract(local.y * 2.0) - 0.5));
	bool shield = heat_shield && local.z > 0.7;
	// Baseline stainless keeps the original steel values; other liveries tint the hull.
	vec3 steel = mix(primary_color * vec3(0.279, 0.33, 0.356), primary_color * vec3(0.674, 0.716, 0.733), seam);
	steel += vec3(0.035) * fine * seam;
	float tile = step(0.80, tile_hash(floor(local.y * 3.0) + floor(local.x * 1.5)));
	vec3 shield_col = mix(secondary_color * 0.25, secondary_color * 0.6, max(seam, tile * 0.35));
	ALBEDO = shield ? shield_col : steel;
	METALLIC = shield ? 0.15 : 0.75;
	ROUGHNESS = shield ? 0.8 : 0.38;
}
