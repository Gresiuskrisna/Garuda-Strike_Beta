shader_type sky;
render_mode use_debanding;

// Late-afternoon sky with a hazy horizon, sun glow and drifting clouds.
// LITE (phones): the clouds stand still. A sky that reads TIME makes Godot
// re-render its reflection/ambient cubemap every frame, which phones feel.

#ifdef LITE
#define SKY_TIME 0.0
#else
#define SKY_TIME TIME
#endif

uniform vec3 zenith_color : source_color = vec3(0.21, 0.33, 0.52);
uniform vec3 horizon_color : source_color = vec3(0.85, 0.71, 0.55);
uniform vec3 ground_color : source_color = vec3(0.32, 0.29, 0.25);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float cloud_cover = 0.5;
uniform float cloud_speed = 0.003;
uniform float exposure = 1.0;

void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	vec3 col;
	if (y >= 0.0) {
		col = mix(zenith_color, horizon_color, pow(1.0 - y, 5.0));
	} else {
		col = mix(horizon_color * 0.92, ground_color, clamp(-y * 5.0, 0.0, 1.0));
	}
	float sd = 0.0;
	vec3 sun_col = vec3(1.0, 0.85, 0.65);
	if (LIGHT0_ENABLED) {
		sd = max(dot(d, LIGHT0_DIRECTION), 0.0);
		sun_col = LIGHT0_COLOR;
		col += sun_col * pow(sd, 6.0) * 0.28;
		col += sun_col * pow(sd, 90.0) * 0.55;
		if (!AT_CUBEMAP_PASS) {
			col += sun_col * smoothstep(0.99955, 0.99975, sd) * 14.0;
		}
	}
	if (y > 0.0) {
		vec2 cuv = d.xz / (y + 0.15) * 0.22 + vec2(SKY_TIME * cloud_speed, SKY_TIME * cloud_speed * 0.4);
		float n = texture(noise_tex, cuv * 0.55).r * 0.62 + texture(noise_tex, cuv * 1.6 + 0.31).g * 0.28
			+ texture(noise_tex, cuv * 4.3).a * 0.1;
		float c = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.32, n);
		c *= smoothstep(0.0, 0.18, y);
		vec3 lit = mix(vec3(0.6, 0.58, 0.58), sun_col * 1.25, pow(sd, 3.0) * 0.75 + 0.15);
		vec3 cl = mix(lit, vec3(0.34, 0.33, 0.36), smoothstep(0.45, 1.0, n) * 0.65);
		col = mix(col, cl, c * 0.9);
	}
	COLOR = col * exposure;
}
