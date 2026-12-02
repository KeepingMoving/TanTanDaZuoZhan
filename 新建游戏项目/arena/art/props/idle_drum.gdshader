shader_type canvas_item;
render_mode unshaded;

varying float radius;
varying vec4 tint;

void vertex() {
	// The quad has a 20% margin for the rim and its offset shadow.
	radius = abs(VERTEX.x) / 1.2;
	tint = COLOR;
}

void fragment() {
	vec2 point = (UV * 2.0 - 1.0) * (1.2 * radius);
	float distance_to_center = length(point);
	// Match the antialiased fringe of the filled circles on a raised drum.
	float feather = max(0.78, 0.5 * fwidth(distance_to_center));
	float rim_radius = radius + 1.01;
	float rim = 1.0 - smoothstep(rim_radius - feather, rim_radius + feather, distance_to_center);
	float shadow_radius = radius + 1.31;
	float shadow_distance = length(point - vec2(0.0, radius * 0.08));
	float shadow = 1.0 - smoothstep(shadow_radius - feather, shadow_radius + feather, shadow_distance);

	vec2 face_uv = point / (2.0 * radius) + 0.5;
	vec4 face = texture(TEXTURE, face_uv);
	if (any(lessThan(face_uv, vec2(0.0))) || any(greaterThan(face_uv, vec2(1.0)))) {
		face.a = 0.0;
	}
	float rim_alpha = rim * (1.0 - face.a);
	float shadow_alpha = shadow * (82.0 / 255.0) * (1.0 - face.a) * (1.0 - rim);
	float alpha = face.a + rim_alpha + shadow_alpha;
	vec3 rgb = face.rgb * face.a + vec3(1.0, 0.953, 0.851) * rim_alpha + vec3(0.298, 0.208, 0.278) * shadow_alpha;
	COLOR = vec4(rgb / max(alpha, 0.00001), alpha) * tint;
}
