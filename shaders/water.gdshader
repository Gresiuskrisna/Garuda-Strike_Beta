shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

// River water: scrolling normal maps, depth-tinted refraction, shore foam.
// LITE (phones): an opaque, reflective surface. Reading the depth and screen
// textures would force the renderer to copy both every frame.

uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
#ifndef LITE
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
#endif
uniform vec3 shallow_color : source_color = vec3(0.25, 0.33, 0.27);
uniform vec3 deep_color : source_color = vec3(0.05, 0.11, 0.1);
uniform float clarity = 2.2;
uniform vec2 flow = vec2(0.0, 0.05);

varying vec3 w_pos;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(w_pos.x * 0.35 + TIME * 1.3) * 0.025 + cos(w_pos.z * 0.27 + TIME * 1.1) * 0.025;
}

void fragment() {
	vec2 uv = w_pos.xz;
	vec3 n1 = texture(normal_tex, uv * 0.055 + flow * TIME + vec2(TIME * 0.01, 0.0)).rgb;
	vec3 n2 = texture(normal_tex, uv * 0.13 + flow * TIME * 1.6 - vec2(0.0, TIME * 0.01)).rgb;
	vec3 nm = normalize((n1 + n2) - 1.0);
	NORMAL_MAP = nm * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.55;
#ifdef LITE
	float shade = texture(noise_tex, uv * 0.03 + vec2(TIME * 0.004, TIME * 0.01)).g;
	ALBEDO = mix(shallow_color, deep_color, 0.62 + 0.2 * shade) * 0.8;
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.5;
#else

	float depth_raw = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth_raw, 1.0);
	view.xyz /= view.w;
	// distance the eye ray travels through the water, and the vertical depth below this point
	float ray_len = max(length(view.xyz) - length(VERTEX), 0.0);
	vec3 bed_w = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	float vdepth = max(w_pos.y - bed_w.y, 0.0);

	float t = clamp(1.0 - exp(-(ray_len * 0.6 + vdepth * 0.4) / clarity), 0.0, 1.0);
	vec2 ruv = SCREEN_UV + nm.xy * 0.02 * clamp(vdepth, 0.0, 1.0);
	vec3 refr = textureLod(screen_tex, ruv, 0.0).rgb;

	float foam_n = texture(noise_tex, uv * 0.25 + vec2(TIME * 0.02, TIME * 0.05)).g;
	float foam = (1.0 - smoothstep(0.0, 0.18, vdepth)) * smoothstep(0.45, 0.75, foam_n);

	vec3 wcol = mix(shallow_color, deep_color, t);
	ALBEDO = mix(wcol * t, vec3(0.8), foam * 0.6);
	EMISSION = refr * (1.0 - t) * vec3(0.72, 0.8, 0.74) * (1.0 - foam);
	ROUGHNESS = mix(0.05, 0.6, foam);
	METALLIC = 0.0;
	SPECULAR = 0.5;
	ALPHA = 1.0;
#endif
}
