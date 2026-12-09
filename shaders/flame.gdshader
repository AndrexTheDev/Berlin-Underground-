shader_type spatial;
// Flamme als billboardetes Quad (MultiMesh-Instanz), NICHT als GPUParticles3D:
// der Compatibility-Renderer kann GPUParticles3D nicht, die Tests laufen aber
// mit beiden Renderern. Gleiche Technik wie shaders/blood_splat.gdshader.
//
// Vertrag mit FireSystem:
//   time_offset - 0..10, verschiebt das Flackern pro Segment
//   heat        - 0..1, Brennintensitaet (Ein-/Ausblenden am Lebensende)
//   fuel_kind   - 0.0 = Benzin (Orange-Gelb), 1.0 = Alkohol (Cyan-Blau)

render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

varying vec2 uv_local;
varying float heat;
varying float time_offset;
varying float fuel_kind;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	uv_local = UV;
	heat = INSTANCE_CUSTOM.r;
	time_offset = INSTANCE_CUSTOM.g;
	fuel_kind = INSTANCE_CUSTOM.b;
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
	float narrow = mix(0.85, 0.15, uv_local.y);
	float flicker = hash12(floor(vec2(uv_local.x * 7.0, uv_local.y * 9.0 - time_offset * 6.0)));
	float edge = abs(p.x) - narrow + flicker * 0.30;
	if (edge > 0.0 || uv_local.y > 1.0) {
		discard;
	}
	float core = smoothstep(0.75, 0.15, abs(p.x) / max(narrow, 0.05));
	float vertical = smoothstep(1.0, 0.15, uv_local.y);
	vec3 gas_hot = vec3(1.0, 0.92, 0.62);
	vec3 gas_mid = vec3(1.0, 0.55, 0.12);
	vec3 gas_tip = vec3(0.75, 0.16, 0.03);
	vec3 alc_hot = vec3(0.82, 0.96, 1.0);
	vec3 alc_mid = vec3(0.24, 0.66, 1.0);
	vec3 alc_tip = vec3(0.18, 0.22, 0.88);
	vec3 hot = mix(gas_hot, alc_hot, fuel_kind);
	vec3 mid = mix(gas_mid, alc_mid, fuel_kind);
	vec3 tip = mix(gas_tip, alc_tip, fuel_kind);
	vec3 col = mix(tip, mid, core);
	col = mix(col, hot, core * vertical * 0.85);
	ALBEDO = col * (0.6 + heat * 0.8);
	ALPHA = clamp(core * vertical * heat, 0.0, 1.0) * 0.85;
}
