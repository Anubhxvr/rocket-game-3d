shader_type spatial;
render_mode cull_disabled, unshaded;
// Round 2 curved ground/sea shader. One mesh, one shader: sea, coast, land, foam and an
// altitude-correct cloud overlay (analytic sphere intersection) blended together.
// Vertex curvature uses raw local VERTEX.xz only (no world_vertex_coords):
// exact sphere drop = R - sqrt(R^2 - d^2) = d^2 / (R + sqrt(R^2 - d^2)).
// Tier uniforms low_detail/detail_level are owned by QualityTier; theme values by PlanetTheme.

uniform float planet_radius = 0.0;
uniform float low_detail = 0.0;
uniform float detail_level = 0.0;
// Round 23 Intel High altitude LOD. perf_lod stays 0 on capable GPUs.
uniform float perf_lod = 0.0;
uniform float perf_altitude_m = 0.0;
uniform vec3 sun_dir = vec3(0.3, 0.5, 0.8);
uniform vec3 sun_color = vec3(1.0, 0.96, 0.88);
uniform vec3 sea_deep = vec3(0.012, 0.075, 0.22);
uniform vec3 sea_shallow = vec3(0.03, 0.26, 0.32);
uniform vec3 land_green = vec3(0.16, 0.33, 0.12);
uniform vec3 land_brown = vec3(0.36, 0.28, 0.17);
uniform vec3 sand_color = vec3(0.78, 0.70, 0.52);
uniform vec3 rock_color = vec3(0.42, 0.40, 0.38);
uniform vec3 foam_color = vec3(0.95, 0.97, 1.0);
uniform vec3 sky_horizon_color = vec3(0.58, 0.78, 0.94);
uniform vec3 sky_zenith_color = vec3(0.09, 0.31, 0.72);
uniform vec3 haze_color = vec3(0.82, 0.90, 0.97);
uniform vec3 rim_color = vec3(0.30, 0.60, 1.0);
uniform vec3 cloud_color = vec3(0.96, 0.97, 0.99);
uniform vec3 ambient_color = vec3(0.38, 0.48, 0.60);
uniform float airless = 0.0;
uniform float is_gas_giant = 0.0;
uniform float has_ocean = 0.0;
uniform float cloud_amount = 0.0;
uniform float cloud_height = 4500.0;
// Round 15 Layer 3 ground shadow: High tiled mask; Balanced one pad blob.
uniform sampler2D cloud_shadow_tex : filter_linear_mipmap, repeat_enable;
uniform float cloud_shadow_amount = 0.0;
uniform float cloud_shadow_strength = 0.22;
uniform float cloud_shadow_tile_m = 64000.0;
uniform float cloud_shadow_scroll = 0.0;
uniform float cloud_blob_strength = 0.0;
uniform vec2 cloud_blob_center = vec2(0.0);
uniform float cloud_blob_radius = 1400.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec2 v_local_xz;
varying float v_drop;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i);
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float x00 = mix(n000, n100, f.x);
	float x10 = mix(n010, n110, f.x);
	float x01 = mix(n001, n101, f.x);
	float x11 = mix(n011, n111, f.x);
	return mix(mix(x00, x10, f.y), mix(x01, x11, f.y), f.z);
}

float tri(float x) {
	// Triangle wave with the same period as sin(), cheap on software-like GPUs.
	return abs(fract(x * 0.15915494) * 2.0 - 1.0) * 2.0 - 1.0;
}

float terrain_fbm(vec2 p, float detail) {
	float f;
	if (detail > 1.5) {
		f = noise2(p) * 0.56 + noise2(p * 2.07 + vec2(5.2, 1.3)) * 0.29 + noise2(p * 4.15 + vec2(2.1, 8.4)) * 0.15;
	} else {
		f = noise2(p) * 0.64 + noise2(p * 2.07 + vec2(5.2, 1.3)) * 0.36;
	}
	return f;
}

