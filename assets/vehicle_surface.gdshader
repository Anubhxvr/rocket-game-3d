shader_type spatial;
uniform bool heat_shield = false;
varying vec3 local;
void vertex() { local = VERTEX; }
void fragment() {
	float seam = smoothstep(0.025,0.055,abs(fract(local.y * 0.5)-0.5));
	bool shield = heat_shield && local.z > 0.7;
	vec3 steel = mix(vec3(0.24,0.29,0.32),vec3(0.58,0.63,0.66),seam);
	ALBEDO = shield ? mix(vec3(0.025,0.03,0.035),vec3(0.055),seam) : steel;
	METALLIC = shield ? 0.15 : 0.75;
	ROUGHNESS = shield ? 0.8 : 0.38;
}
