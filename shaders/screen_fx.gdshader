shader_type canvas_item;

// Full-screen overlay: vignette, damage flash, low-health desaturation, grain.
// LITE (phones): never reads the screen back (that copy costs a whole extra
// pass on phone GPUs); it blends a dark vignette and the red damage edge on
// top instead, without grain or desaturation.

uniform float damage = 0.0;
uniform float low_health = 0.0;
uniform float vignette = 0.38;
uniform float grain = 0.025;

#ifdef LITE
void fragment() {
	vec2 d = SCREEN_UV - 0.5;
	float v = smoothstep(0.85, 0.25, length(d * vec2(1.0, 0.85)));
	float dark = vignette * (1.0 - v) + low_health * 0.25;
	float pulse = low_health * (0.55 + 0.45 * sin(TIME * 5.0));
	float edge = smoothstep(0.25, 0.75, length(d));
	float red = edge * clamp(damage + pulse * 0.6, 0.0, 1.0) * 0.85;
	// darken first, then mix towards red: one blended layer does both
	float a = 1.0 - (1.0 - clamp(dark, 0.0, 1.0)) * (1.0 - red);
	COLOR = vec4(vec3(0.45, 0.0, 0.0) * (red / max(a, 0.0001)), a);
}
#else
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 c = texture(screen_tex, uv).rgb;
	float grey = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(grey), low_health * 0.75);
	vec2 d = uv - 0.5;
	float v = smoothstep(0.85, 0.25, length(d * vec2(1.0, 0.85)));
	c *= mix(1.0, v, vignette);
	float pulse = low_health * (0.55 + 0.45 * sin(TIME * 5.0));
	float edge = smoothstep(0.25, 0.75, length(d));
	c = mix(c, vec3(0.45, 0.0, 0.0), edge * clamp(damage + pulse * 0.6, 0.0, 1.0) * 0.85);
	float g = fract(sin(dot(uv * (TIME + 1.0), vec2(12.9898, 78.233))) * 43758.5453);
	c += (g - 0.5) * grain;
	COLOR = vec4(c, 1.0);
}
#endif
