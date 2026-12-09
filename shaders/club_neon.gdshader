shader_type spatial;
// Pulsierende Berliner Club- & Bar-Neonschilder (128 BPM, 0 CPU-Last).
render_mode cull_back, unshaded, shadows_disabled;

uniform vec3 neon_color : source_color = vec3(0.95, 0.25, 0.85);
uniform float bpm = 128.0;
uniform float phase_offset = 0.0;

void fragment() {
	float beat = pow(0.5 + 0.5 * sin(TIME * (bpm / 60.0) * 6.2831853 + phase_offset), 3.0);
	vec2 edge = abs(UV - vec2(0.5)) * 2.0;
	float border = smoothstep(0.76, 0.96, max(edge.x, edge.y));
	float pulse = mix(1.55, 2.65, beat) + border * 0.65;
	ALBEDO = neon_color * pulse;
}
