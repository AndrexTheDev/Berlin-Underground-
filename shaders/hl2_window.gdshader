shader_type spatial;
// Half-Life-2-inspiriertes Architekturglas mit 3D-Interior-Mapping-Parallax.
// Kombiniert:
//   * Dunkle Fensterrahmen, vertikale Sprossen & Oberlicht-Querstrebe
//   * Tangent-Space-Raycasting in 3D-Wohn-/Buero-Innenraeume (Decke, Waende, Licht)
//   * Jalousie-Lamellen im oberen Drittel + Fensterbank-Staub unten
//   * Fresnel-Himmelsspiegelung auf dunklem Fensterglas (auch tagsueber)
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
		float sill_dirt = smoothstep(0.22, 0.0, UV.y);
		ALBEDO = mix(frame_tint.rgb, frame_tint.rgb * 0.62, sill_dirt * 0.6);
		ROUGHNESS = 0.72;
		METALLIC = 0.15;
		SPECULAR = 0.35;
		EMISSION = vec3(0.0);
	} else {
		float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float fresnel = clamp(0.06 + 0.88 * pow(1.0 - ndv, 2.8), 0.0, 0.95);

		vec3 room_seed = floor(inst_pos * 1.37);
		float h_room = hash13(room_seed);
		float h_col = hash13(floor(inst_pos * 2.91) + vec3(17.0, 3.0, 9.0));
		float h_blind = hash13(room_seed + vec3(5.0, 13.0, 29.0));

		// 3D-Interior-Mapping im Tangent-Space (-VIEW in den Raum hinein)
		vec2 ruv = (UV - vec2(0.5)) * vec2(2.35, 2.30);
		vec3 rd = vec3(-dot(VIEW, TANGENT), -dot(VIEW, BINORMAL), -max(abs(dot(VIEW, NORMAL)), 0.18));
		rd = normalize(rd);

		float room_depth = 0.85;
		float sx = rd.x >= 0.0 ? 1.0 : -1.0;
		float sy = rd.y >= 0.0 ? 1.0 : -1.0;
		float tx = (sx - ruv.x) / (abs(rd.x) > 0.002 ? rd.x : (sx * 0.002));
		float ty = (sy - ruv.y) / (abs(rd.y) > 0.002 ? rd.y : (sy * 0.002));
		float tz = (-room_depth) / min(rd.z, -0.05);
		float t_hit = min(min(max(tx, 0.0), max(ty, 0.0)), max(tz, 0.0));
		vec3 hit = vec3(ruv, 0.0) + rd * t_hit;

		// Raumtiefe & Wand-Schattierung (Rueckwand, Seitenwand, Decke/Boden)
		float wall_ao = 1.0 - 0.35 * smoothstep(0.35, 1.0, max(abs(hit.x), abs(hit.y)));
		bool hit_back = tz <= min(tx, ty) + 0.001;
		float is_ceil = smoothstep(0.65, 0.98, hit.y);
		float furniture = hit_back ? smoothstep(0.18, 0.0, abs(hit.x - (h_col - 0.5) * 0.9)) * smoothstep(0.1, -0.5, hit.y) : 0.0;

		// Jalousien-Lamellen (bei ca. 55 % der Fenster im oberen Bereich)
		float blind_drop = mix(0.28, 0.72, h_blind);
		float in_blind = step(0.45, h_blind) * step(1.0 - blind_drop, UV.y);
		float slat = 0.45 + 0.55 * sin(UV.y * 120.0 + h_col * 3.14);
		float blind_mask = clamp(1.0 - in_blind * (0.48 + 0.32 * slat), 0.18, 1.0);

		// Tages-Glas + dezenter Staub am unteren Rahmen
		float dust = smoothstep(0.18, 0.0, UV.y) * 0.45;
		vec3 interior_day = vec3(0.06, 0.07, 0.09) * wall_ao * blind_mask * (1.0 - furniture * 0.35);
		vec3 day_glass = mix(mix(glass_tint.rgb, interior_day, 0.55),
			sky_tint.rgb * (1.0 - night_amount * 0.72), fresnel * 0.76);
		day_glass = mix(day_glass, vec3(0.16, 0.15, 0.14), dust);

		ALBEDO = day_glass;
		ROUGHNESS = mix(0.09, 0.38, dust);
		METALLIC = 0.24;
		SPECULAR = 0.90;

		// Nachtlicht: ~44 % der Raeume leuchten warm-gelb, Buero-kuehl oder gedaempft
		float lit_mask = smoothstep(0.54, 0.61, h_room);
		float night_fade = smoothstep(0.12, 0.78, night_amount);
		vec3 warm_room = vec3(1.0, 0.75, 0.40);
		vec3 cool_room = vec3(0.70, 0.85, 1.0);
		vec3 room_col = mix(warm_room, cool_room, step(0.72, h_col));
		float ceiling_lamp = (0.65 + 0.55 * is_ceil) * (hit_back ? 1.0 : 0.82);
		float interior_light = wall_ao * ceiling_lamp * (1.0 - furniture * 0.65) * blind_mask;
		EMISSION = room_col * (lit_mask * night_fade * interior_light * 1.48);
	}
}
