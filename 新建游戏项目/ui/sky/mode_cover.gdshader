shader_type canvas_item;
render_mode unshaded;

uniform vec2 card_size = vec2(150.0, 200.0);
uniform vec4 ink : source_color = vec4(0.24, 0.16, 0.23, 1.0);
uniform int motif = 0;
uniform float selected : hint_range(0.0, 1.0) = 0.0;
uniform float pointed : hint_range(0.0, 1.0) = 0.0;

float rounded_box(vec2 point, vec2 half_size, float radius) {
	vec2 q = abs(point) - half_size + vec2(radius);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
}

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 direction = b - a;
	return length(p - a - direction * clamp(dot(p - a, direction) / dot(direction, direction), 0.0, 1.0));
}

void fragment() {
	vec2 extent = max(card_size, vec2(1.0));
	float emphasis = max(selected, pointed * 0.65);
	float t = TIME + float(motif) * 1.4;
	float zoom = 1.029 + 0.016 * emphasis + 0.008 * sin(t * 1.3);
	vec2 drift = vec2(sin(t * 1.1), cos(t * 0.83)) * vec2(0.007, 0.005);
	vec2 anchor = vec2(0.5, 0.31);
	vec2 art_uv = (UV - anchor) / zoom;
	float ratio = (extent.x / extent.y) * TEXTURE_PIXEL_SIZE.x / TEXTURE_PIXEL_SIZE.y;
	art_uv *= vec2(min(1.0, ratio), min(1.0, 1.0 / ratio));
	vec2 uv = art_uv + anchor + drift;
	float cycle = fract(t * 0.46);
	if (motif == 0) {
		float bounce = sin(cycle * PI);
		// Lift the airborne frog while the drumhead below stays in place.
		float body = smoothstep(0.0, 0.16, uv.y) * (1.0 - smoothstep(0.50, 0.74, uv.y));
		uv.y += bounce * bounce * 0.024 * body;
	} else if (motif == 1) {
		float paint = smoothstep(0.43, 0.85, uv.y);
		uv.x += sin(uv.y * 12.0 - t * 2.5) * paint * 0.011;
	}
	vec3 scene = texture(TEXTURE, uv).rgb;

	// A drum releases a sound wave, paint catches a passing glint, the safe ring contracts.
	float light;
	if (motif == 1) {
		float glint = abs(UV.x + 0.40 * UV.y - mix(-0.24, 1.65, cycle));
		light = (1.0 - smoothstep(0.015, 0.11, glint)) * sin(cycle * PI);
	} else {
		// Ellipses follow the plane of the drumhead or the escape arena, below the character.
		vec2 origin = motif == 0 ? vec2(0.48, 0.61) : vec2(0.52, 0.62);
		float radius = motif == 0 ? mix(0.03, 0.46, cycle) : mix(0.54, 0.16, cycle);
		float ripple = length((UV - origin) * vec2(extent.x / extent.y, 2.5));
		light = (1.0 - smoothstep(0.0, 0.018, abs(ripple - radius))) * sin(cycle * PI);
	}
	scene += vec3(1.0, 0.94, 0.73) * light * (0.065 + 0.115 * emphasis);
	scene = mix(scene, ink.rgb * 0.53, smoothstep(0.55, 1.0, UV.y) * 0.78);

	float border = mix(1.8, 3.0, selected);
	float radius = clamp(extent.x * 0.105, 9.0, 19.0);
	float distance_to_edge = rounded_box((UV - vec2(0.5)) * extent, extent * 0.5 - vec2(1.0), radius);
	vec3 rim = mix(vec3(0.94, 0.99, 1.0), vec3(1.0, 0.83, 0.37), selected);
	scene = mix(scene, rim, smoothstep(-border - 0.6, -border + 0.5, distance_to_edge));
	float chip_radius = clamp(extent.x * 0.075, 8.0, 12.0);
	vec2 chip = (UV * extent - vec2(extent.x - chip_radius - 7.0, chip_radius + 7.0)) / chip_radius;
	float dot_mask = 1.0 - smoothstep(0.91, 1.0, length(chip));
	float check_distance = min(segment_distance(chip, vec2(-0.46, -0.01), vec2(-0.13, 0.32)),
			segment_distance(chip, vec2(-0.13, 0.32), vec2(0.48, -0.34)));
	vec3 check_color = mix(vec3(1.0, 0.93, 0.65), ink.rgb * 0.62, 1.0 - smoothstep(0.11, 0.19, check_distance));
	scene = mix(scene, check_color, selected * dot_mask);
	float alpha = 1.0 - smoothstep(-0.6, 0.6, distance_to_edge);
	COLOR = vec4(scene, alpha) * COLOR.a;
}
