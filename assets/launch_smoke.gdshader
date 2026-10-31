shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float smoke_time = 0.0;
varying float opacity;
float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
void vertex() {
	float id = float(INSTANCE_ID);
	float age = mod(max(0.0, smoke_time - id * 0.06), 8.0);
	float angle = hash(id + 1.0) * 6.2831853;
	vec3 drift = vec3(cos(angle),0.0,sin(angle)) * age * (4.0 + hash(id+2.0)*5.0);
	drift += vec3(age*4.0, age*age*0.5, 0.0);
	vec3 center = (VIEW_MATRIX * MODEL_MATRIX * vec4(drift, 1.0)).xyz;
	float size = 6.0 + age * 4.0;
	POSITION = PROJECTION_MATRIX * vec4(center + vec3(VERTEX.xy*size,0.0),1.0);
	opacity = smoothstep(0.0,0.5,age) * (1.0-smoothstep(5.0,8.0,age));
	opacity *= step(id*0.06, smoke_time) * (1.0-smoothstep(14.0,22.0,smoke_time));
}
void fragment() {
	float r = length(UV*2.0-1.0);
	float billow = 0.9 + 0.1*sin(UV.x*21.0+sin(UV.y*19.0));
	ALBEDO = mix(vec3(0.42,0.45,0.46),vec3(0.83,0.84,0.82),UV.y);
	ALPHA = (1.0-smoothstep(0.1,1.0,r))*opacity*billow*0.45;
}
