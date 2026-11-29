shader_type canvas_item;
render_mode unshaded;

varying vec2 court_point;

void vertex() {
	court_point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 ink = texture(TEXTURE, UV);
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
