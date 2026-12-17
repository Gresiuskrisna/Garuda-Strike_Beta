shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Terrain splatting: grass / dirt / rock / mud blended by slope, height,
// the 1 m mask texture (R = road, G = scorch, B = trampled ground) and
// large-scale noise to hide texture repetition.
// LITE (phones): no normal maps, no anisotropic filtering and one planar
// rock projection instead of three, about half the texture reads.

#ifdef LITE
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
#else
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
#endif
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_disable;
uniform float mask_half = 200.0;
uniform float mask_texels = 401.0;
uniform float water_level = 1.0;
uniform vec3 lush_tint : source_color = vec3(0.86, 0.98, 0.78);
uniform vec3 dry_tint : source_color = vec3(1.22, 1.08, 0.74);

varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
#ifndef LITE
	vec3 t = normalize(cross(NORMAL, vec3(0.0, 0.0, 1.0)));
	TANGENT = t;
	BINORMAL = normalize(cross(NORMAL, t));
#endif
}

void fragment() {
	vec2 uv = w_pos.xz;
	float macro = texture(noise_tex, uv * 0.0032).r;
	float macro2 = texture(noise_tex, uv * 0.0105 + vec2(0.31, 0.71)).g;
	float cam_dist = length(VERTEX);
	float far_mix = smoothstep(25.0, 140.0, cam_dist);

	// grass, sampled at two scales (the far scale dominates in the distance)
	vec2 guv = uv * 0.17;
	vec3 ga = texture(grass_albedo, guv).rgb;
	vec3 gb = texture(grass_albedo, uv * 0.041 + vec2(0.31, 0.17)).rgb;
	vec3 grass = mix(mix(ga, gb, 0.35), gb, far_mix * 0.6);
	grass *= mix(lush_tint, dry_tint, smoothstep(0.32, 0.78, macro));

	vec2 duv = uv * 0.15;
	vec3 da = texture(dirt_albedo, duv).rgb;
	vec3 db = texture(dirt_albedo, uv * 0.037 + vec2(0.5, 0.25)).rgb;
	vec3 dirt = mix(mix(da, db, 0.3), db, far_mix * 0.5);

	float rs = 0.085;
#ifdef LITE
	// rock: one planar projection along the dominant axis
	vec3 aw = abs(w_nrm);
	vec2 ruv = aw.x > aw.z ? w_pos.zy : w_pos.xy;
	ruv = aw.y > max(aw.x, aw.z) ? w_pos.xz : ruv;
	vec3 rock = texture(rock_albedo, ruv * rs).rgb;
#else
	vec3 gn = texture(grass_normal, guv).rgb;
	vec3 dn = texture(dirt_normal, duv).rgb;
	// rock: triplanar so cliffs do not stretch
	vec3 an = pow(abs(w_nrm), vec3(4.0));
	an /= (an.x + an.y + an.z);
	vec3 rock = texture(rock_albedo, w_pos.zy * rs).rgb * an.x
		+ texture(rock_albedo, w_pos.xz * rs).rgb * an.y
		+ texture(rock_albedo, w_pos.xy * rs).rgb * an.z;
	vec3 rn = texture(rock_normal, w_pos.zy * rs).rgb * an.x
		+ texture(rock_normal, w_pos.xz * rs).rgb * an.y
		+ texture(rock_normal, w_pos.xy * rs).rgb * an.z;
#endif

	// road / scorch / trample masks: one texel per metre, nothing outside the valley
	vec3 masks = texture(mask_tex, (uv + mask_half + 0.5) / mask_texels).rgb;
	masks *= step(max(abs(uv.x), abs(uv.y)), mask_half);
	float slope = 1.0 - w_nrm.y;
	float road = masks.r;
	float scorch = masks.g;
	float trample = masks.b;

	// dirt shows first in the dark gaps of the grass (height-aware blending)
	float patches = smoothstep(0.6, 0.86, macro2) * 0.7;
	float dirt_w = clamp(max(max(road, trample), patches), 0.0, 1.0);
	float g_h = dot(ga, vec3(0.333)) * 2.2;
	dirt_w = clamp((dirt_w * 1.5 - (1.0 - dirt_w) * g_h * 0.5), 0.0, 1.0);
	dirt_w = smoothstep(0.05, 0.9, dirt_w);

	float rock_w = smoothstep(0.24, 0.44, slope + (macro2 - 0.5) * 0.14);
	float shore = 1.0 - smoothstep(water_level + 0.15, water_level + 1.3, w_pos.y);

	vec3 col = mix(grass, dirt, dirt_w);
	// compacted road surface with a lighter dusty centre
	col = mix(col, dirt * vec3(0.92, 0.88, 0.82) * (0.9 + 0.25 * macro2), road * 0.75);
	// wet mud along the river
	col = mix(col, dirt * vec3(0.42, 0.39, 0.34), shore);
	col = mix(col, rock, rock_w);
	col = mix(col, col * 0.22, scorch);
	col *= 0.88 + 0.24 * macro2;

	ALBEDO = col;
#ifndef LITE
	vec3 nrm = mix(gn, dn, dirt_w);
	nrm = mix(nrm, dn, shore);
	nrm = mix(nrm, rn, rock_w);
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = mix(1.0, 0.4, far_mix);
#endif
	ROUGHNESS = mix(mix(0.93, 0.82, rock_w), 0.72, shore);
	SPECULAR = 0.35;
}
