shader_type spatial;
// Stainless hull, panel seams, soot, hex heat-shield tiles and re-entry heat glow.
// primary_color / secondary_color stay the livery inputs used by the builder and QA M5.
uniform bool heat_shield = false;
uniform vec3 primary_color = vec3(0.86, 0.88, 0.9);
uniform vec3 secondary_color = vec3(0.1, 0.1, 0.12);
uniform float soot = 0.0;
uniform float heat = 0.0;
uniform float tile_glow = 0.0;
uniform float tile_step = 0.25;
uniform float tile_arc_deg = 116.5;
uniform float hull_metal = 1.0;
uniform float roughness_base = 0.28;
// Round 28 tank finishes: one shader for all 10 hangar finishes.
uniform bool finish_active = false;
uniform vec3 finish_base = vec3(0.93, 0.93, 0.94);
uniform vec3 finish_band = vec3(0.11, 0.11, 0.13);
uniform int finish_mode = 0;
uniform float finish_metallic = 0.3;
uniform float finish_roughness = 0.4;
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
	// 0.25 m hex tile grid on the windward shield side; arc angle is kept as a uniform
	// so the tile orientation follows the 105-128 degree heat-shield arc.
	float step_m = max(tile_step, 0.05);
	float arc = radians(tile_arc_deg);
	vec2 hp = vec2(local.x, local.y) / step_m;
	hp = vec2(hp.x * cos(arc) - hp.y * sin(arc), hp.x * sin(arc) + hp.y * cos(arc));
	vec2 hr = vec2(hp.x * 1.1547, hp.y + hp.x * 0.57735);
	vec2 hf = fract(hr) - 0.5;
	float hex = smoothstep(0.42, 0.48, max(abs(hf.x), abs(hf.y + hf.x * 0.5)));
	float tile = step(0.80, tile_hash(floor(local.y / step_m) + floor(local.x / step_m)));
	vec3 shield_col = mix(secondary_color * 0.25, secondary_color * 0.6, max(seam, tile * 0.35));
	shield_col = mix(shield_col, vec3(0.02, 0.02, 0.025), hex * 0.55);
	vec3 col = shield ? shield_col : steel;
	if (finish_active && !shield) {
		float band = 0.0;
		if (finish_mode == 1) {
			band = step(0.5, fract(local.y * 0.085 + 0.25));
		} else if (finish_mode == 2) {
			float by = floor(local.y * 0.16);
			float bx = floor(atan(local.x, local.z) * 5.0 + by * 0.5);
			band = mod(by + bx, 2.0) * step(0.5, fract(local.y * 0.045));
		}
		col = mix(finish_base, finish_band, band);
		col *= mix(0.82, 1.0, seam);
	}
	col = mix(col, vec3(0.035, 0.03, 0.028), clamp(soot, 0.0, 1.0) * 0.75);
	float glow = clamp(heat, 0.0, 1.5);
	vec3 hot = mix(vec3(0.45, 0.06, 0.02), vec3(1.0, 0.45, 0.12), clamp(glow, 0.0, 1.0));
	hot = mix(hot, vec3(1.0, 0.92, 0.72), clamp(glow - 0.7, 0.0, 1.0));
	ALBEDO = col;
	METALLIC = shield ? 0.15 : (finish_active ? finish_metallic : hull_metal);
	ROUGHNESS = shield ? 0.8 : (finish_active ? finish_roughness : roughness_base);
	EMISSION = hot * (tile_glow * 1.4 + glow * 0.35);
}
