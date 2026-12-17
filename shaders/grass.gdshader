shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Geometric grass blades. COLOR.r = 0 at the root, 1 at the tip.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 base_color : source_color = vec3(0.07, 0.10, 0.03);
uniform vec3 tip_color : source_color = vec3(0.36, 0.43, 0.14);
uniform vec3 dry_color : source_color = vec3(0.56, 0.50, 0.27);
uniform float wind_strength = 0.16;

varying float h;
varying vec3 origin;

void vertex() {
	h = COLOR.r;
	origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float gust = texture(noise_tex, origin.xz * 0.015 + vec2(TIME * 0.035, TIME * 0.02)).r;
	float sway = (sin(TIME * 1.8 + origin.x * 0.31 + origin.z * 0.23) * 0.35 + gust - 0.35) * wind_strength;
	vec3 wind_world = vec3(sway, -abs(sway) * 0.35, sway * 0.45) * h * h;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * wind_world;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.55));
}

void fragment() {
	float v1 = texture(noise_tex, origin.xz * 0.0045).r;
	float v2 = texture(noise_tex, origin.xz * 0.04).g;
	vec3 tip = mix(tip_color, dry_color, smoothstep(0.42, 0.8, v1) * 0.85);
	vec3 col = mix(base_color, tip, smoothstep(0.0, 1.0, h));
	col *= 0.8 + 0.4 * v2;
	ALBEDO = col;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	BACKLIGHT = vec3(0.22, 0.28, 0.08) * h;
	AO = mix(0.35, 1.0, h);
	AO_LIGHT_AFFECT = 0.5;
}
