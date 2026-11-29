shader_type canvas_item;
render_mode unshaded;

uniform int tier = 4;
uniform float gleam = -1.0;
varying vec4 vertex_tint;

void vertex() {
	vertex_tint = COLOR;
}

void fragment() {
	vec4 ink = texture(TEXTURE, UV);
	float light = dot(ink.rgb, vec3(0.299, 0.587, 0.114));
	float ribbon = smoothstep(0.08, 0.30, ink.r - ink.g) * (1.0 - smoothstep(0.40, 0.67, ink.g));
	vec3 metal;
	vec3 silk;
	if (tier == 1) {
		metal = ink.rgb;
		silk = ink.rgb;
	} else if (tier == 2) {
		metal = mix(vec3(0.15, 0.29, 0.46), vec3(0.96, 1.0, 1.0), light);
		silk = mix(vec3(0.11, 0.25, 0.62), vec3(0.68, 0.89, 1.0), light);
	} else if (tier == 3) {
		metal = mix(vec3(0.31, 0.13, 0.12), vec3(1.0, 0.75, 0.49), light);
		silk = mix(vec3(0.41, 0.14, 0.23), vec3(0.95, 0.59, 0.53), light);
	} else {
		metal = mix(vec3(0.13, 0.37, 0.36), vec3(0.84, 0.96, 0.82), light);
		silk = mix(vec3(0.21, 0.43, 0.51), vec3(0.71, 0.86, 0.83), light);
	}
	vec3 face = mix(metal, silk, ribbon);
	float sheen = 0.0;
	if (tier == 1 && gleam >= 0.0) {
		sheen = 0.82 * (1.0 - smoothstep(0.008, 0.09, abs(UV.x + UV.y * 0.48 - gleam * 1.85 + 0.16)));
	} else if (tier == 2 && gleam >= 0.0) {
		float ring = abs(length((UV - vec2(0.5, 0.35)) * vec2(0.84, 1.0)) - gleam * 0.74);
		sheen = 0.80 * (1.0 - smoothstep(0.008, 0.045, ring));
	}
	COLOR = vec4(mix(face, vec3(1.0, 0.99, 0.93), sheen), ink.a) * vertex_tint;
}
