shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform float strength = 0.75;
uniform float preset_id = 0.0;
uniform float brightness = 1.0;
uniform float contrast = 1.04;
uniform float saturation = 0.88;
uniform float grain_amount = 0.018;
uniform float vignette_amount = 0.16;

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec4 src = textureLod(screen_texture, SCREEN_UV, 0.0);
	vec3 col = src.rgb;

	// Soft-knee saturation compression: pulls overly loud Kenney/Quaternius
	// primaries into the same tonal range as PBR asphalt and concrete.
	float y = luma(col);
	float sat_mix = mix(1.0, saturation, strength);
	vec3 desaturated = mix(vec3(y), col, sat_mix);

	// Split-toning per Berlin style preset:
	// 0 = Berlin Film (cool slate shadows, warm sodium highlights)
	// 1 = Roh / Brutalismus (gritty desaturated concrete look)
	// 2 = Nacht-Neon (deep cyan shadows, punchy amber-magenta highlights)
	vec3 shadow_tint = vec3(0.92, 0.97, 1.04);
	vec3 high_tint = vec3(1.04, 0.99, 0.93);
	if (preset_id > 0.5 && preset_id < 1.5) {
		shadow_tint = vec3(0.95, 0.95, 0.95);
		high_tint = vec3(1.01, 1.00, 0.98);
		desaturated = mix(vec3(y), desaturated, 0.86);
	} else if (preset_id >= 1.5) {
		shadow_tint = vec3(0.86, 0.96, 1.10);
		high_tint = vec3(1.08, 0.96, 1.02);
	}

	float hi = smoothstep(0.18, 0.85, y);
	vec3 graded = desaturated * mix(shadow_tint, high_tint, hi);

	// Contrast & brightness around filmic mid-gray.
	graded = (graded - vec3(0.5)) * mix(1.0, contrast, strength) + vec3(0.5);
	graded *= brightness;

	// Subtle filmic S-curve compression to avoid clipped neon flats.
	vec3 curved = graded / (graded + vec3(0.92)) * 1.92;
	vec3 out_col = mix(col, mix(graded, curved, 0.42), strength);

	// Micro-grain + vignette to blend low-poly edges organically.
	vec2 centered = SCREEN_UV - vec2(0.5);
	float vig = 1.0 - dot(centered, centered) * vignette_amount * 1.6 * strength;
	float noise = fract(sin(dot(SCREEN_UV * 1280.0 + TIME * 17.0, vec2(12.9898, 78.233))) * 43758.5453);
	out_col = out_col * clamp(vig, 0.55, 1.05) + (noise - 0.5) * grain_amount * strength;

	COLOR = vec4(clamp(out_col, 0.0, 1.0), 1.0);
}
