shader_type spatial;
uniform bool sand = false;
varying vec3 world;
float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(cell, vec2(127.1,311.7)), dot(cell + vec2(1,0), vec2(127.1,311.7)), dot(cell + vec2(0,1), vec2(127.1,311.7)), dot(cell + vec2(1), vec2(127.1,311.7)))) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float patches = noise(world.xz * 0.013) * 0.7 + noise(world.xz * 0.09) * 0.3;
	patches = mix(patches, 0.5, smoothstep(3000.0,15000.0,length(VERTEX)));
	vec3 ground = mix(vec3(0.14,0.20,0.13), vec3(0.34,0.36,0.22), patches);
	float coast = 70.0 + 30.0 * sin(world.z * 0.006) + 16.0 * sin(world.z * 0.017);
	float dry = smoothstep(0.0, 32.0, coast - world.x);
	vec3 beach = mix(vec3(0.29,0.29,0.23), vec3(0.59,0.54,0.39), dry) * (0.93 + patches * 0.14);
	ALBEDO = sand ? beach : ground;
	ROUGHNESS = 0.95;
}
