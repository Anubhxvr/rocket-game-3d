shader_type sky;
uniform float altitude = 0.0;
float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1,311.7,74.7))) * 43758.5453); }
void sky() {
	float thin = smoothstep(12000.0, 80000.0, altitude);
	float elevation = max(EYEDIR.y, 0.0);
	vec3 horizon = mix(vec3(0.57,0.72,0.80), vec3(0.055,0.12,0.25),thin);
	vec3 zenith = mix(vec3(0.12,0.36,0.63), vec3(0.003,0.007,0.025),thin);
	vec3 color = mix(horizon,zenith,pow(elevation,0.4));
	if (EYEDIR.y < 0.0) color = mix(horizon, vec3(0.025,0.07,0.10), smoothstep(0.0,0.3,-EYEDIR.y));
	vec3 cell = floor(EYEDIR * 850.0);
	float star = step(0.9988, hash(cell)) * pow(max(0.0,1.0-length(fract(EYEDIR*850.0)-0.5)*1.6),3.0);
	color += vec3(star) * smoothstep(45000.0,100000.0,altitude) * smoothstep(0.0,0.3,elevation);
	if (LIGHT0_ENABLED) color += LIGHT0_COLOR * pow(max(dot(EYEDIR,LIGHT0_DIRECTION),0.0),1600.0) * 2.0;
	COLOR = color;
}
