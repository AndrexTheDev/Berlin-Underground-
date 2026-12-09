shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform float stim_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float alc_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float calm_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float weed_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float ecstasy_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float hangover_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float bleed_intensity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered) * 1.4142135;
	float edge = smoothstep(0.24, 1.0, dist);

	float wave = sin(UV.y * 18.0 + TIME * (2.5 + stim_intensity * 4.5 + ecstasy_intensity * 3.8))
		* cos(UV.x * 14.0 - TIME * 1.9);
	float mdma_shift = 0.5 + 0.5 * sin(TIME * 3.4 + dist * 6.0);

	vec3 stim_col = vec3(0.95, 0.42, 0.14) * stim_intensity;
	vec3 alc_col = vec3(0.48, 0.22, 0.72) * alc_intensity;
	vec3 calm_col = vec3(0.18, 0.56, 0.62) * calm_intensity;
	vec3 weed_col = vec3(0.26, 0.74, 0.24) * weed_intensity;
	vec3 mdma_col = mix(vec3(0.96, 0.22, 0.78), vec3(0.16, 0.92, 0.96), mdma_shift) * ecstasy_intensity;
	vec3 hang_col = vec3(0.32, 0.34, 0.28) * hangover_intensity;
	vec3 bleed_col = vec3(0.68, 0.04, 0.04) * bleed_intensity;

	float total_fx = clamp(
		stim_intensity + alc_intensity + calm_intensity + weed_intensity
		+ ecstasy_intensity + hangover_intensity + bleed_intensity, 0.0, 1.8);
	vec3 tint = stim_col + alc_col + calm_col + weed_col + mdma_col + hang_col + bleed_col;
	if (total_fx > 0.001) {
		tint /= max(total_fx, 1.0);
	}

	float pulse = 0.5 + 0.5 * wave;
	float vig_alpha = edge * (
		stim_intensity * (0.20 + 0.10 * pulse)
		+ alc_intensity * (0.28 + 0.14 * pulse)
		+ calm_intensity * 0.18
		+ weed_intensity * (0.24 + 0.08 * sin(TIME * 1.4 + UV.y * 6.0))
		+ ecstasy_intensity * (0.30 + 0.16 * pulse)
		+ hangover_intensity * 0.22
		+ bleed_intensity * (0.34 + 0.14 * abs(sin(TIME * 4.2)))
	);

	COLOR = vec4(tint, clamp(vig_alpha, 0.0, 0.60));
}
