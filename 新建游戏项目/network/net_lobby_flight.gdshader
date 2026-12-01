shader_type canvas_item;
render_mode unshaded;

uniform sampler2D canyon : source_color, filter_linear, repeat_disable;
uniform sampler2D wordmark : source_color, filter_linear, repeat_disable;
uniform float aspect = 1.77778;
uniform float elapsed = 0.0;
uniform float departure : hint_range(0.0, 1.0) = 0.0;

vec2 rotate_point(vec2 p, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float band(float distance_to_center, float half_width, float feather) {
	return 1.0 - smoothstep(half_width, half_width + feather, abs(distance_to_center));
}

// Perspective maps the foreground farther than the gate during the camera push.
vec3 canyon_color(vec2 p, float t) {
	vec2 gate = vec2(0.0, 0.058);
	float push = 1.0 - exp(-1.15 * t);
	float sway = sin(t * 0.76);
	vec2 ray = rotate_point(p - gate, -0.028 * exp(-1.1 * t) + 0.009 * sway);
	float near_ground = smoothstep(-0.05, 0.5, p.y);
	ray /= 1.09 + 0.16 * push + near_ground * (0.065 * push + 0.012 * sin(t * 1.8));
	ray += vec2(0.042 * exp(-1.6 * t) + 0.013 * sway, 0.006 * cos(t * 0.83));
	vec2 cover = vec2(1.0 / 1.77778, 1.0) * min(1.0, 1.77778 / aspect);
	return texture(canyon, vec2(0.5, 0.558) + ray * cover).rgb;
}

// Dust is distributed in perspective lanes. Only one lane is evaluated per pixel.
float flying_dust(vec2 p, float t) {
	vec2 ray = p - vec2(0.0, 0.058);
	float radius = max(length(ray), 0.035);
	float angle = atan(ray.y, ray.x + 0.00001) / TAU + 0.5;
	float spoke = floor(angle * 74.0);
	float seed = fract(sin(spoke * 53.37 + 1.0) * 2367.31);
	float side = (fract(angle * 74.0) - mix(0.19, 0.81, seed)) * radius;
	float travel = fract(log(radius) * 0.76 - t * (0.44 + 0.4 * seed) + seed * 13.93);
	float streak = band(travel - 0.5, 0.008 + 0.020 * seed, 0.018);
	return streak * band(side, 0.0011, 0.005) * smoothstep(0.09, 0.48, radius);
}

// The five-point brass inlay rotates with the enamel ball.
float star_radius(vec2 p) {
	float a = abs(mod(atan(p.x, -p.y) + PI / 5.0, TAU / 5.0) - PI / 5.0);
	return 0.16 * 0.51 * sin(PI / 5.0) / (0.51 * sin(a) + 0.16 * sin(PI / 5.0 - a));
}

vec3 pinball(vec3 scene, vec2 p, float t) {
	float phase = fract((t + 0.30) / 3.75);
	float side = mod(floor((t + 0.30) / 3.75), 2.0) < 1.0 ? -1.0 : 1.0;
	float depth = (1.0 - phase) * (1.0 - phase);
	vec2 start = vec2(side * min(0.64, aspect * 0.43), 0.43);
	vec2 centre = mix(vec2(0.0, 0.062), start, depth);
	centre.y -= 0.30 * sin(phase * PI) * (1.0 - phase);
	centre.x += side * 0.065 * sin(phase * TAU);
	float radius = mix(0.002, 0.087, depth);
	vec2 ball = (p - centre) / radius;
	float dist = length(ball);
	if (dist < 1.05) {
		vec3 n = vec3(ball, sqrt(max(0.0, 1.0 - dot(ball, ball))));
		vec2 roll = rotate_point(n.xy, side * (0.7 + 4.4 * phase));
		float stripe = band(roll.y + 0.20 * (1.0 - n.z) - 0.55, 0.09, 0.018);
		vec3 enamel = mix(vec3(0.015, 0.43, 0.53), vec3(0.97, 0.45, 0.055), stripe);
		vec2 stamp = roll - vec2(-0.12, -0.11);
		enamel = mix(enamel, vec3(1.0, 0.73, 0.21), smoothstep(-0.018, 0.018, star_radius(stamp) - length(stamp)));
		vec3 light = normalize(vec3(-0.62, -0.68, 0.55));
		vec3 reflect_dir = reflect(vec3(0.0, 0.0, -1.0), n);
		vec3 env = texture(canyon, vec2(0.5 + 0.46 * reflect_dir.x, 0.43 + 0.32 * reflect_dir.y)).rgb;
		float rim = pow(1.0 - n.z, 2.0);
		vec3 surface = enamel * (0.32 + 0.66 * max(0.0, dot(n, light)));
		surface += env * (0.15 + 0.62 * rim) + vec3(1.0, 0.91, 0.68) * pow(max(dot(reflect_dir, light), 0.0), 45.0);
		scene = mix(scene, surface, (1.0 - smoothstep(0.97, 1.02, dist)) * (1.0 - smoothstep(0.82, 1.0, phase)));
	}
	return scene;
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float t = elapsed;
	vec3 scene = canyon_color(p, t);
	scene += vec3(0.95, 0.72, 0.37) * flying_dust(p, t) * 0.70;
	scene = pinball(scene, p, t);

	// A jade-and-brass racing sash strikes diagonally, holds the original title,
	// then clears the view down the runway. Subsequent flybys leave time for the landscape.
	float shot = mod(t, 8.0);
	float enter = smoothstep(0.025, 0.42, shot);
	float leave = smoothstep(1.45, 2.15, shot);
	vec2 sash = rotate_point(p, 0.105);
	float half_width = min(0.48, aspect * 0.42);
	float sweep = mix(-aspect - 0.55, 0.0, enter) + (aspect + 0.55) * leave;
	vec2 title = sash - vec2(sweep, 0.0);
	float h = half_width / 2.759;
	float ribbon = band(title.y, 0.54 * h, 0.002) * band(title.x, half_width * 1.08, 0.24);
	vec3 silk = mix(vec3(0.027, 0.18, 0.22), vec3(0.08, 0.35, 0.37), clamp(0.55 - title.y / h, 0.0, 1.0));
	scene = mix(scene, silk, ribbon * 0.84);
	float hem = band(abs(title.y) - h * 0.57, 0.0016, 0.0018);
	scene = mix(scene, vec3(1.0, 0.81, 0.40), hem * band(title.x, half_width, 0.16) * 0.9);
	vec2 mark_uv = p / vec2(2.0 * half_width, 2.0 * h) + 0.5;
	if (all(greaterThanEqual(mark_uv, vec2(0.0))) && all(lessThanEqual(mark_uv, vec2(1.0)))) {
		vec4 mark = texture(wordmark, mark_uv);
		scene = mix(scene, mark.rgb, mark.a * enter * (1.0 - leave));
	}
	float diagonal = UV.x + 0.34 * UV.y;
	float leading = diagonal - mix(-0.21, 1.8, smoothstep(0.0, 0.48, shot));
	scene = mix(scene, vec3(1.0, 0.78, 0.24), 0.88 * band(leading, 0.013, 0.011));
	scene = mix(scene, vec3(0.69, 1.0, 0.90), 0.73 * band(leading + 0.040, 0.004, 0.004));
	float edge = diagonal - mix(-0.1, 1.44, departure);
	scene = mix(scene, vec3(1.0, 0.80, 0.42), band(edge - 0.014, 0.016, 0.010));
	COLOR = vec4(scene, smoothstep(-0.015, 0.016, edge));
}
