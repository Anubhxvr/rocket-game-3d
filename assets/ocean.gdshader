shader_type spatial;
render_mode cull_disabled;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment() {
	// Analytic wave slopes perturb lighting without displacing the collision surface.
	float a = dot(world.xz, vec2(0.075, 0.035)) + TIME * 0.65 + sin(world.z * 0.009) * 1.8;
	float b = dot(world.xz, vec2(-0.19, 0.24)) + TIME * 1.1;
	float c = dot(world.xz, vec2(0.68, 0.4)) - TIME * 1.7;
	// Fade subpixel ripples to suppress shimmering at the horizon.
	vec2 slope = vec2(0.075, 0.035) * cos(a) * 0.22 / (1.0 + fwidth(a) * 2.0)
		+ vec2(-0.19, 0.24) * cos(b) * 0.13 / (1.0 + fwidth(b) * 2.0)
		+ vec2(0.68, 0.4) * cos(c) * 0.025 / (1.0 + fwidth(c) * 2.0);
	vec3 wave_normal = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(wave_normal, 0.0)).xyz);
	float coast = 70.0 + 30.0 * sin(world.z * 0.006) + 16.0 * sin(world.z * 0.017);
	float land_edge = coast + sin(world.z*0.00003)*2000.0*smoothstep(4000.0,16000.0,abs(world.z));
	if (world.x < land_edge - 50.0 && world.x > -250000.0 && abs(world.z) < 160000.0) { discard; }
	float offshore = max(0.0, world.x - coast);
	float deep = smoothstep(0.0, 320.0, offshore);
	vec3 water = mix(vec3(0.055, 0.24, 0.25), vec3(0.018, 0.095, 0.145), deep);
	float breaker = sin(offshore * 0.6 - TIME * 1.4 + sin(world.z * 0.08));
	float foam = smoothstep(0.78, 1.0, breaker) * (1.0 - smoothstep(2.0, 20.0, offshore));
	ALBEDO = mix(water, vec3(0.58, 0.72, 0.7), foam * 0.65);
	ROUGHNESS = mix(0.38, 0.62, foam);
	METALLIC = 0.05;
	SPECULAR = 0.7;
}