float cloud_fbm(vec3 p, float octaves) {
	float f = noise3(p) * 0.62 + noise3(p * 2.03 + vec3(7.1, 3.3, 1.7)) * 0.38;
	if (octaves > 2.5) {
		f = f * 0.78 + noise3(p * 4.1 + vec3(2.3, 5.1, 9.7)) * 0.22;
	}
	if (octaves > 3.5) {
		f = f * 0.82 + noise3(p * 8.3 + vec3(4.7, 1.9, 6.1)) * 0.18;
	}
	return f;
}

// Earth coastline: land on -X, sea on +X. Same curve the props and shader use.
float coast_x(float z) {
	return 45.0 + 60.0 * sin(z * 0.0045) + 24.0 * sin(z * 0.013 + 1.3) + 8.0 * sin(z * 0.031 + 0.4);
}

void vertex() {
	vec2 p = VERTEX.xz;
	float d2 = dot(p, p);
	float R = max(planet_radius, 1.0);
	float drop = 0.0;
	vec3 n_local = vec3(0.0, 1.0, 0.0);
	if (planet_radius > 0.0) {
		float root = sqrt(max(R * R - d2, 0.0));
		drop = d2 / (R + root);
		n_local = normalize(vec3(p.x, max(root, 1.0), p.y));
	}
	VERTEX.y -= drop;
	v_drop = drop;
	v_local_xz = p;
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_world_pos = wp.xyz;
	v_world_normal = n_local; // model basis is identity (translation only)
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(n_local, 0.0)).xyz);
}

