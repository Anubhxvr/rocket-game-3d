shader_type spatial;
varying vec3 local;
void vertex() { local = VERTEX; }
void fragment() {
	vec3 coat = vec3(0.085,0.115,0.135);
	if (local.y > 1.9) {
		float r = length(local.xz);
		float aa = max(fwidth(r), 0.04);
		float ring = 1.0 - smoothstep(0.45, 0.45 + aa, abs(r - 16.5));
		float dash = step(0.45, fract(atan(local.z, local.x) * 12.0 / 3.14159265));
		float outer = (1.0 - smoothstep(0.18, 0.18 + aa, abs(r - 19.0))) * dash;
		float crosshair = (1.0 - smoothstep(0.22,0.22 + aa,min(abs(local.x),abs(local.z)))) * (1.0 - smoothstep(3.0,3.5,r));
		float scorch = exp(-r * r / 35.0) * 0.4;
		coat *= 1.0 - scorch;
		coat = mix(coat, vec3(0.84,0.72,0.42), ring);
		coat = mix(coat, vec3(0.69,0.76,0.77), max(outer, crosshair));
	}
	ALBEDO = coat;
	METALLIC = 0.25;
	ROUGHNESS = 0.8;
}
