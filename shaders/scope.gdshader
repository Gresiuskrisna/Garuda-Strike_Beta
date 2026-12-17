shader_type canvas_item;

// Sniper scope overlay with reticle.

uniform float aspect = 1.777;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float r = length(p);
	float lens = smoothstep(0.42, 0.415, r);
	vec3 col = vec3(0.0);
	float a = 1.0 - lens;
	float line = (step(abs(p.x), 0.0012) + step(abs(p.y), 0.0012)) * step(0.02, r);
	float thick = (step(abs(p.x), 0.004) * step(0.2, abs(p.y)) + step(abs(p.y), 0.004) * step(0.2, abs(p.x)));
	float ring = smoothstep(0.004, 0.0, abs(r - 0.41));
	float dot_c = smoothstep(0.003, 0.0015, r);
	float marks = 0.0;
	for (int i = 1; i < 5; i++) {
		float y = float(i) * 0.04;
		marks += step(abs(p.y - y), 0.0012) * step(abs(p.x), 0.012);
	}
	float ret = clamp(line + thick + marks, 0.0, 1.0) * lens;
	a = max(a, ret * 0.9);
	col = mix(col, vec3(0.9, 0.15, 0.1), dot_c * lens);
	a = max(a, dot_c * lens);
	a = max(a, ring);
	float edge_shadow = smoothstep(0.3, 0.42, r) * lens * 0.6;
	a = max(a, edge_shadow);
	COLOR = vec4(col, a);
}
