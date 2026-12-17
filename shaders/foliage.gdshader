shader_type spatial;
#ifdef LITE
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#else
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#endif

// Alpha-cut leaf / needle cards for trees and bushes.
// COLOR.r = ambient occlusion (inner leaves darker), COLOR.g = flutter amount.
// LITE (phones): no specular and the cheaper Lambert diffuse; leaves barely
// shine anyway and this shader covers a lot of the screen.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float wind = 1.0;

varying float tone;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	// one shade per plant: look it up per vertex instead of per pixel
	tone = 0.78 + 0.45 * textureLod(noise_tex, origin.xz * 0.013, 0.0).r;
	float ph = origin.x * 0.17 + origin.z * 0.11;
	float sway = sin(TIME * 1.05 + ph) * 0.6 + sin(TIME * 2.3 + ph * 1.7) * 0.25;
	float hgt = max(VERTEX.y, 0.0);
	vec3 off = vec3(sway, 0.0, sway * 0.55) * wind * hgt * hgt * 0.0025;
	off += vec3(sin(TIME * 7.0 + VERTEX.x * 3.1 + VERTEX.z * 2.3),
			sin(TIME * 5.3 + VERTEX.y * 2.7), cos(TIME * 6.1 + VERTEX.x * 1.9)) * 0.025 * COLOR.g * wind;
	VERTEX += off;
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	ALBEDO = t.rgb * tint * tone;
	// the mipmaps average the leaf alpha away with distance, so far crowns
	// thinned out to bare sticks: lift it there to keep the cut-out's coverage
	ALPHA = clamp(t.a * (1.0 + 0.9 * smoothstep(12.0, 80.0, length(VERTEX))), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	// The cards carry rounded crown normals, so on many of them (flipped back
	// faces, the far side of a crown) the normal points away from the camera.
	// Looking toward the sun that blew the specular up into white speckles:
	// mirror such normals to the camera's side and lean them toward it a bit.
	NORMAL = normalize(NORMAL - 2.0 * min(dot(NORMAL, VIEW), 0.0) * VIEW + VIEW * 0.3);
	ROUGHNESS = 0.8;
#ifndef LITE
	SPECULAR = 0.2;
#endif
	BACKLIGHT = vec3(0.32, 0.38, 0.12);
	AO = COLOR.r;
	AO_LIGHT_AFFECT = 0.4;
}
