shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// One material for a whole soldier / weapon. COLOR.r encodes a material id:
// 0 camo cloth, 1 skin, 2 boots/leather, 3 vest, 4 helmet, 5 gun metal,
// 6 black polymer, 7 wood, 8 team accent, 9 glass, 10 webbing, 11 hair/eyes,
// 12 rubber mask, 13 olive paint, 14 red light, 15 beret cloth.
// COLOR.g is a brightness multiplier (0.5 = 1x). CUSTOM0/CUSTOM1 hold the
// rest-pose position/normal so camo does not slide over moving limbs.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D fabric_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 camo1 : source_color = vec3(0.32, 0.36, 0.22);
uniform vec3 camo2 : source_color = vec3(0.22, 0.26, 0.15);
uniform vec3 camo3 : source_color = vec3(0.38, 0.31, 0.21);
uniform vec3 camo4 : source_color = vec3(0.12, 0.12, 0.1);
uniform vec3 vest_color : source_color = vec3(0.28, 0.3, 0.2);
uniform vec3 helmet_color : source_color = vec3(0.3, 0.33, 0.22);
uniform vec3 skin_color : source_color = vec3(0.62, 0.45, 0.33);
uniform vec3 accent_color : source_color = vec3(0.75, 0.6, 0.2);
uniform vec3 webbing_color : source_color = vec3(0.2, 0.2, 0.15);
uniform vec3 beret_color : source_color = vec3(0.3, 0.06, 0.07);
uniform float camo_scale = 1.6;
uniform float hit_flash = 0.0;

varying vec3 lpos;
varying vec3 lnrm;

void vertex() {
	lpos = CUSTOM0.xyz;
	lnrm = normalize(CUSTOM1.xyz + vec3(0.0, 0.0001, 0.0));
}

float tri_noise(vec3 p, vec3 n, float ch) {
	vec3 w = pow(abs(n), vec3(3.0));
	w /= (w.x + w.y + w.z);
	vec4 a = texture(noise_tex, p.zy);
	vec4 b = texture(noise_tex, p.xz);
	vec4 c = texture(noise_tex, p.xy);
	vec4 r = a * w.x + b * w.y + c * w.z;
	return ch < 0.5 ? r.r : (ch < 1.5 ? r.g : r.a);
}

vec3 camo(vec3 p, vec3 n) {
	float a = tri_noise(p * camo_scale, n, 0.0);
	float b = tri_noise(p * camo_scale * 1.3 + vec3(0.37), n, 1.0);
	vec3 c = camo1;
	c = mix(c, camo2, smoothstep(0.52, 0.56, a));
	c = mix(c, camo3, smoothstep(0.6, 0.64, b));
	c = mix(c, camo4, smoothstep(0.34, 0.3, a));
	return c;
}

void fragment() {
	int id = int(COLOR.r * 15.0 + 0.5);
	vec3 alb = vec3(0.5);
	float rough = 0.85;
	float metal = 0.0;
	float spec = 0.4;
	vec3 nmap = vec3(0.5, 0.5, 1.0);
	vec3 emit = vec3(0.0);
	vec2 fuv = (abs(lnrm.y) > 0.6 ? lpos.xz : (abs(lnrm.x) > 0.6 ? lpos.zy : lpos.xy)) * 9.0;
	float grime = tri_noise(lpos * 3.0, lnrm, 2.0);
	if (id == 0) {
		alb = camo(lpos, lnrm);
		nmap = texture(fabric_normal, fuv).rgb;
		alb *= 0.85 + 0.3 * grime;
	} else if (id == 1) {
		alb = skin_color;
		rough = 0.55;
		spec = 0.35;
	} else if (id == 2) {
		alb = vec3(0.09, 0.075, 0.06) * (0.8 + 0.4 * grime);
		rough = 0.6;
	} else if (id == 3) {
		alb = vest_color * (0.82 + 0.3 * grime);
		nmap = texture(fabric_normal, fuv * 0.7).rgb;
	} else if (id == 4) {
		alb = helmet_color * (0.75 + 0.4 * grime);
		rough = 0.7;
	} else if (id == 5) {
		alb = vec3(0.1, 0.1, 0.105) * (0.8 + 0.4 * grime);
		metal = 0.85;
		rough = 0.38 + 0.25 * grime;
	} else if (id == 6) {
		alb = vec3(0.06, 0.06, 0.06);
		rough = 0.55;
	} else if (id == 7) {
		alb = vec3(0.33, 0.2, 0.11) * (0.75 + 0.4 * tri_noise(lpos * vec3(1.0, 1.0, 12.0), lnrm, 1.0));
		rough = 0.5;
	} else if (id == 8) {
		alb = accent_color;
		rough = 0.7;
	} else if (id == 9) {
		alb = vec3(0.02, 0.025, 0.03);
		rough = 0.08;
		spec = 0.9;
	} else if (id == 10) {
		alb = webbing_color * (0.85 + 0.3 * grime);
		nmap = texture(fabric_normal, fuv * 1.4).rgb;
	} else if (id == 11) {
		alb = vec3(0.04, 0.03, 0.025);
		rough = 0.6;
	} else if (id == 12) {
		alb = vec3(0.07, 0.075, 0.07) * (0.85 + 0.3 * grime);
		rough = 0.45;
	} else if (id == 13) {
		alb = vec3(0.24, 0.27, 0.16) * (0.8 + 0.35 * grime);
		rough = 0.55;
		metal = 0.3;
	} else if (id == 14) {
		alb = vec3(0.6, 0.05, 0.03);
		emit = vec3(4.0, 0.3, 0.1);
	} else {
		alb = beret_color * (0.85 + 0.3 * grime);
		nmap = texture(fabric_normal, fuv * 2.0).rgb;
		rough = 0.95;
	}
	alb *= COLOR.g * 2.0;
	ALBEDO = mix(alb, vec3(1.0, 0.3, 0.25), hit_flash * 0.5);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	NORMAL_MAP = nmap;
	NORMAL_MAP_DEPTH = 0.6;
	EMISSION = emit + vec3(1.0, 0.2, 0.1) * hit_flash * 0.6;
}
