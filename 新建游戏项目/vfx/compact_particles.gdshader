shader_type canvas_item;
render_mode unshaded;

uniform sampler2D falloff : filter_linear, repeat_disable;
uniform sampler2D spark : source_color, filter_linear, repeat_disable;
uniform sampler2D puffs : source_color, filter_linear, repeat_disable;
// Atlas red weights the particle tint, green weights the painted highlight.
uniform sampler2D shapes : filter_linear_mipmap, repeat_disable;
varying flat vec4 particle;
varying flat vec4 tint;

void vertex() {
	particle = INSTANCE_CUSTOM;
	tint = COLOR;
}

void fragment() {
	int slot = int(round(particle.x * 31.0));
	float halo = particle.z * 4.0;
	vec2 point = (UV * 2.0 - 1.0) * max(2.0, halo);
	// QuadMesh UVs run upward in the 2D canvas.
	point.y = -point.y;
	vec4 body = vec4(0.0);
	if (slot == 16) {
		body = tint;
		body.a *= texture(falloff, 0.5 + point / 2.7).a;
	} else if (slot >= 12 && slot <= 14) {
		vec2 local = point * 0.5 + 0.5;
		if (all(greaterThanEqual(local, vec2(0.0))) && all(lessThanEqual(local, vec2(1.0)))) {
			if (slot == 12) {
				body = texture(spark, local) * tint;
			} else {
				vec2 frame = vec2(min(7.0, floor(particle.y * 8.0)), float(slot - 13));
				body = texture(puffs, (frame + local) / vec2(8.0, 2.0)) * tint;
			}
		}
	} else {
		vec2 shape_point = point;
		if (slot == 5) {
			// The confetti turns edge-on over its lifetime.
			shape_point.x *= 0.79 / max(particle.y, 0.22);
		}
		vec2 local = 0.5 + shape_point * (28.0 / 128.0);
		if (all(greaterThan(local, vec2(0.0))) && all(lessThan(local, vec2(1.0)))) {
			vec2 tile = vec2(float(slot % 4), float(slot / 4));
			vec4 mask = texture(shapes, (tile + local) * 0.25);
			body = vec4(tint.rgb * mask.r + vec3(1.0, 0.98, 0.94) * mask.g, tint.a * mask.a);
		}
	}
	// Composite the original soft halo behind this grain in the same instance.
	float glow_alpha = 0.0;
	if (halo > 0.0) {
		glow_alpha = texture(falloff, 0.5 + point / (2.0 * halo)).a * tint.a * particle.w * 0.9;
	}
	float behind = glow_alpha * (1.0 - body.a);
	float alpha = body.a + behind;
	COLOR = vec4((body.rgb * body.a + tint.rgb * behind) / max(alpha, 0.00001), alpha);
}
