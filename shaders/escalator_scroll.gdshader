shader_type spatial;
// U-Bahn-Rolltreppen-Stufen im MultiMesh (1 Draw Call, kompatibel mit mobile & gl_compatibility).
render_mode cull_back, specular_schlick_ggx;

uniform float scroll_speed = 0.85;
uniform vec3 tread_color : source_color = vec3(0.28, 0.30, 0.33);
uniform vec3 hazard_color : source_color = vec3(0.95, 0.76, 0.10);

void fragment() {
	float v = fract(UV.y - TIME * scroll_speed);
	float rib = smoothstep(0.18, 0.35, fract(v * 6.0));
	float step_seam = smoothstep(0.05, 0.12, v) * smoothstep(0.98, 0.90, v);
	float edge_band = step(0.88, abs(UV.x * 2.0 - 1.0));
	vec3 metal = tread_color * mix(0.62, 1.18, rib) * mix(0.55, 1.0, step_seam);
	ALBEDO = mix(metal, hazard_color, edge_band);
	METALLIC = mix(0.65, 0.15, edge_band);
	ROUGHNESS = mix(0.38, 0.55, edge_band);
	if (edge_band > 0.5) {
		EMISSION = hazard_color * 0.22;
	}
}
