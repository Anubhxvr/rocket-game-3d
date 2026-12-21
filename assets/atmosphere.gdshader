shader_type sky;
render_mode use_half_res_pass;
// Round 2 sky: altitude-driven gradient from physics density, pale haze band, thin bright limb,
// sun disc (0.5 deg) with glow and sunset colour, stars that fade in as air thins (density based,
// no hardcoded altitude/radius), and an analytic sphere-intersected 3D noise cloud layer.
// Tier uniforms (low_detail, cloud_octaves, cloud_cirrus) are owned by QualityTier.
// PlanetTheme sets the physical and palette uniforms.

uniform float altitude = 0.0;
uniform float planet_radius = 0.0;
uniform float atmosphere_top = 50000.0;
uniform float scale_height = 7500.0;
uniform float surface_density = 0.0;
uniform float star_surface = 0.0;
uniform float low_detail = 0.0;
uniform vec3 zenith_color = vec3(0.09, 0.31, 0.72);
uniform vec3 horizon_color = vec3(0.58, 0.78, 0.94);
uniform vec3 deep_blue = vec3(0.025, 0.10, 0.32);
uniform vec3 haze_color = vec3(0.82, 0.90, 0.97);
uniform vec3 space_zenith = vec3(0.001, 0.002, 0.006);
uniform vec3 space_horizon = vec3(0.006, 0.015, 0.04);
uniform vec3 rim_color = vec3(0.35, 0.62, 1.0);
uniform vec3 sun_color = vec3(1.0, 0.96, 0.88);
uniform vec3 sunset_color = vec3(1.0, 0.52, 0.25);
// Round 49: below the horizon uses the same horizon + haze seam as the ground sea far field.
uniform vec3 below_color = vec3(0.58, 0.78, 0.94);
uniform vec3 cloud_color = vec3(0.96, 0.97, 0.99);
uniform vec3 star_color = vec3(1.0);
uniform float cloud_amount = 0.0;
uniform float cloud_height = 4500.0;
uniform float cloud_octaves = 2.0;
uniform float cloud_cirrus = 0.0;
uniform float cloud_2d = 0.0;
uniform float glow_strength = 1.0;
// Round 15 Layer 0 sky cirrus: High runs 3-octave fBm in the half-res pass;
// Balanced samples the baked cirrus channel once; Low keeps cirrus_mode 0.
uniform sampler2D sky_noise_tex : filter_linear_mipmap, repeat_enable;
uniform float cirrus_mode = 0.0;
uniform float cirrus_fade_alt = 25000.0;
uniform float cirrus_strength = 0.35;
uniform vec3 cirrus_color = vec3(0.96, 0.97, 1.0);
uniform vec3 cirrus_warm_color = vec3(1.0, 0.54, 0.42);

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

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

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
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

// Analytic sphere intersection: returns hit distance or -1. Camera is at height `h` above a
// sphere of radius planet_radius; the cloud shell is at planet_radius + shell_h.
float intersect_shell(vec3 dir, float radius_cam, float shell_radius, out float grazing) {
	grazing = 0.0;
	vec3 origin = vec3(0.0, radius_cam, 0.0);
	float b = dot(origin, dir);
	float c = radius_cam * radius_cam - shell_radius * shell_radius;
	float disc = b * b - c;
	if (disc <= 0.0) {
		return -1.0;
	}
	float root = sqrt(disc);
	float t = -1.0;
	if (radius_cam > shell_radius) {
		// Camera above the layer: looking down at the near (top) side.
		t = -b - root;
	} else if (dir.y > 0.001) {
		// Camera below the layer: only upward rays reach the underside/top.
		t = -b + root;
	}
	if (t <= 0.0) {
		return -1.0;
	}
	vec3 q = origin + dir * t;
	vec3 n = normalize(q);
	grazing = abs(dot(n, dir));
	return t;
}

