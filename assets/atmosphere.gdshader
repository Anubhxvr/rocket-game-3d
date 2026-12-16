shader_type sky;
// Earth defaults reproduce the previous sky exactly. PlanetTheme can retint the
// palette and the atmosphere thickness per planet without touching this file.
uniform float altitude = 0.0;
uniform float atmosphere_top = 50000.0;
uniform vec3 datum_horizon = vec3(0.57, 0.72, 0.80);
uniform vec3 datum_zenith = vec3(0.12, 0.36, 0.63);
uniform vec3 space_horizon = vec3(0.055, 0.12, 0.25);
uniform vec3 space_zenith = vec3(0.003, 0.007, 0.025);
uniform vec3 below_color = vec3(0.025, 0.07, 0.10);
uniform vec3 star_color = vec3(1.0);
uniform float star_surface = 0.0;
uniform float star_gain = 1.0;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }

void sky() {
	float top = max(atmosphere_top, 1.0);
	float thin = smoothstep(0.0, top, altitude);
	float elevation = max(EYEDIR.y, 0.0);
	vec3 horizon = mix(datum_horizon, space_horizon, thin);
	vec3 zenith = mix(datum_zenith, space_zenith, thin);
	vec3 color = mix(horizon, zenith, pow(elevation, 0.4));
	if (EYEDIR.y < 0.0) color = mix(horizon, below_color, smoothstep(0.0, 0.3, -EYEDIR.y));
	vec3 cell = floor(EYEDIR * 850.0);
	float star = step(0.9988, hash(cell)) * pow(max(0.0, 1.0 - length(fract(EYEDIR * 850.0) - 0.5) * 1.6), 3.0);
	float star_vis = max(smoothstep(top * 0.2, top * 0.84, altitude), star_surface);
	color += star_color * star * star_vis * star_gain * smoothstep(0.0, 0.3, elevation);
	if (LIGHT0_ENABLED) color += LIGHT0_COLOR * pow(max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0), 1600.0) * 2.0;
	COLOR = color;
}
