shader_type spatial;
// Flamme als billboardetes Quad (MultiMesh-Instanz), NICHT als GPUParticles3D:
// der Compatibility-Renderer kann GPUParticles3D nicht, die Tests laufen aber
// mit beiden Renderern. Gleiche Technik wie shaders/blood_splat.gdshader.
//
// Vertrag mit FireSystem:
//   time_offset - 0..10, verschiebt das Flackern pro Segment
//   heat        - 0..1, Brennintensitaet (Ein-/Ausblenden am Lebensende)

render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

varying vec2 uv_local;
// Pro Instanz (MultiMesh.use_custom_data): r = heat, g = Zeitversatz.
// Ohne den Versatz flackern alle Flammen der Spur synchron — sichtbar falsch.
varying float heat;
varying float time_offset;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	uv_local = UV;
	heat = INSTANCE_CUSTOM.r;
	time_offset = INSTANCE_CUSTOM.g;
	// Billboard: immer zur Kamera drehen.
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
	vec2 p = (uv_local - vec2(0.5, 0.0)) * vec2(2.0, 1.0);
	// Flammenform: nach oben breiter werdendes Dreieck mit ausgefranstem Rand.
	float narrow = mix(0.85, 0.15, uv_local.y);
	float flicker = hash12(floor(vec2(uv_local.x * 7.0, uv_local.y * 9.0 - time_offset * 6.0)));
	float edge = abs(p.x) - narrow + flicker * 0.30;
	if (edge > 0.0 || uv_local.y > 1.0) {
		discard;
	}
	float core = smoothstep(0.75, 0.15, abs(p.x) / max(narrow, 0.05));
	float vertical = smoothstep(1.0, 0.15, uv_local.y);
	vec3 hot = vec3(1.0, 0.92, 0.62);
	vec3 mid = vec3(1.0, 0.55, 0.12);
	vec3 tip = vec3(0.75, 0.16, 0.03);
	vec3 col = mix(tip, mid, core);
	col = mix(col, hot, core * vertical * 0.85);
	ALBEDO = col * (0.6 + heat * 0.8);
	ALPHA = clamp(core * vertical * heat, 0.0, 1.0) * 0.85;
}
