shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

// Round 16b planet ring: radial strip texture on an annulus, sun tint and
// planet shadow on the ring. UV.x = radial 0..1 (inner to outer).

uniform sampler2D ring_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 sun_dir = vec3(0.0, 0.5, 0.8);
uniform vec3 sun_color = vec3(1.0, 0.95, 0.84);
uniform vec3 ambient_color = vec3(0.12, 0.12, 0.14);
uniform vec3 planet_center = vec3(0.0);
uniform float planet_radius = 1.0;
uniform vec3 ring_axis = vec3(0.0, 1.0, 0.0);
uniform float ring_opacity = 1.0;
uniform float planet_shadow_strength = 1.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 tex = texture(ring_tex, UV);
	vec3 sd = normalize(sun_dir);
	vec3 rel = world_pos - planet_center;
	vec3 axis = normalize(ring_axis);
	float ndl = abs(dot(axis, sd));
	float lit = 0.24 + 0.86 * ndl;

	// Planet shadow: point is on the anti-sun side and within the planet disc.
	float along = dot(rel, sd);
	vec3 perp = rel - sd * along;
	float pr = length(perp) / max(planet_radius, 0.001);
	float behind = 1.0 - smoothstep(-0.03, 0.03, along / max(planet_radius, 0.001));
	float disc = 1.0 - smoothstep(0.94, 1.04, pr);
	float shadow = clamp(behind * disc * planet_shadow_strength, 0.0, 1.0);

	vec3 col = tex.rgb * (ambient_color + sun_color * lit) * mix(1.0, 0.10, shadow);
	ALBEDO = col;
	ALPHA = clamp(tex.a * ring_opacity * (1.0 - 0.55 * shadow), 0.0, 1.0);
}
