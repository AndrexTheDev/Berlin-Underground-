shader_type spatial;
// Blutspritzer als billboardetes QuadMesh (statt Decal-Node).
// Laeuft in Mobile UND Compatibility: keine Screen-Texture, keine Tiefen-Textur,
// kein Decal-API. Deshalb deterministisch sichtbar in beiden Renderern.
//
// Vertrag mit GorePoolManager:
//   tint        - Grundfarbe des Blutes
//   dryness     - 0 = frisch/feucht-glänzend, 1 = getrocknet/matt-dunkel
//   seed        - 0..100, verschiebt das Splatter-Muster pro Instanz
//   splat_scale - Multiplikator der Splatter-Ausdehnung

render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.42, 0.03, 0.03, 1.0);
uniform float dryness : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform float splat_scale : hint_range(0.2, 2.5) = 1.0;
// Offsets, die der Lift-Shader beim Aufsetzen auf die Wand korrigiert
uniform float surface_lift : hint_range(0.0, 0.05) = 0.012;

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
	// Billboard: Quad immer zur Kamera drehen, unabhaengig von der Wandnormale.
	// (Ersetzt fehlende Decal-Projektion ohne Screen-Space-Daten.)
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

void fragment() {
	vec2 p = (uv_local - vec2(0.5)) * 2.0 / max(splat_scale, 0.01);
	float r = length(p);
	// Hauptspritzer + Satellitentropfen
	float core = smoothstep(0.95, 0.25, r + fbm(p * 4.0 + vec2(seed)) * 0.55 - 0.18);
	float droplets = smoothstep(0.62, 0.30, r - fbm(p * 9.0 - seed) * 0.85);
	float mask = clamp(core * 0.9 + droplets * 0.55, 0.0, 1.0);
	if (mask < 0.04) {
		discard;
	}
	vec3 fresh = tint.rgb * 0.85;
	vec3 dried = tint.rgb * 0.34 + vec3(0.05, 0.02, 0.015);
	vec3 col = mix(fresh, dried, dryness);
	// Feucht glänzend: leichte Aufhellung der Mitte, trocknet aus.
	float sheen = (1.0 - dryness) * smoothstep(0.5, 0.0, r) * 0.35;
	ALBEDO = col + sheen;
	ALPHA = mask * mix(0.92, 0.78, dryness);
	ROUGHNESS = mix(0.25, 0.95, dryness);
	SPECULAR = mix(0.6, 0.1, dryness);
	// Kein Depth-Write (depth_draw_never), damit sich Spritzer nicht z-fighten.
}
