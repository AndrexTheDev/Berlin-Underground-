shader_type spatial;
// Half-Life-2-inspiriertes Spree- & Parkwasser mit mehrlagigen Wellen-Normalen,
// Schlick-Fresnel-Himmelsspiegelung, Sonnen-/Mondglanz und Ufertiefe.
// Funktioniert deterministisch in Mobile, Compatibility UND Forward+ (ohne Screen-Texture).

render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform float night_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 deep_color : source_color = vec4(0.030, 0.082, 0.105, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.075, 0.175, 0.195, 1.0);
uniform vec4 sky_day_color : source_color = vec4(0.48, 0.56, 0.63, 1.0);
uniform vec4 sky_night_color : source_color = vec4(0.09, 0.15, 0.26, 1.0);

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
	// Makro-Stroemung
	w += vnoise(p * 0.34 + vec2(t * 0.32, t * 0.16)) * 0.44;
	w += vnoise(p * 0.88 + vec2(-t * 0.26, t * 0.39)) * 0.26;
	// Hochfrequente Kreuzwellen-Ripples (Source-Water-Look)
	w += vnoise(p * 2.35 + vec2(t * 0.58, -t * 0.42)) * 0.14;
	w += vnoise(p * 4.90 + vec2(-t * 0.72, -t * 0.55)) * 0.07;
	w += sin(p.x * 1.35 + t * 1.75 + sin(p.y * 0.65)) * 0.09;
	return w;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME;
	vec2 wp = world_pos.xz;
	float h0 = wave_height(wp, t);
	float hx = wave_height(wp + vec2(0.18, 0.0), t);
	float hz = wave_height(wp + vec2(0.0, 0.18), t);
	vec3 ripple_n = normalize(vec3((h0 - hx) * 2.15, 1.0, (h0 - hz) * 2.15));

	vec3 n_view = normalize(mix(NORMAL, (mat3(VIEW_MATRIX) * ripple_n), 0.64));
	NORMAL = n_view;

	float ndv = clamp(dot(n_view, VIEW), 0.0, 1.0);
	float fresnel = clamp(0.05 + 0.90 * pow(1.0 - ndv, 3.8), 0.0, 0.96);

	// Ufernahe Verwirbelung entlang UV-Rand
	float edge_band = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	float shore = 1.0 - smoothstep(0.0, 0.09, edge_band);
	float turbidity = clamp(h0 * 0.72 + shore * 0.35, 0.0, 1.0);

	vec3 base_water = mix(deep_color.rgb, shallow_color.rgb, turbidity);
	base_water *= mix(1.0, 0.34, night_amount);
	vec3 sky_refl = mix(sky_day_color.rgb, sky_night_color.rgb, night_amount);

	// Sonnen-/Mond-Glanz auf den Ripple-Facetten
	vec3 sun_world = normalize(mix(vec3(0.45, 0.58, -0.68), vec3(-0.35, 0.42, -0.84), night_amount));
	vec3 sun_view = normalize(mat3(VIEW_MATRIX) * sun_world);
	vec3 half_v = normalize(sun_view + VIEW);
	float spec_lobe = pow(clamp(dot(n_view, half_v), 0.0, 1.0), mix(96.0, 64.0, night_amount));
	vec3 spec_col = mix(vec3(1.0, 0.94, 0.82), vec3(0.55, 0.72, 1.0), night_amount);

	float crest = smoothstep(0.64, 0.96, h0);
	float foam = shore * smoothstep(0.52, 0.85, h0) * 0.22;
	vec3 col = mix(base_water, sky_refl, fresnel) + vec3(0.03, 0.05, 0.06) * crest + vec3(foam);
	ALBEDO = col;
	EMISSION = spec_col * (spec_lobe * mix(0.28, 0.45, night_amount));
	ROUGHNESS = mix(0.05, 0.18, crest + shore * 0.4);
	METALLIC = 0.38;
	SPECULAR = 0.96;
}
