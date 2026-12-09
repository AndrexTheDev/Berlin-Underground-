shader_type spatial;
// Compatibility-sicherer Niederschlag als 1-Draw-Call-MultiMesh (mobile & gl_compatibility).
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform vec2 wind_xz = vec2(1.2, 0.4);
uniform float fall_speed = 16.0;
uniform float is_snow = 0.0;
uniform float precip_alpha = 0.45;
uniform vec3 precip_color : source_color = vec3(0.75, 0.82, 0.90);

void vertex() {
	float phase = INSTANCE_CUSTOM.r;
	float speed_mul = mix(0.80, 1.25, INSTANCE_CUSTOM.g);
	float drop_y = mod(phase * 22.0 - TIME * fall_speed * speed_mul, 22.0);
	vec2 streak = wind_xz * (1.0 - UV.y) * mix(0.06, 0.015, is_snow);
	vec3 local = VERTEX;
	local.x *= mix(1.0, 2.4, is_snow);
	local.y *= mix(1.0, 0.14, is_snow);
	local.xz += streak + vec2(sin(TIME * 2.1 + phase * 18.0) * 0.25 * is_snow, 0.0);
	local.y += drop_y;
	VERTEX = local;
}

void fragment() {
	vec2 c = abs(UV - vec2(0.5)) * 2.0;
	float shape = mix(
		1.0 - smoothstep(0.35, 1.0, c.x),
		1.0 - smoothstep(0.30, 1.0, length(c)),
		is_snow
	);
	ALBEDO = precip_color;
	ALPHA = shape * precip_alpha;
}
