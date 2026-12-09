shader_type spatial;
// Blinkende Warn-/Leuchtfeuer fuer Fernsehturm, Baustellen und Landmarken (0 CPU-Last).
render_mode cull_back, specular_schlick_ggx;

uniform vec3 light_color : source_color = vec3(1.0, 0.14, 0.10);
uniform float blink_hz = 1.25;
uniform float min_emit = 0.25;
uniform float max_emit = 3.8;

void fragment() {
	float pulse = 0.5 + 0.5 * sin(TIME * blink_hz * 6.2831853);
	float sharp = smoothstep(0.32, 0.92, pulse);
	float energy = mix(min_emit, max_emit, sharp);
	ALBEDO = light_color;
	ROUGHNESS = 0.22;
	METALLIC = 0.10;
	EMISSION = light_color * energy;
}
