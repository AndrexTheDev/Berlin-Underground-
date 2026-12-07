shader_type spatial;
// Prozeduraler Action-Movie-Blutspritzer- & Blutlachen-Shader.
// Laeuft deterministisch in Mobile, Compatibility UND Forward+:
// keine Screen-Texture, keine Tiefen-Textur, kein Decal-Node.
//
// Vertrag mit GorePoolManager & test_renderer_compatibility.gd:
//   tint          - Blutfarbe
//   dryness       - 0 = frisch/nass-glaenzend, 1 = dunkel/getrocknet
//   seed          - 0..100, Seed fuer organisches Splattermuster
//   splat_scale   - Groessenfaktor
//   is_pool       - 0 = Richtungsspritzer mit radialen Streifen, 1 = expandierende Blutlache
//   pool_progress - 0..1 Wachstum der Lache
//   billboard_mode- 0 = liegt flach auf Boden/Wand, 1 = Billboard zur Kamera

render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.46, 0.02, 0.02, 1.0);
uniform float dryness : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform float splat_scale : hint_range(0.2, 2.5) = 1.0;
uniform float surface_lift : hint_range(0.0, 0.05) = 0.012;
uniform float is_pool : hint_range(0.0, 1.0) = 0.0;
uniform float pool_progress : hint_range(0.05, 1.0) = 1.0;
uniform float billboard_mode : hint_range(0.0, 1.0) = 0.0;

varying vec2 uv_local;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i + vec2(seed, 0.0));
	float b = hash12(i + vec2(1.0, 0.0) + vec2(seed, 0.0));
	float c = hash12(i + vec2(0.0, 1.0) + vec2(seed, 0.0));
	float d = hash12(i + vec2(1.0, 1.0) + vec2(seed, 0.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float sum = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		sum += value_noise(p) * amp;
		p *= 2.07;
		amp *= 0.5;
	}
	return sum;
}

void vertex() {
	uv_local = UV;
	if (billboard_mode > 0.5) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0),
			vec4(vec3(0.0, 1.0, 0.0), 0.0),
			vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0),
			MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	}
}

void fragment() {
	vec2 p = (uv_local - vec2(0.5)) * 2.0 / max(splat_scale, 0.01);
	if (is_pool > 0.5) {
		p /= mix(0.28, 1.0, pool_progress);
	}
	float r = length(p);
	float angle = atan(p.y, p.x);

	// Action-Film-Streaks: feine radiale Spritzstrahlen + zentrale Masse
	float ray_noise = value_noise(vec2(angle * 4.5 + seed, r * 2.2));
	float fine_rays = pow(clamp(value_noise(vec2(angle * 13.0 - seed * 1.7, 1.3)), 0.0, 1.0), 2.4);
	float streak_reach = mix(fine_rays * 0.65 + ray_noise * 0.35, ray_noise * 0.25, is_pool);

	float organic = fbm(p * 3.8 + vec2(seed));
	float core_radius = mix(0.54, 0.84, is_pool) + streak_reach * 0.52 - organic * 0.36;
	float core = smoothstep(core_radius + 0.06, core_radius - 0.14, r);

	// Satellitentropfen ausserhalb des Hauptflecks
	float drop_field = value_noise(p * 11.5 + vec2(seed * 0.7, -seed * 0.4));
	float drops = smoothstep(0.76, 0.88, drop_field) * smoothstep(1.05, 0.35, r) * (1.0 - is_pool * 0.85);

	float mask = clamp(max(core, drops * 0.92), 0.0, 1.0);
	if (mask < 0.05) {
		discard;
	}

	// Tieferes arterielles Zentrum + hellerer sauerstoffreicher Rand
	float depth_center = smoothstep(0.65, 0.0, r) * (0.65 + 0.35 * organic);
	vec3 arterial_bright = tint.rgb * 1.25 + vec3(0.08, 0.0, 0.0);
	vec3 deep_clot = tint.rgb * 0.32 + vec3(0.02, 0.0, 0.0);
	vec3 fresh = mix(arterial_bright, deep_clot, clamp(depth_center, 0.0, 1.0));
	vec3 dried = tint.rgb * 0.22 + vec3(0.04, 0.015, 0.01);
	vec3 col = mix(fresh, dried, dryness);

	// Feuchter Spekular-Glanz (nasses Blut fängt Umgebungslicht)
	float wet = 1.0 - dryness;
	float sheen = wet * smoothstep(0.75, 0.15, r) * (0.12 + 0.18 * fine_rays);

	ALBEDO = col;
	EMISSION = col * (0.18 * wet) + vec3(sheen * 0.35, 0.0, 0.0);
	ALPHA = mask * mix(0.96, 0.82, dryness);
	ROUGHNESS = mix(0.10, 0.88, dryness);
	METALLIC = mix(0.08, 0.0, dryness);
	SPECULAR = mix(0.85, 0.12, dryness);
}
