shader_type canvas_item;
render_mode unshaded;

uniform vec2 sheet_size = vec2(720.0, 320.0);
uniform bool finale = false;
uniform bool portrait_stage = false;
uniform sampler2D finish_print : source_color, filter_linear_mipmap, repeat_disable;

float rounded_box(vec2 p, vec2 half_size, float radius) {
	vec2 d = abs(p) - half_size + radius;
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - radius;
}

void fragment() {
	vec2 pixel = UV * sheet_size;
	float dist = rounded_box(pixel - sheet_size * 0.5, sheet_size * 0.5 - 1.5, 22.0);
	float aa = max(fwidth(dist), 0.7);
	vec3 light = finale ? vec3(1.0, 0.974, 0.868) : vec3(0.953, 1.0, 0.971);
	vec3 low = finale ? vec3(1.0, 0.802, 0.564) : vec3(0.627, 0.899, 0.839);
	float tone = smoothstep(0.21, 1.16, 0.70 * UV.y + 0.46 * (1.0 - UV.x));
	vec3 surface = mix(light, low, tone);
	// Nested printed arcs wind in from the corners of the enamel ticket.
	float ring = length((UV - vec2(-0.09, 1.34)) * vec2(sheet_size.x / sheet_size.y, 1.0));
	float band = 1.0 - smoothstep(0.005, 0.011, abs(fract(ring * 3.2) - 0.5));
	float halo = (1.0 - smoothstep(0.37, 0.98, UV.x)) * smoothstep(0.42, 0.98, UV.y);
	surface = mix(surface, vec3(1.0, 0.99, 0.90), band * halo * 0.65);
	vec3 rim = finale ? vec3(0.79, 0.52, 0.26) : vec3(0.28, 0.63, 0.59);
	if (finale) {
		// Keep the ribbon and crystals undistorted as the ticket stacks in portrait.
		vec2 uv_span = vec2(min(1.0, sheet_size.x / sheet_size.y / 2.70), min(1.0, 2.70 * sheet_size.y / sheet_size.x));
		surface = texture(finish_print, vec2(0.5, 1.0) + (UV - vec2(0.5, 1.0)) * uv_span).rgb;
	}
	if (portrait_stage) {
		vec2 p = (UV - vec2(0.5, 0.47)) * vec2(sheet_size.x / sheet_size.y, 1.0);
		float orbit = length(p);
		surface = mix(vec3(0.13, 0.55, 0.56), vec3(0.61, 0.86, 0.77), 1.0 - UV.y);
		surface = mix(surface, vec3(0.91, 0.97, 0.74), (1.0 - smoothstep(0.35, 0.38, orbit)) * 0.62);
		float glint = 1.0 - smoothstep(0.001, 0.006, abs(orbit - 0.415));
		surface = mix(surface, vec3(1.0, 0.97, 0.74), glint * 0.66);
		float ridge = smoothstep(0.0, 0.009, UV.y - (0.70 + sin(UV.x * 6.0 + 1.0) * 0.07));
		surface = mix(surface, vec3(0.53, 0.82, 0.75), ridge);
		float near_ridge = smoothstep(0.0, 0.009, UV.y - (0.80 + sin(UV.x * 4.8 - 1.2) * 0.08));
		surface = mix(surface, vec3(0.34, 0.70, 0.68), near_ridge);
		rim = vec3(0.28, 0.63, 0.59);
	}
	surface = mix(surface, rim, smoothstep(-2.6, -1.0, dist) * 0.9);
	surface = mix(surface, vec3(1.0, 0.99, 0.90), (1.0 - smoothstep(0.5, 1.6, abs(dist + 5.2))) * 0.95);
	COLOR = vec4(surface, 1.0 - smoothstep(-aa, aa, dist)) * COLOR;
}