void fragment() {
	vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
	float dist_to_cam = length(cam_pos - v_world_pos);
	vec3 V = normalize(cam_pos - v_world_pos);
	vec3 N = normalize(v_world_normal);
	vec3 sun_d = normalize(sun_dir);
	vec2 w = v_world_pos.xz;
	float t = TIME;
	// Low and Balanced (web) use the cheaper ocean path; Mobile/High use full waves.
	bool cheap = low_detail > 0.5 || detail_level < 1.5;
	bool web_cheap = detail_level < 1.5;
	float octaves = detail_level > 2.5 ? 4.0 : (detail_level > 0.5 ? 3.0 : 2.0);
	// Intel High: two cloud octaves above 20 km; 4 octaves below stay unchanged.
	if (perf_lod > 0.5 && perf_altitude_m > 20000.0 && detail_level > 2.5) {
		octaves = 2.0;
	}

	vec3 albedo = land_green;
	vec3 emission = vec3(0.0);
	float roughness = 0.92;
	float specular = 0.0;
	bool gas = is_gas_giant > 0.5;
	bool ocean_world = has_ocean > 0.5 && !gas && airless < 0.5;
	// Intel High above 40 km: skip shore noise, wave normals, foam and whitecaps.
	bool high_alt_lod = perf_lod > 0.5 && perf_altitude_m > 40000.0;
	// Low-only workload path: analytic land/sea/glint (triangle waves, no noise,
	// no pow) plus the same 2-octave cloud shell. Balanced and High keep the full
	// ground shader.
	if (low_detail > 0.5) {
		vec3 a_low = land_green;
		vec3 e_low = vec3(0.0);
		if (gas) {
			float b = 0.5 + 0.5 * tri(w.y * 0.000085 + tri(w.x * 0.00003) * 1.3);
			vec3 c = mix(land_brown, sand_color, b);
			c = mix(c, sea_shallow, smoothstep(0.72, 1.0, b) * 0.55);
			a_low = c * (0.9 + 0.12 * tri(w.y * 0.00006 + w.x * 0.00012));
		} else if (airless > 0.5) {
			float m = 0.5 + 0.35 * tri(w.x * 0.00035 + 1.1) * tri(w.y * 0.00042 + 0.4);
			a_low = mix(land_brown, rock_color, smoothstep(0.32, 0.66, m));
			a_low *= 0.94 + 0.06 * tri(w.x * 0.0022 + w.y * 0.0018);
		} else {
			float n_mix = 0.5 + 0.24 * tri(w.x * 0.0007 + 0.5) * tri(w.y * 0.0009 + 1.3) + 0.14 * tri(w.y * 0.00035 + w.x * 0.0002 + 2.0);
			a_low = mix(land_green, land_brown, smoothstep(0.26, 0.78, n_mix) * 0.70);
			a_low = mix(a_low, rock_color, smoothstep(0.78, 0.96, n_mix) * 0.30);
			if (ocean_world) {
				float shore = 10.0 * tri(w.y * 0.021 + 1.7) + 3.0 * tri(w.y * 0.057 + 0.3);
				float far_w = smoothstep(2500.0, 20000.0, abs(w.y));
				float macro_coast = tri(w.y * 0.000055 + 0.6) * 7500.0 + tri(w.y * 0.00021 + 2.0) * 2200.0 + tri(w.y * 0.00063 + 4.0) * 600.0;
				float sd_low = w.x - (coast_x(w.y) + shore + far_w * macro_coast);
				float sand_w = smoothstep(14.0, 0.0, -sd_low) * 0.85;
				a_low = mix(a_low, sand_color, sand_w);
				if (sd_low > 0.0) {
					vec3 sea = mix(sea_deep, sea_shallow, smoothstep(220.0, 0.0, sd_low) * 0.75);
					float ndv = max(dot(N, V), 0.0);
					float f1 = 1.0 - ndv;
					float f2 = f1 * f1;
					float fresnel = 0.02 + 0.98 * f2 * f2 * f1;
					vec3 Rv = reflect(-V, N);
					vec3 sky_ref = mix(mix(sky_horizon_color, haze_color, 0.40), sky_zenith_color, sqrt(max(Rv.y, 0.0)));
					float rs = max(dot(normalize(Rv), sun_d), 0.0);
					float rs4 = rs * rs;
					rs4 *= rs4;
					float rs16 = rs4 * rs4;
					rs16 *= rs16;
					float glint = rs16 * 0.85 + rs4 * 0.10;
					float sun_up = clamp(sun_d.y * 2.2 + 0.15, 0.0, 1.0);
					e_low = sky_ref * fresnel * 0.85 * sun_up + sun_color * glint * (0.35 + 0.65 * fresnel) * sun_up;
					sea = mix(sea, mix(sky_horizon_color, haze_color, 0.5), smoothstep(12000.0, 180000.0, dist_to_cam) * 0.45);
					float swash = smoothstep(3.2, 0.0, abs(sd_low - 1.4 - 1.1 * tri(t * 0.9 + w.y * 0.03)));
					float foam = swash + 0.16 * smoothstep(0.74, 0.94, tri(sd_low * 0.16 - t * 1.2 + tri(w.y * 0.045) * 2.5)) * smoothstep(34.0, 4.0, sd_low);
					foam = clamp(foam, 0.0, 1.0);
					a_low = mix(sea * (1.0 - fresnel * 0.35), foam_color, foam);
					e_low = e_low * (1.0 - foam) + foam_color * foam * 0.20;
				}
			} else {
				float streaks = 0.5 + 0.5 * tri(w.x * 0.0016 + t * 0.0006 + tri(w.y * 0.00045) * 2.0);
				a_low = mix(a_low, mix(land_brown, sand_color, streaks), 0.40);
			}
		}
		// Low keeps the 2-octave cloud shell (same look as the web clouds) on top of
		// the analytic ground; only the land/sea shading below it is cheaper.
		if (planet_radius > 0.0 && cloud_amount > 0.01) {
			vec3 centre = MODEL_MATRIX[3].xyz + vec3(0.0, -planet_radius, 0.0);
			vec3 P = cam_pos - centre;
			vec3 d = normalize(v_world_pos - cam_pos);
			float ground_dist = length(v_world_pos - cam_pos);
			float Rc = planet_radius + cloud_height;
			float b = dot(P, d);
			float c = dot(P, P) - Rc * Rc;
			float disc = b * b - c;
			if (disc > 0.0) {
				float t_hit = -b - sqrt(disc);
				if (t_hit > 0.0 && t_hit < ground_dist) {
					vec3 Q = P + d * t_hit;
					vec3 nQ = normalize(Q);
					float grazing = abs(dot(nQ, d));
					float cloud_cell = max(planet_radius * 0.0024, 1000.0);
					vec2 p2 = Q.xz / cloud_cell;
					float f = noise2(p2) * 0.62 + noise2(p2 * 2.03 + vec2(7.1, 3.3)) * 0.38;
					float cov = clamp(cloud_amount, 0.0, 1.0);
					float thresh = mix(0.79, 0.54, cov);
					float fade = smoothstep(0.012, 0.09, grazing);
					float alpha = clamp(smoothstep(thresh, thresh + 0.19, f) * fade * cov * 0.90, 0.0, 0.88);
					float lit = clamp(dot(nQ, sun_d) * 0.5 + 0.55, 0.0, 1.0);
					vec3 cloud_col = mix(cloud_color * vec3(0.64, 0.70, 0.80), cloud_color * sun_color * 0.88, lit);
					cloud_col = mix(cloud_col, haze_color, smoothstep(0.30, 0.03, grazing) * 0.55);
					a_low = mix(a_low, cloud_col, alpha);
					e_low = mix(e_low, cloud_col * 0.20, alpha);
				}
			}
		}
		float limb_low = smoothstep(0.09, 0.004, max(dot(N, V), 0.0));
		e_low += rim_color * limb_low * (1.0 - airless) * 0.38;
		float ndl_low = max(dot(N, sun_d), 0.0);
		vec3 light_low = ambient_color + sun_color * (0.25 + 0.75 * ndl_low);
		ALBEDO = a_low * light_low + e_low;
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
	if (gas) {
		// Gas giants have no solid surface: banded cloud tops in the theme palette.
		float warp = noise2(w * 0.00004 + vec2(t * 0.002, 0.0)) * 4.2;
		float band = sin(w.y * 0.000085 + warp + sin(w.x * 0.00003) * 1.3);
		float swirl = noise2(w * 0.00025 + vec2(band * 2.0, t * 0.004)) - 0.5;
		float b = clamp(band * 0.5 + 0.5 + swirl * 0.35, 0.0, 1.0);
		vec3 c = mix(land_brown, sand_color, b);
		c = mix(c, sea_shallow, smoothstep(0.72, 1.0, b) * 0.55);
		c = mix(c, rock_color, smoothstep(0.28, 0.0, b) * 0.35);
		float streak = noise2(vec2(w.x * 0.0004 + t * 0.006, w.y * 0.00006)) - 0.5;
		albedo = c * (0.88 + streak * 0.28);
		roughness = 1.0;
	} else if (airless > 0.5) {
		// Airless rock: grey regolith with dark maria and crater-like rings.
		float mare = terrain_fbm(w * 0.00035, detail_level);
		float fine = noise2(w * 0.0022) - 0.5;
		float crater = abs(noise2(w * 0.0009 + 3.0) - 0.5) * 2.0;
		vec3 c = mix(land_brown, rock_color, smoothstep(0.32, 0.62, mare));
		c = mix(c, land_green, smoothstep(0.55, 0.8, crater) * 0.35);
		albedo = c * (0.86 + fine * (cheap ? 0.10 : 0.22));
		roughness = 0.96;
	} else {
		// Land everywhere (Earth land side or dry worlds). Macro patches come from
		// low-frequency noise; fine mottling fades out with distance so the view
		// from altitude stays smooth instead of turning into speckle.
		float n_macro = noise2(w * 0.00021 + vec2(4.3, 1.7));
		float n = web_cheap ? noise2(w * 0.00062) : terrain_fbm(w * 0.00062, detail_level);
		float n_mix = n * 0.62 + n_macro * 0.38;
		float fine = web_cheap ? (0.5 + 0.25 * sin(w.x * 0.013 + w.y * 0.011) * sin(w.y * 0.017 - w.x * 0.009)) : noise2(w * 0.008);
		float near_fade = clamp(1.0 - dist_to_cam / 40000.0, 0.0, 1.0);
		float patch_a = smoothstep(0.30, 0.76, n_mix) * 0.68;
		vec3 land = mix(land_green, land_brown, patch_a);
		land = mix(land, rock_color, smoothstep(0.78, 0.96, n_mix) * 0.35);
		land *= 0.95 + (fine - 0.5) * 0.14 * near_fade;
		albedo = land;
		roughness = 0.93;

		float sd = 0.0;
		if (ocean_world) {
			if (high_alt_lod) {
				// Cheap far ocean: same coast curve and sea/land colours, no detail work.
				float far_w_h = smoothstep(2500.0, 20000.0, abs(w.y));
				float macro_h = sin(w.y * 0.000055 + 0.6) * 7500.0 + sin(w.y * 0.00021 + 2.0) * 2200.0 + sin(w.y * 0.00063 + 4.0) * 600.0;
				float sd_h = w.x - (coast_x(w.y) + far_w_h * macro_h);
				float sand_h = smoothstep(16.0, 0.0, -sd_h) * 0.85;
				albedo = mix(albedo, sand_color, sand_h);
				if (sd_h > 0.0) {
					float shallow_h = smoothstep(240.0, 0.0, sd_h);
					vec3 sea_h = mix(sea_deep, sea_shallow, shallow_h * 0.72 + 0.05) * 0.96;
					float haze_h = smoothstep(12000.0, 180000.0, dist_to_cam) * 0.45;
					sea_h = mix(sea_h, mix(sky_horizon_color, haze_color, 0.5), haze_h);
					albedo = sea_h;
					emission = vec3(0.0);
					roughness = 1.0;
					specular = 0.0;
				}
			} else {
			float shore;
			if (web_cheap) {
				shore = 10.0 * sin(w.y * 0.021 + 1.7) + 3.0 * sin(w.y * 0.057 + 0.3);
			} else if (cheap) {
				shore = (noise2(w * 0.014) - 0.5) * 12.0;
			} else {
				shore = (noise2(w * 0.014) - 0.5) * 16.0 + (noise2(w * 0.065) - 0.5) * 4.0;
			}
			// Macro bays and headlands: keep the shoreline shaped near the pad (z ~ 0)
			// and grow multi-kilometre shifts farther along the coast so it stops
			// looking like a straight seam from altitude.
			float far_w = smoothstep(2500.0, 20000.0, abs(w.y));
			float macro_coast = sin(w.y * 0.000055 + 0.6) * 7500.0 + sin(w.y * 0.00021 + 2.0) * 2200.0 + sin(w.y * 0.00063 + 4.0) * 600.0;
			if (!web_cheap) {
				macro_coast += (noise2(vec2(w.y * 0.0009, 2.3)) - 0.5) * 400.0;
			}
			sd = w.x - (coast_x(w.y) + shore + far_w * macro_coast);
			// Beach and wet sand on the land side of the shoreline.
			float sand_detail = web_cheap ? (0.75 + 0.25 * sin(w.y * 0.09 + w.x * 0.05)) : noise2(w * 0.05);
			float sand_w = smoothstep(16.0, 0.0, -sd) * (0.72 + 0.28 * sand_detail);
			albedo = mix(albedo, sand_color * (0.88 + 0.16 * fine), sand_w);
			if (sd > 0.0) {
				// --- Ocean ---
				float shallow = smoothstep(240.0, 0.0, sd);
				float depth_n = web_cheap ? (0.5 + 0.5 * sin(w.y * 0.02 + t * 0.15)) : noise2(w * 0.02 + vec2(t * 0.03, 0.0));
				vec3 sea = mix(sea_deep, sea_shallow, clamp(shallow * 0.72 + depth_n * 0.10, 0.0, 1.0));
				float sea_mod = web_cheap ? (0.96 + 0.05 * sin(w.y * 0.004 + t * 0.04)) : (0.92 + 0.12 * noise2(w * 0.004));
				sea *= sea_mod;

				// Wave normals fade out by 45 km so the far sea stays smooth (no moire)
				// while near water and the sun glint keep their sparkle.
				float view_dist = dist_to_cam;
				float wave_fade = clamp(1.0 - view_dist / 45000.0, 0.0, 1.0);
				vec3 Nw = N;
				if (wave_fade > 0.001) {
					if (web_cheap) {
						// Web tiers: keep the smooth sphere normal so the glint stays a clean
						// path at every altitude (no periodic ripple pattern).
						Nw = N;
					} else if (!cheap) {
						vec2 wn = vec2(
							noise2(w * 0.020 + vec2(t * 0.22, 0.0)),
							noise2(w * 0.020 + vec2(9.0, -t * 0.19))
						) - 0.5;
						Nw = normalize(N + vec3(wn.x, 0.0, wn.y) * (detail_level > 2.5 ? 0.16 : 0.10) * wave_fade);
					} else {
						float wn = noise2(w * 0.016 + vec2(t * 0.2, 0.0)) - 0.5;
						Nw = normalize(N + vec3(wn, 0.0, -wn * 0.6) * 0.06 * wave_fade);
					}
				}
				float ndv = max(dot(Nw, V), 0.0);
				float f1 = 1.0 - ndv;
				float f2 = f1 * f1;
				float fresnel = 0.02 + 0.98 * f2 * f2 * f1;
				vec3 Rv = reflect(-V, Nw);
				vec3 sky_ref = mix(mix(sky_horizon_color, haze_color, 0.40), sky_zenith_color, pow(max(Rv.y, 0.0), 0.55));
				float rs = max(dot(normalize(Rv), sun_d), 0.0);
				// Sun glint without pow(): broad path plus tight sparkle.
				float rs2 = rs * rs;
				float rs4 = rs2 * rs2;
				float rs8 = rs4 * rs4;
				float rs16 = rs8 * rs8;
				float rs32 = rs16 * rs16;
				float rs64 = rs32 * rs32;
				float rs128 = rs64 * rs64;
				float rs256 = rs128 * rs128;
				float rs320 = rs256 * rs64;
				float glint = web_cheap ? (rs256 * 0.9 + rs64 * 0.9 + rs16 * 0.08) : (rs320 * 2.4 + rs64 * 0.12);
				float sun_up = clamp(sun_d.y * 2.2 + 0.15, 0.0, 1.0);
				vec3 ocean_em = sky_ref * fresnel * 0.85 * sun_up;
				ocean_em += sun_color * glint * (0.35 + 0.65 * fresnel) * sun_up;
				// Aerial haze softens the far sea and hides the horizon seam.
				float sea_haze = smoothstep(12000.0, 180000.0, view_dist) * 0.45;
				sea = mix(sea, mix(sky_horizon_color, haze_color, 0.5), sea_haze);

				// Animated shore foam: a thin swash line plus breaking bands.
				float swash = smoothstep(3.2, 0.0, abs(sd - 1.4 - 1.1 * sin(t * 0.9 + w.y * 0.03)));
				float break_phase = web_cheap ? (sin(w.y * 0.045 + w.x * 0.02) * 2.5) : (noise2(w * 0.05) * 3.0);
				float breaking = sin(sd * 0.16 - t * 1.2 + break_phase);
				float crest = smoothstep(0.72, 0.94, breaking) * smoothstep(38.0, 4.0, sd);
				float cap_val = web_cheap ? (0.5 + 0.5 * sin(w.x * 0.15 + t * 0.25) * sin(w.y * 0.13 - t * 0.2)) : noise2(w * 0.15 + vec2(t * 0.12, 0.0));
				float whitecap = smoothstep(0.90, 0.97, cap_val) * 0.06;
				float foam = clamp(swash + crest * 0.30 + whitecap, 0.0, 1.0);
				if (cheap) {
					foam = clamp(swash + crest * 0.24, 0.0, 1.0);
				}
				foam *= clamp(1.0 - view_dist / 500000.0, 0.35, 1.0);
				albedo = mix(sea * (1.0 - fresnel * 0.35), foam_color, foam);
				emission = ocean_em * (1.0 - foam) + foam_color * foam * 0.22;
				roughness = 1.0;
				specular = 0.0;
			}
			}
		} else {
			// Dry world: wind/dust streaks in the land palette.
			float streaks = web_cheap ? (0.5 + 0.5 * sin(w.x * 0.0016 + t * 0.0006 + sin(w.y * 0.00045) * 2.0)) : noise2(vec2(w.x * 0.0016 + t * 0.0006, w.y * 0.00045));
			vec3 dust = mix(land_brown, sand_color, smoothstep(0.42, 0.74, streaks));
			albedo = mix(albedo, dust, 0.45);
		}
	}

	// --- Cloud overlay over the ground/sea: analytic sphere intersection with the cloud shell ---
	if (planet_radius > 0.0 && cloud_amount > 0.01) {
		vec3 centre = MODEL_MATRIX[3].xyz + vec3(0.0, -planet_radius, 0.0);
		vec3 P = cam_pos - centre;
		vec3 d = normalize(v_world_pos - cam_pos);
		float ground_dist = length(v_world_pos - cam_pos);
		float Rc = planet_radius + cloud_height;
		float b = dot(P, d);
		float c = dot(P, P) - Rc * Rc;
		float disc = b * b - c;
		if (disc > 0.0) {
			float t_hit = -b - sqrt(disc);
			if (t_hit > 0.0 && t_hit < ground_dist) {
				vec3 Q = P + d * t_hit;
				vec3 nQ = normalize(Q);
				float grazing = abs(dot(nQ, d));
				float cloud_cell = max(planet_radius * 0.0024, 1000.0);
				float f;
				if (detail_level > 1.0) {
					vec3 p = vec3(Q.x / cloud_cell, (Q.y - planet_radius) / (cloud_cell * 0.5), Q.z / cloud_cell);
					f = cloud_fbm(p, octaves);
				} else {
					// Web tiers: same analytic shell hit, cheaper 2D fbm (2 octaves).
					vec2 p2 = Q.xz / cloud_cell;
					f = noise2(p2) * 0.62 + noise2(p2 * 2.03 + vec2(7.1, 3.3)) * 0.38;
				}
				float cov = clamp(cloud_amount, 0.0, 1.0);
				float thresh = mix(0.79, 0.54, cov);
				float fade = smoothstep(0.012, 0.09, grazing);
				float alpha = clamp(smoothstep(thresh, thresh + 0.19, f) * fade * cov * 0.90, 0.0, 0.88);
				float lit = clamp(dot(nQ, sun_d) * 0.5 + 0.55, 0.0, 1.0);
				vec3 cloud_col = mix(cloud_color * vec3(0.64, 0.70, 0.80), cloud_color * sun_color * 0.88, lit);
				cloud_col = mix(cloud_col, haze_color, smoothstep(0.30, 0.03, grazing) * 0.55);
				albedo = mix(albedo, cloud_col, alpha);
				emission = mix(emission, cloud_col * 0.20, alpha);
			}
		}
	}

	// Thin bright atmosphere rim along the curved horizon (grazing view angles).
	float limb = smoothstep(0.09, 0.004, max(dot(N, V), 0.0));
	emission += rim_color * limb * (1.0 - airless) * 0.38;

	// Unshaded custom lighting: warm sun diffuse + theme ambient. This keeps the huge
	// curved ground cheap (no per-pixel engine light/shadow pass) on every tier.
	float ndl = max(dot(N, sun_d), 0.0);
	vec3 light = ambient_color + sun_color * (0.25 + 0.75 * ndl);
	float cloud_shadow = 1.0;
	if (cloud_shadow_amount > 0.001 && cloud_shadow_tile_m > 1.0) {
		vec2 shadow_uv = w / cloud_shadow_tile_m + vec2(TIME * cloud_shadow_scroll, 0.0);
		float sm = texture(cloud_shadow_tex, shadow_uv).r;
		cloud_shadow *= 1.0 - clamp(cloud_shadow_strength * cloud_shadow_amount * sm, 0.0, 0.5);
	}
	if (cloud_blob_strength > 0.001) {
		float bd = length(w - cloud_blob_center) / max(cloud_blob_radius, 1.0);
		float blob = smoothstep(1.0, 0.0, bd);
		cloud_shadow *= 1.0 - clamp(cloud_blob_strength * blob, 0.0, 0.5);
	}
	ALBEDO = albedo * light * cloud_shadow + emission;
	}
}
