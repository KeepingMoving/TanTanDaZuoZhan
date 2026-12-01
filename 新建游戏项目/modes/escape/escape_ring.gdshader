shader_type canvas_item;
render_mode unshaded;

uniform vec2 ring_center = vec2(740.0, 420.0);
uniform vec2 court_size = vec2(1480.0, 840.0);
uniform float ring_radius = 400.0;
uniform float preview_radius = 400.0;
uniform bool show_preview = false;
uniform bool rectangular = true;
uniform float tile_reach;
uniform sampler2D cloud_bank : source_color, repeat_enable, filter_linear_mipmap;
varying vec2 world_point;

void vertex() {
	world_point = VERTEX;
	// UV is the shared center of this tile, including triangles clipped to a star or heart.
	// Collapse tiles whose entire fragment output would be transparent before rasterization.
	float px = max(0.5, 1.0 / max(length((CANVAS_MATRIX * MODEL_MATRIX)[0].xy), 0.001));
	float center_dist = distance(UV, ring_center);
	float margin = tile_reach + 4.0 * px;
	vec2 wall = min(UV, court_size - UV);
	bool clear_wall = !rectangular || min(wall.x, wall.y) > margin + 2.5 * px;
	bool clear_preview = !show_preview || (preview_radius > 0.0
		? abs(center_dist - preview_radius) > margin
		: center_dist > tile_reach + 14.0 * px);
	if (center_dist < ring_radius - margin && clear_wall && clear_preview) {
		VERTEX = UV;
	}
}

void fragment() {
	vec2 offset = world_point - ring_center;
	float dist = length(offset);
	float px = max(0.5, max(fwidth(world_point.x), fwidth(world_point.y)));
	float beyond = dist - ring_radius;
	vec4 zone = vec4(0.0);
	if (beyond > 0.0) {
		// One baked texture for moving cloud banks. Keep the clear side untouched;
		// brighter puff tops reach the rim before the shaded hollows behind them.
		vec3 cloud = texture(cloud_bank, world_point / 610.0 + TIME * vec2(0.003, -0.001)).rgb;
		float lightness = dot(cloud, vec3(0.25, 0.55, 0.20));
		float leading = smoothstep(0.0, 32.0, beyond + (lightness - 0.72) * 36.0);
		float veil = smoothstep(0.0, 4.0 * px, beyond);
		zone = vec4(cloud, veil * mix(0.26, 0.96, leading));
	}

	// The full rectangular court is safe at first. Draw its rim until the circle
	// moves inside each wall, then draw the arc that really governs life loss.
	vec2 wall_dist = abs(world_point - 0.5 * court_size) - 0.5 * court_size;
	float rim = dist - ring_radius;
	if (rectangular) {
		rim = max(rim, max(wall_dist.x, wall_dist.y) + 2.5 * px);
	}
	float rim_dist = abs(rim) / px;
	float edge = 1.0 - smoothstep(2.4, 3.4, rim_dist);
	float light = 1.0 - smoothstep(1.1, 1.9, rim_dist);
	zone = mix(zone, vec4(0.10, 0.35, 0.41, 1.0), edge);
	zone = mix(zone, vec4(0.88, 1.0, 0.86, 1.0), light);

	if (show_preview && preview_radius > 0.0 && ring_radius - preview_radius > 4.0 * px) {
		float guide_dist = abs(dist - preview_radius) / px;
		if (guide_dist < 3.4) {
			float angle = atan(offset.y, offset.x);
			// Anchor dash positions to the world so a zooming follow camera cannot
			// change their count and make a stationary destination shimmer.
			float segments = max(8.0, floor(6.283185 * preview_radius / 20.0));
			float dash = fract(angle * segments / 6.283185 + 0.5);
			float mask = smoothstep(0.0, 0.06, dash) * (1.0 - smoothstep(0.57, 0.63, dash));
			zone = mix(zone, vec4(0.34, 0.18, 0.24, 0.96), mask * (1.0 - smoothstep(2.1, 3.1, guide_dist)));
			zone = mix(zone, vec4(1.0, 0.84, 0.48, 1.0), mask * (1.0 - smoothstep(0.7, 1.7, guide_dist)));
		}
	} else if (show_preview && preview_radius == 0.0 && ring_radius > 9.0 * px) {
		// A zero-radius destination has no perimeter. Four strokes mark its center.
		vec2 p = abs(offset) / px;
		float cross = max(max(p.x, p.y) - 8.0, max(2.5 - max(p.x, p.y), min(p.x, p.y) - 1.0));
		zone = mix(zone, vec4(0.34, 0.18, 0.24, 0.95), 1.0 - smoothstep(0.8, 1.9, cross));
		zone = mix(zone, vec4(1.0, 0.84, 0.48, 1.0), 1.0 - smoothstep(-0.4, 0.6, cross));
	}
	COLOR = zone;
}
