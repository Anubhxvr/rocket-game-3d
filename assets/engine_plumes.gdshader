shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float throttle = 0.0;
uniform float expansion = 1.0;
uniform vec3 nozzle = vec3(0.0, 1.0, 0.0);
varying float active;
varying float seed;
void vertex() {
	active = INSTANCE_CUSTOM.r;
	seed = INSTANCE_CUSTOM.g;
	float t = 0.5 - VERTEX.y;
	float length = throttle * (12.0 + expansion * 3.0);
	vec3 radial = vec3(VERTEX.x, 0.0, VERTEX.z) * (1.0 + t * (expansion - 1.0));
	vec3 direction = mix(vec3(0.0,1.0,0.0), nozzle, INSTANCE_CUSTOM.b);
	VERTEX = radial - direction * t * length;
	if (active < 0.5 || throttle < 0.01) VERTEX = vec3(0.0);
}
void fragment() {
	float pulse = 0.9 + 0.1 * sin(TIME * 43.0 + seed * 9.0 + UV.y * 12.0);
	float diamonds = pow(max(0.0, sin(UV.y * 40.0 - TIME * 5.0 + seed)), 8.0);
	ALBEDO = mix(vec3(0.30, 0.52, 1.0), vec3(1.0, 0.75, 0.52), UV.y) + diamonds * 0.45;
	ALPHA = active * smoothstep(0.01, 0.1, throttle) * sin(UV.y * 3.14159) * pulse * 0.7;
}
