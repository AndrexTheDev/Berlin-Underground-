shader_type spatial;
// Half-Life-2-inspiriertes Spree- & Parkwasser mit animierten Wellen-Normalen,
// Fresnel-Himmelsspiegelung und Sonnen-/Mondglanz.
// Funktioniert deterministisch in Mobile, Compatibility UND Forward+ (ohne Screen-Texture).

render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform float night_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 deep_color : source_color = vec4(0.035, 0.09, 0.11, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.07, 0.16, 0.18, 1.0);
uniform vec4 sky_day_color : source_color = vec4(0.46, 0.54, 0.60, 1.0);
uniform vec4 sky_night_color : source_color = vec4(0.10, 0.16, 0.26, 1.0);

varying vec3 world_pos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float wave_height(vec2 p, float t) {
	float w = 0.0;
	w += vnoise(p * 0.38 + vec2(t * 0.34, t * 0.18)) * 0.55;
	w += vnoise(p * 0.92 + vec2(-t * 0.28, t * 0.41)) * 0.30;
	w += sin(p.x * 1.4 + t * 1.9 + sin(p.y * 0.7)) * 0.15;
	return w;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME;
	vec2 wp = world_pos.xz;
	float h0 = wave_height(wp, t);
	float hx = wave_height(wp + vec2(0.22, 0.0), t);
	float hz = wave_height(wp + vec2(0.0, 0.22), t);
	vec3 ripple_n = normalize(vec3((h0 - hx) * 1.65, 1.0, (h0 - hz) * 1.65));

	NORMAL = normalize(mix(NORMAL, (mat3(VIEW_MATRIX) * ripple_n), 0.58));

	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = clamp(0.06 + 0.88 * pow(1.0 - ndv, 3.6), 0.0, 0.95);

	vec3 base_water = mix(deep_color.rgb, shallow_color.rgb, h0 * 0.65);
	base_water *= mix(1.0, 0.38, night_amount);
	vec3 sky_refl = mix(sky_day_color.rgb, sky_night_color.rgb, night_amount);

	// Subtiler Neon-/Himmelsschimmer auf den Wellenkaemmen
	vec3 col = mix(base_water, sky_refl, fresnel);
	float crest = smoothstep(0.68, 0.98, h0);
	ALBEDO = col + vec3(0.03, 0.05, 0.06) * crest;
	ROUGHNESS = mix(0.06, 0.16, crest);
	METALLIC = 0.35;
	SPECULAR = 0.95;
}