vec4 cirrus_layer(vec3 dir, vec3 sdir, float fade, float high_mode, float elev) {
	if (fade <= 0.001 || elev <= 0.001) {
		return vec4(0.0);
	}
	float az = atan(dir.x, -dir.z);
	float el = asin(clamp(dir.y, -1.0, 1.0));
	vec2 uv = vec2(az / 6.2831853 + 0.5, el / 3.1415926 + 0.5);
	vec2 p = vec2(uv.x * 2.6, uv.y * 8.0);
	float streak;
	if (high_mode > 0.5) {
		// 3-octave 2D fbm from the 256 tileable noise map in the half-res pass.
		float n1 = texture(sky_noise_tex, p).r;
		float n2 = texture(sky_noise_tex, p * vec2(2.03, 1.87) + vec2(0.37, 0.11)).r;
		float n3 = texture(sky_noise_tex, p * vec2(4.11, 3.71) + vec2(0.71, 0.43)).r;
		float f = n1 * 0.56 + n2 * 0.29 + n3 * 0.15;
		f += (n1 - 0.5) * 0.12 * sin(uv.x * 9.0);
		streak = smoothstep(0.50, 0.78, f) * 0.36;
	} else {
		// Balanced: one baked cirrus sample from the same map, no fBm.
		float n = texture(sky_noise_tex, vec2(p.x, p.y * 0.65)).g;
		streak = smoothstep(0.38, 0.78, n) * 0.24;
	}
	float sd = max(dot(dir, sdir), 0.0);
	float s2 = sd * sd;
	float s4 = s2 * s2;
	float s8 = s4 * s4;
	float warm = clamp(s8 * 0.8 + s4 * 0.14, 0.0, 1.0);
	float horizon_fade = smoothstep(0.0, 0.16, elev);
	float alpha = clamp(streak * (0.65 + 0.55 * warm) * cirrus_strength * fade * horizon_fade, 0.0, 0.5);
	vec3 col = mix(cirrus_color, cirrus_warm_color, warm);
	return vec4(col, alpha);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 light_dir = vec3(0.3, 0.5, 0.8);
	if (LIGHT0_ENABLED) {
		light_dir = normalize(LIGHT0_DIRECTION);
	}
	float cirrus_fade = clamp(1.0 - smoothstep(cirrus_fade_alt - 7000.0, cirrus_fade_alt, altitude), 0.0, 1.0);
	// Round 39 defect 4: sky cuts follow the true horizon elevation (dir.y + dip)
	// so no layer starts or stops on a straight line in vacuum.
	float dip_early = 0.0;
	if (planet_radius > 0.0) {
		float hr_dip = max(altitude, 0.0) / planet_radius;
		dip_early = sqrt(max(2.0 * hr_dip + hr_dip * hr_dip, 0.0));
	}
	float elev = dir.y + dip_early;
	float l0_mode = cirrus_mode;
	if (l0_mode < 0.5 && cloud_cirrus > 0.5) {
		l0_mode = 1.0;
	}
	if (AT_HALF_RES_PASS) {
		if (l0_mode > 0.5 && l0_mode < 1.5) {
			vec4 hc = cirrus_layer(dir, light_dir, cirrus_fade, 1.0, elev);
			COLOR = hc.rgb;
			ALPHA = hc.a;
		} else {
			COLOR = vec3(0.0);
			ALPHA = 0.0;
		}
	} else {
	float H = max(scale_height, 1.0);
	float h = max(altitude, 0.0);
	float rel = surface_density > 0.0 ? exp(-h / H) : 0.0;
	float density = surface_density * rel;
	float atmo = surface_density > 0.0 ? 1.0 : 0.0;
	// Horizon elevation (dir.y + dip) is computed above, before the half-res pass.

	// --- Gradient: surface blue -> deep blue -> black space ---
	vec3 deep = mix(zenith_color, deep_blue, smoothstep(0.55, 0.06, rel));
	vec3 zenith = mix(deep, space_zenith, smoothstep(0.012, 0.0008, rel));
	float up = max(elev, 0.0);
	float elev_curve = low_detail > 0.5 ? up : sqrt(up);
	vec3 horizon_band = mix(horizon_color, space_horizon, smoothstep(0.10, 0.001, rel));
	vec3 col = mix(horizon_band, zenith, elev_curve);

	// Pale haze band hugging the horizon (thicker near the surface, thin at altitude).
	float haze_sharp = mix(34.0, 20.0, smoothstep(0.0, 0.4, rel));
	float band = exp(-up * haze_sharp);
	col += haze_color * band * (0.16 + 0.34 * smoothstep(0.02, 0.45, rel)) * atmo;

	// Thin bright limb on the horizon; stays visible when the sky is already black.
	// The below-horizon seam mix comes after this so the sky lands on the ground's
	// exact far sea colour under the horizon.
	float limb = exp(-up * 190.0);
	col += rim_color * limb * (0.38 + 0.55 * smoothstep(0.01, 0.5, rel)) * atmo;

	// Below the true horizon: fade to the same horizon + haze seam the ground
	// shader uses at distance. The old dark navy below_color drew a wedge at the limb.
	if (elev < 0.0) {
		vec3 seam_below = mix(horizon_color, haze_color, 0.5);
		seam_below = mix(seam_below, space_horizon, smoothstep(0.10, 0.001, rel));
		col = mix(col, seam_below, smoothstep(0.0, 0.18, -elev));
	}

	// --- Sun disc (0.5 degrees diameter), glow and sunset tint ---
	vec3 sun_dir = vec3(0.3, 0.5, 0.8);
	if (LIGHT0_ENABLED) {
		sun_dir = normalize(LIGHT0_DIRECTION);
	}
	float sun_dot = dot(dir, sun_dir);
	float sun_low = 1.0 - smoothstep(0.10, 0.42, sun_dir.y);
	vec3 sun_tint = mix(sun_color, sunset_color, sun_low * 0.85);
	if (LIGHT0_ENABLED && sun_dot > 0.5) {
		// Glow from multiplication chains (avoid pow(): much cheaper on web shaders).
		float s2 = sun_dot * sun_dot;
		float s4 = s2 * s2;
		float s8 = s4 * s4;
		float s16 = s8 * s8;
		float s32 = s16 * s16;
		float s64 = s32 * s32;
		float glow = s4 * s2 * sun_dot * 0.16 + s32 * s16 * 0.30;
		if (sun_dot > 0.86) {
			float s128 = s64 * s64;
			float s256 = s128 * s128;
			glow += s256 * s256 * s128 * s64 * 0.85;
		}
		col += sun_tint * glow * (0.6 + 0.4 * atmo) * glow_strength;
	}
	if (LIGHT0_ENABLED) {
		// cos(0.25 deg) = 0.99999048, cos(0.235 deg) = 0.99999159
		float disc = smoothstep(0.99999048, 0.99999159, sun_dot);
		if (disc > 0.0) {
			col = mix(col, sun_tint * 12.0, disc);
		}
	}

	// --- Stars: fade in as air density drops; airless worlds always show stars ---
	float star_vis = max(star_surface, 1.0 - smoothstep(0.00006, 0.0007, density));
	if (star_vis > 0.001 && elev > -0.12) {
		vec3 sdir = dir * 380.0;
		vec3 scell = floor(sdir);
		float sh = fract(sin(dot(scell, vec3(127.1, 311.7, 74.7))) * 43758.5453);
		float big = step(0.9938, sh);
		vec3 sf = fract(sdir) - 0.5;
		float score = max(0.0, 1.0 - length(sf) * 1.55);
		float star = big * score * score * score * (0.6 + 1.5 * fract(sh * 97.3));
		col += star_color * star * star_vis * smoothstep(-0.12, 0.08, elev);
	}

	// --- Clouds: analytic sphere-intersected 3D noise layer ---
	// Sky clouds are only visible from below the deck; above it the ground shader
	// draws the cloud tops over the surface, so skip the sky cloud cost there.
	if (planet_radius > 0.0 && cloud_amount > 0.01 && max(altitude, 0.0) < cloud_height) {
		float grazing = 0.0;
		float radius_cam = planet_radius + max(altitude, 0.0);
		float t = intersect_shell(dir, radius_cam, planet_radius + cloud_height, grazing);
		if (t > 0.0) {
			vec3 origin = vec3(0.0, radius_cam, 0.0);
			vec3 Q = origin + dir * t;
			vec3 q = normalize(Q);
			// Physical cloud scale (about 0.15% of planet radius per noise cell) so
			// clouds change across a 30-degree sky at low altitude and across the
			// whole visible globe from 80 km.
			float cloud_cell = max(planet_radius * 0.0015, 1000.0);
			float f;
			if (cloud_2d > 0.5) {
				// Web tiers: same analytic shell hit, cheaper 2D fbm (2 octaves).
				vec2 p2 = Q.xz / cloud_cell;
				f = noise2(p2) * 0.62 + noise2(p2 * 2.03 + vec2(7.1, 3.3)) * 0.38;
			} else {
				vec3 p = vec3(Q.x / cloud_cell, (Q.y - planet_radius) / (cloud_cell * 0.5), Q.z / cloud_cell);
				f = cloud_fbm(p, cloud_octaves);
			}
			float cov = clamp(cloud_amount, 0.0, 1.0);
			float thresh = mix(0.80, 0.56, cov);
			float fade = smoothstep(0.015, 0.11, grazing);
			float alpha = smoothstep(thresh, thresh + 0.22, f) * fade * cov * 0.94;
			// Slight warm sun shading and blue shadow fill.
			float lit = clamp(dot(q, sun_dir) * 0.5 + 0.55, 0.0, 1.0);
			vec3 cloud_col = mix(cloud_color * vec3(0.62, 0.68, 0.78), cloud_color * sun_tint, lit);
			cloud_col = mix(cloud_col, haze_color, smoothstep(0.30, 0.03, grazing) * 0.55);
			col = mix(col, cloud_col, clamp(alpha, 0.0, 0.96));

		}
	}

	// Layer 0: High blends the half-res cirrus; Balanced samples baked cirrus once.
	if (l0_mode > 1.5) {
		vec4 bc = cirrus_layer(dir, light_dir, cirrus_fade, 0.0, elev);
		col = mix(col, bc.rgb, bc.a * 0.75);
	} else if (l0_mode > 0.5 && l0_mode < 1.5) {
		if (AT_CUBEMAP_PASS) {
			vec4 hc2 = cirrus_layer(dir, light_dir, cirrus_fade, 1.0, elev);
			col = mix(col, hc2.rgb, hc2.a * 0.55);
		} else {
			col += HALF_RES_COLOR.rgb * HALF_RES_COLOR.a;
		}
	}

	// Airless worlds can still show a faint horizon edge below (ground is separate mesh).
	COLOR = col;
	}
}
