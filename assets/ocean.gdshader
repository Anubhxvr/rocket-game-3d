shader_type spatial;
render_mode cull_disabled;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment() {
	float ripple = sin(world.x * 0.09 + TIME * 0.7) * sin(world.z * 0.13 + TIME * 0.5);
	ALBEDO = mix(vec3(0.025,0.12,0.17),vec3(0.07,0.26,0.31),ripple * 0.15 + 0.5);
	ROUGHNESS = 0.65;
	METALLIC = 0.15;
}
