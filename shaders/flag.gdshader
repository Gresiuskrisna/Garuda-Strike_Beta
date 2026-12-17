shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// Waving cloth flag. Mesh: subdivided plane in the XY plane, pole at x = 0.

uniform sampler2D flag_tex : source_color, filter_linear_mipmap;
uniform float width = 3.0;

void vertex() {
	float k = clamp(VERTEX.x / width, 0.0, 1.0);
	float w = sin(VERTEX.x * 2.2 - TIME * 5.0) * 0.18 + sin(VERTEX.x * 4.1 - TIME * 7.3 + VERTEX.y * 1.5) * 0.07;
	VERTEX.z += w * k;
	VERTEX.y -= k * k * 0.12;
	NORMAL = normalize(vec3(-cos(VERTEX.x * 2.2 - TIME * 5.0) * 0.4 * k, 0.0, 1.0));
}

void fragment() {
	vec4 t = texture(flag_tex, UV);
	ALBEDO = t.rgb * (0.85 + 0.15 * sin(UV.x * 30.0 - TIME * 5.0));
	ROUGHNESS = 0.9;
	BACKLIGHT = t.rgb * 0.5;
}
