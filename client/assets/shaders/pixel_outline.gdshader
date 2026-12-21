shader_type spatial;
// The 1-pixel outlines, drawn over the low-resolution picture (so one outline pixel is one game
// pixel). Every outline is one solid pixel in one tone: a darker shade of the pixel's own colour.
// - Edges: where the depth jumps to something further away (an object against what's behind it),
//   the pixel on the nearer object is outlined.
// - Bends: where the surface folds sharply (the edge of a plank, a box's corner), only the one
//   pixel where the fold is sharpest is outlined, so the line never doubles up.
// Only depth is used, so it works in the Compatibility renderer (web, phones).
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
// How dark outlines are (the pixel's own colour times this).
uniform float outline_shade = 0.5;
// An edge: a neighbour at least this share further away.
uniform float edge_threshold = 0.06;
// A bend: the depth's change differs by this share between the two sides.
uniform float crease_threshold = 0.012;
// Beyond this distance (m) no bends are drawn (they would only flicker), edges still are.
uniform float crease_distance = 30.0;
// Colour strength of the final picture (1 = as rendered).
uniform float saturation = 1.0;

float linear_depth(vec2 uv, mat4 inv_projection) {
	float depth = texture(depth_tex, uv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv * 2.0 - 1.0, depth * 2.0 - 1.0);
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, depth);
#endif
	vec4 view = inv_projection * vec4(ndc, 1.0);
	return -view.z / view.w;
}

void vertex() {
	// A quad covering the whole screen, whatever the camera does.
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec2 uv = SCREEN_UV;
	mat4 ip = INV_PROJECTION_MATRIX;
	vec3 color = texture(screen_tex, uv).rgb;
	float c = linear_depth(uv, ip);
	float l = linear_depth(uv - vec2(px.x, 0.0), ip);
	float r = linear_depth(uv + vec2(px.x, 0.0), ip);
	float d = linear_depth(uv - vec2(0.0, px.y), ip);
	float u = linear_depth(uv + vec2(0.0, px.y), ip);
	bool outline = false;
	// Edge: this pixel is in front of a neighbour.
	float furthest = max(max(l, r), max(d, u));
	if (furthest - c > c * edge_threshold) {
		outline = true;
	} else if (c < crease_distance) {
		// Bend, across (left/right) and along (up/down): outlined only where it is sharpest, so
		// a fold between two pixels marks just one of them.
		float l2 = linear_depth(uv - vec2(2.0 * px.x, 0.0), ip);
		float r2 = linear_depth(uv + vec2(2.0 * px.x, 0.0), ip);
		float d2 = linear_depth(uv - vec2(0.0, 2.0 * px.y), ip);
		float u2 = linear_depth(uv + vec2(0.0, 2.0 * px.y), ip);
		float bend_x = abs(l + r - 2.0 * c);
		float bend_y = abs(d + u - 2.0 * c);
		float limit = c * crease_threshold;
		// Ties go to the left / lower pixel (> on one side, >= on the other).
		bool sharpest_x = bend_x > limit && bend_x >= abs(l2 + c - 2.0 * l) && bend_x > abs(c + r2 - 2.0 * r);
		bool sharpest_y = bend_y > limit && bend_y >= abs(d2 + c - 2.0 * d) && bend_y > abs(c + u2 - 2.0 * u);
		outline = sharpest_x || sharpest_y;
	}
	float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
	color = mix(vec3(luma), color, saturation);
	ALBEDO = outline ? color * outline_shade : color;
}
