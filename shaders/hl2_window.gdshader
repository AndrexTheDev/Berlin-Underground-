shader_type spatial;
// Half-Life-2-inspiriertes Architekturglas fuer Gebaeude-MultiMeshes.
// Kombiniert:
//   * Dunkle Fensterrahmen, vertikale Sprossen & Oberlicht-Querstrebe
//   * Fresnel-Himmelsspiegelung auf dunklem Fensterglas (auch tagsueber)
//   * Deterministische beleuchtete Wohnungs-/Buero-Innenraeume bei Nacht (`night_amount`)
// Kompatibel mit Mobile, Compatibility und Forward+ (keine Screen-Textur).

render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float night_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 glass_tint : source_color = vec4(0.08, 0.11, 0.14, 1.0);
uniform vec4 frame_tint : source_color = vec4(0.12, 0.125, 0.135, 1.0);
uniform vec4 sky_tint : source_color = vec4(0.46, 0.54, 0.62, 1.0);

varying vec3 inst_pos;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	inst_pos = MODEL_MATRIX[3].xyz;
}

void fragment() {
	// Fensterrahmen & Sprossen
	bool border = UV.x < 0.075 || UV.x > 0.925 || UV.y < 0.065 || UV.y > 0.935;
	bool mullion_v = abs(UV.x - 0.5) < 0.032;
	bool transom_h = abs(UV.y - 0.68) < 0.028;

	if (border || mullion_v || transom_h) {
		ALBEDO = frame_tint.rgb;
		ROUGHNESS = 0.72;
		METALLIC = 0.15;
		SPECULAR = 0.35;
		EMISSION = vec3(0.0);
	} else {
		float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float fresnel = pow(1.0 - ndv, 2.6);

		// Innentiefe: obere Scheibenhaelfte leicht heller durch Decke, Jalousie-Andeutung
		float h_room = hash13(floor(inst_pos * 1.37));
		float h_col = hash13(floor(inst_pos * 2.91) + vec3(17.0, 3.0, 9.0));
		float shade = mix(0.75, 1.15, UV.y) * (0.85 + 0.15 * sin(UV.y * 28.0));

		vec3 day_glass = mix(glass_tint.rgb * shade, sky_tint.rgb * (1.0 - night_amount * 0.75), fresnel * 0.72);
		ALBEDO = day_glass;
		ROUGHNESS = 0.11;
		METALLIC = 0.25;
		SPECULAR = 0.88;

		// Nachtlicht: ~42 % der Raeume leuchten warm-gelb, Buero-kuehl oder gedaempft
		float lit_mask = smoothstep(0.56, 0.62, h_room);
		float night_fade = smoothstep(0.12, 0.78, night_amount);
		vec3 warm_room = vec3(1.0, 0.76, 0.42);
		vec3 cool_room = vec3(0.72, 0.86, 1.0);
		vec3 room_col = mix(warm_room, cool_room, step(0.72, h_col));
		// Vorhang-/Fensterbank-Verlauf macht jede Scheibe plastischer
		float room_grad = smoothstep(0.06, 0.88, UV.y) * (0.72 + 0.28 * h_col);
		EMISSION = room_col * (lit_mask * night_fade * room_grad * 1.35);
	}
}
