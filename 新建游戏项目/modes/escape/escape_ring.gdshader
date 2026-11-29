shader_type canvas_item;
render_mode unshaded;

uniform vec2 ring_center = vec2(740.0, 420.0);
uniform float ring_radius = 400.0;
uniform float preview_radius = 400.0;
uniform bool warning = false;
varying vec2 world_point;

void vertex() {
	world_point = VERTEX;
}

void fragment() {
	vec2 offset = world_point - ring_center;
	float dist = length(offset);
	float outside = smoothstep(ring_radius - 1.0, ring_radius + 1.0, dist);
	float stripe = smoothstep(0.70, 0.81, fract((world_point.x - world_point.y) / 31.0));
	vec4 shade = vec4(mix(vec3(0.49, 0.21, 0.22), vec3(0.58, 0.28, 0.25), stripe), outside * (0.36 + 0.08 * stripe));
	float border = 1.0 - smoothstep(2.8, 4.1, abs(dist - ring_radius));
	float angle = atan(offset.y, offset.x + 0.0001);
	float dash = step(0.36, fract(angle * 6.3662));
	vec3 line = mix(vec3(0.99, 0.92, 0.73), vec3(0.92, 0.44, 0.23), dash);
	if (warning) {
		line = mix(line, vec3(1.0, 0.92, 0.50), (sin(TIME * 5.0) + 1.0) * 0.25);
	}
	float edge = (1.0 - smoothstep(4.0, 5.8, abs(dist - ring_radius))) * 0.85;
	float guide = (1.0 - smoothstep(0.8, 1.9, abs(dist - preview_radius))) * dash * step(6.0, ring_radius - preview_radius);
	COLOR = mix(mix(mix(shade, vec4(0.18, 0.32, 0.30, 0.64), guide), vec4(0.49, 0.27, 0.19, 1.0), edge), vec4(line, 1.0), border);
}
