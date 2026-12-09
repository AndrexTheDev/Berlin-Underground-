shader_type spatial;
// Gesichts- und Charaktershader fuer alle 55 Scitizia-Figuren (CC0).
// Kombiniert:
//   * Pixel-genaues UV-Sprite-Swapping aus dem 256x512-Atlas (6 Augen-/Brauen-
//     Zellen + 7 Mund-/Visem-Zellen), funktioniert AUCH bei Figuren ohne Morph-Targets.
//   * Subtile Sakkaden/Blickrichtung in den Augen (eye_look).
//   * Treffer-Flash (hit_flash) und prozedurale Blutspritzer auf Haut/Kleidung (skin_blood).
//   * Source-/Half-Life-2-inspiriertes Fresnel-Rim-Light fuer klare Silhouette.
// Kompatibel mit Mobile, Compatibility und Forward+ (1 Texture-Fetch, keine Screen-Texturen).

render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform int eye_expr : hint_range(0, 6) = 0;
uniform int mouth_expr : hint_range(0, 7) = 0;
uniform vec2 eye_look = vec2(0.0, 0.0);
uniform float skin_blood : hint_range(0.0, 1.0) = 0.0;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float rim_strength : hint_range(0.0, 0.8) = 0.22;
uniform vec4 rim_color : source_color = vec4(0.76, 0.82, 0.90, 1.0);
uniform float blood_seed : hint_range(0.0, 100.0) = 1.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i + vec2(blood_seed, 0.0));
	float b = hash12(i + vec2(1.0, 0.0) + vec2(blood_seed, 0.0));
	float c = hash12(i + vec2(0.0, 1.0) + vec2(blood_seed, 0.0));
	float d = hash12(i + vec2(1.0, 1.0) + vec2(blood_seed, 0.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	bool in_eyes = uv.x >= 0.0859375 && uv.x <= 0.4140625
		&& uv.y >= 0.5410156 && uv.y <= 0.6230469;
	bool in_mouth = uv.x >= 0.1328125 && uv.x <= 0.3671875
		&& uv.y >= 0.67578125 && uv.y <= 0.734375;

	if (in_eyes && eye_expr > 0) {
		float row = float(eye_expr - 1);
		float du = 0.4140625;
		float dv = (row * 42.0 - 21.0) / 512.0;
		float min_u = 0.5078125;
		float max_u = 0.8203125;
		float min_v = (256.0 + row * 42.0 + 1.5) / 512.0;
		float max_v = (298.0 + row * 42.0 - 1.5) / 512.0;
		uv = clamp(uv + vec2(du, dv), vec2(min_u, min_v), vec2(max_u, max_v));
	} else if (in_mouth && mouth_expr > 0) {
		int m_idx = mouth_expr - 1;
		int col = m_idx % 2;
		int row = m_idx / 2;
		float du = (col == 0) ? (-34.0 / 256.0) : (26.0 / 256.0);
		float dv = (44.0 + float(row) * 30.0) / 512.0;
		float min_u = (float(col) * 60.0 + 2.0) / 256.0;
		float max_u = (float(col) * 60.0 + 58.0) / 256.0;
		float min_v = (390.0 + float(row) * 30.0 + 1.5) / 512.0;
		float max_v = (420.0 + float(row) * 30.0 - 1.5) / 512.0;
		uv = clamp(uv + vec2(du, dv), vec2(min_u, min_v), vec2(max_u, max_v));
	}

	// Subtile Pupillen-Sakkaden in den offenen Augenzonen (unterer Teil der Augenbox)
	if (in_eyes && eye_expr != 1 && eye_expr != 2) {
		float eye_band = smoothstep(0.562, 0.576, UV.y) * smoothstep(0.612, 0.600, UV.y);
		uv -= eye_look * vec2(0.0055, 0.0028) * eye_band;
	}

	vec3 col = texture(albedo_tex, uv).rgb;
	float rough = 0.78;
	float spec = 0.42;

	// Prozedurale Blutspritzer und Tropfen auf Haut/Kleidung bei Treffern
	if (skin_blood > 0.01) {
		float n1 = value_noise(UV * vec2(18.0, 32.0));
		float n2 = value_noise(UV * vec2(42.0, 22.0) + vec2(7.3, 1.9));
		float streak = value_noise(vec2(UV.x * 38.0, UV.y * 8.5));
		float mask = smoothstep(1.05 - skin_blood * 0.92, 0.72 - skin_blood * 0.55,
			n1 * 0.45 + n2 * 0.30 + streak * 0.40);
		vec3 blood_col = mix(vec3(0.42, 0.015, 0.015), vec3(0.18, 0.01, 0.01), n2);
		col = mix(col, blood_col, clamp(mask * 0.92, 0.0, 0.95));
		rough = mix(rough, 0.22, mask);
		spec = mix(spec, 0.75, mask);
	}

	// HL2-artiges Fresnel-Rim-Light fuer plastische Tiefe in Schattenbereichen
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 3.2) * rim_strength;
	vec3 emissive = col * rim * rim_color.rgb;

	// Kurzer Treffer-Flash (rot-weiss)
	if (hit_flash > 0.01) {
		vec3 flash_col = vec3(0.95, 0.28, 0.22);
		col = mix(col, flash_col, hit_flash * 0.45);
		emissive += flash_col * (hit_flash * 0.38);
	}

	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = emissive;
}
