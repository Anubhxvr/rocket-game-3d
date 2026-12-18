shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

// Round 16b planet surface: albedo, detail micro-normal + roughness, sun
// terminator, rim/atmosphere, night lights, polar caps and ring shadow.
// Sun direction is a uniform (world space) so the node is self-lit.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D night_tex : source_color, hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D ring_shadow_tex : hint_default_white, filter_linear, repeat_disable;
uniform bool has_detail = false;
uniform bool has_night = false;
uniform bool use_atlas = false;
uniform vec2 atlas_grid = vec2(4.0, 3.0);
uniform vec2 atlas_cell = vec2(0.0, 0.0);
uniform float longitude_wrap = 1.0;
uniform vec3 sun_dir = vec3(0.0, 0.5, 0.8);
uniform vec3 sun_color = vec3(1.0, 0.96, 0.88);
uniform vec3 ambient_color = vec3(0.08, 0.09, 0.12);
uniform vec3 rim_color = vec3(0.30, 0.60, 1.0);
uniform float rim_strength = 0.5;
uniform float rim_power = 3.0;
uniform vec3 atmosphere_color = vec3(0.86, 0.92, 0.97);
uniform float atmosphere_strength = 0.5;
uniform float night_strength = 0.0;
uniform float base_roughness = 0.85;
uniform float detail_normal_strength = 0.55;
uniform vec3 cap_color = vec3(0.94, 0.96, 1.0);
uniform float cap_strength = 0.0;
uniform float cap_north_cos = 1.0;
uniform float cap_south_cos = 1.0;
uniform float planet_radius = 1.0;
uniform bool ring_shadow_enabled = false;
uniform float ring_inner_r = 0.0;
uniform float ring_outer_r = 0.0;
uniform float ring_shadow_strength = 0.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec2 uv = vec2(UV.x * longitude_wrap, UV.y);
	vec2 albedo_uv = use_atlas ? (uv + atlas_cell) / atlas_grid : uv;
	vec3 albedo = texture(albedo_tex, albedo_uv).rgb;

	// Detail map: luminance gradient drives a small object-space normal tilt.
	vec2 texel = vec2(1.0 / 512.0, 1.0 / 256.0);
	float detail_mid = texture(detail_tex, uv).r;
	float detail_dx = texture(detail_tex, uv + vec2(texel.x, 0.0)).r - texture(detail_tex, uv - vec2(texel.x, 0.0)).r;
	float detail_dy = texture(detail_tex, uv + vec2(0.0, texel.y)).r - texture(detail_tex, uv - vec2(0.0, texel.y)).r;
	float detail_strength = has_detail ? detail_normal_strength : 0.0;

	vec3 n_obj = normalize(NORMAL);
	vec3 up_axis = abs(n_obj.y) > 0.95 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	vec3 tangent = normalize(cross(up_axis, n_obj));
	vec3 bitangent = normalize(cross(n_obj, tangent));
	vec3 n_local = normalize(n_obj + tangent * (-detail_dx * detail_strength) + bitangent * (-detail_dy * detail_strength));
	vec3 n_world = normalize((MODEL_MATRIX * vec4(n_local, 0.0)).xyz);
	vec3 p_world = (MODEL_MATRIX * vec4(local_pos, 1.0)).xyz;
	vec3 view_dir = normalize(INV_VIEW_MATRIX[3].xyz - p_world);
	vec3 sd = normalize(sun_dir);
	float ndl = dot(n_world, sd);
	float day = smoothstep(-0.08, 0.22, ndl);
	float diffuse = max(ndl, 0.0);

	// Self-lit surface: ambient fill, Lambert day side, night lights on the dark side.
	vec3 col = albedo * (ambient_color + sun_color * (diffuse * 1.08 + day * 0.05));
	float night = 1.0 - day;
	if (has_night) {
		vec3 lights = texture(night_tex, uv).rgb;
		col += lights * night * night_strength * 2.2;
	}

	// Polar caps / ice from latitude (object Y = north pole after tilt).
	vec3 lp = normalize(local_pos);
	float north_mask = smoothstep(cap_north_cos, cap_north_cos + 0.06, lp.y);
	float south_mask = smoothstep(cap_south_cos, cap_south_cos + 0.06, -lp.y);
	float cap = clamp(north_mask + south_mask, 0.0, 1.0) * cap_strength;
	vec3 cap_lit = cap_color * (0.35 + 0.65 * diffuse) + albedo * 0.35 * diffuse;
	col = mix(col, cap_lit, cap * 0.55);

	// Rim light and atmosphere term on the lit limb.
	float fres = pow(1.0 - clamp(dot(n_world, view_dir), 0.0, 1.0), rim_power);
	float limb_lit = clamp(ndl * 0.75 + 0.35, 0.0, 1.0);
	col += rim_color * (fres * rim_strength * limb_lit);
	col += atmosphere_color * (pow(fres, 1.6) * atmosphere_strength * limb_lit * 0.65);

	// Ring shadow on the planet. Work in planet-local space: ring plane is Y=0.
	if (ring_shadow_enabled && ring_shadow_strength > 0.0 && ring_outer_r > ring_inner_r) {
		mat3 model_basis = mat3(MODEL_MATRIX);
		vec3 local_sun = normalize(vec3(dot(model_basis[0], sd), dot(model_basis[1], sd), dot(model_basis[2], sd)));
		vec3 lp_r = local_pos / max(planet_radius, 0.001);
		if (abs(local_sun.y) > 0.0001) {
			float t_hit = -lp_r.y / local_sun.y;
			if (t_hit > 0.0) {
				vec3 hit = lp_r + local_sun * t_hit;
				float rr = length(hit.xz);
				if (rr >= ring_inner_r && rr <= ring_outer_r) {
					float ru = clamp((rr - ring_inner_r) / (ring_outer_r - ring_inner_r), 0.0, 1.0);
					float ring_a = texture(ring_shadow_tex, vec2(ru, 0.5)).a;
					float back = smoothstep(0.0, 0.25, -local_sun.y * 4.0 + 0.5);
					col *= 1.0 - clamp(ring_a * ring_shadow_strength * back, 0.0, 0.85);
				}
			}
		}
	}

	ALBEDO = col;
	ROUGHNESS = mix(base_roughness, 0.48, has_detail ? smoothstep(0.35, 0.80, 1.0 - detail_mid) : 0.0);
	METALLIC = 0.0;
	SPECULAR = 0.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
}
