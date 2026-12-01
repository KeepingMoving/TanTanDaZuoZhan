shader_type canvas_item;
render_mode unshaded;

varying vec2 court_point;
uniform vec4 ink_colors[32];

void vertex() {
	court_point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	int cell = int(round(texture(TEXTURE, UV).r * 255.0));
	vec4 ink = ink_colors[cell & 31];
	ink.a *= (cell & 64) != 0 ? 218.0 / 255.0 : 174.0 / 255.0;
	// Screen-printed diagonal, horizontal or speckled ink distinguishes adjacent colours.
	float marker = mod(floor(ink.r * 7.0 + ink.b * 9.0), 3.0);
	vec2 p = court_point / 18.0;
	float pattern;
	if (marker < 0.5) {
		pattern = 1.0 - smoothstep(0.04, 0.14, abs(fract(p.x * 0.8 + p.y) - 0.5));
	} else if (marker < 1.5) {
		pattern = 1.0 - smoothstep(0.07, 0.15, length(fract(p) - 0.5));
	} else {
		pattern = 1.0 - smoothstep(0.04, 0.12, abs(fract(p.y) - 0.5));
	}
	COLOR = vec4(mix(ink.rgb, vec3(1.0), 0.15 * pattern), ink.a);
}
