shader_type spatial;
uniform bool earth = false;
varying vec3 terrain_position;
varying float terrain_up;
float hash_cell(vec2 p) {
	vec3 h = fract(vec3(p.xyx) * 0.1031);
	h += dot(h,h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}
float grain(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = vec4(hash_cell(cell),hash_cell(cell+vec2(1,0)),hash_cell(cell+vec2(0,1)),hash_cell(cell+vec2(1,1)));
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
void vertex() {
	terrain_position = VERTEX;
	terrain_up = NORMAL.y;
}
void fragment() {
	float footprint = max(length(dFdx(terrain_position.xz)),length(dFdy(terrain_position.xz)));
	// Fade subpixel grain to its mean so distant hills do not shimmer during warp/camera motion.
	float detail = mix(grain(terrain_position.xz * 0.35),0.5,smoothstep(0.7,3.0,footprint)) * 0.55;
	detail += mix(grain(terrain_position.xz * 2.0),0.5,smoothstep(0.15,0.6,footprint)) * 0.25 + grain(terrain_position.xz * 0.015) * 0.2;
	vec3 rock = earth ? vec3(0.29,0.28,0.23) : vec3(0.39,0.23,0.15);
	float exposed = 1.0 - smoothstep(0.88,0.995,terrain_up);
	ALBEDO = mix(COLOR.rgb,rock,exposed * 0.7) * mix(0.5,0.85,detail);
	ROUGHNESS = 0.96;
}
