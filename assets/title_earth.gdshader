shader_type spatial;
render_mode unshaded, cull_back;
uniform vec3 sun_dir = vec3(0.62, 0.34, -0.70);
uniform vec3 ocean_color : source_color = vec3(0.025, 0.085, 0.17);
uniform vec3 land_color : source_color = vec3(0.16, 0.22, 0.16);
uniform vec3 cloud_color : source_color = vec3(0.86, 0.90, 0.94);
uniform vec3 atmosphere_color : source_color = vec3(0.32, 0.62, 1.0);
varying vec3 world_normal;
varying vec3 world_pos;
float hash(vec3 p) { p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3)); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i + vec3(0,0,0)), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { return noise(p) * 0.55 + noise(p * 2.07) * 0.28 + noise(p * 4.13) * 0.17; }
void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 n = normalize(world_normal);
	vec3 s = normalize(sun_dir);
	float ndl = dot(n, s);
	float day = smoothstep(-0.18, 0.42, ndl);
	float land = smoothstep(0.50, 0.60, fbm(n * 3.1 + vec3(1.7, 0.3, 2.2)));
	vec3 base = mix(ocean_color, land_color, land);
	float clouds = smoothstep(0.54, 0.72, fbm(n * 5.2 + vec3(4.1, 1.3, 0.7)));
	base = mix(base, cloud_color, clouds * 0.58);
	vec3 col = base * (0.06 + day * 1.15);
	// Night side: faint city lights on land.
	float night = 1.0 - day;
	col += vec3(1.0, 0.72, 0.38) * land * night * 0.035 * smoothstep(0.62, 0.8, noise(n * 28.0));
	// Atmospheric limb.
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.2);
	col += atmosphere_color * rim * (0.22 + day * 1.05);
	ALBEDO = col;
}
