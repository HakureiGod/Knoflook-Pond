shader_type spatial;
// The 1-pixel outlines, drawn over the low-resolution picture (so one outline pixel is one game
// pixel). Where the depth jumps to something further away (an object's edge) the pixel becomes a
// darker shade of its own colour; where the surface bends sharply (the edge of a plank or a
// bench) a lighter darkening. Only depth is used, so it works in the Compatibility renderer (web,
// phones): the bends are found from how the depth changes between neighbouring pixels.
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
// How dark outlines are (the pixel's own colour times this).
uniform float edge_shade = 0.5;
uniform float crease_shade = 0.72;
// An edge: a neighbour at least this share further away.
uniform float edge_threshold = 0.06;
// A bend: the depth changes by this share more on one side than the other.
uniform float crease_threshold = 0.012;
// Colour strength of the final picture (1 = as rendered); a little below 1 keeps the flat colours soft.
uniform float saturation = 0.82;
// Beyond this distance (m) no bends are drawn (they would only flicker), edges still are.
uniform float crease_distance = 30.0;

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

// The screen picture is already in screen colours (sRGB); turn it back into the light values
// the renderer works in, or it would be brightened twice.
vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	// A quad covering the whole screen, whatever the camera does.
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec2 uv = SCREEN_UV;
	vec3 color = to_linear(texture(screen_tex, uv).rgb);
	float c = linear_depth(uv, INV_PROJECTION_MATRIX);
	float l = linear_depth(uv - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float r = linear_depth(uv + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float d = linear_depth(uv - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float u = linear_depth(uv + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float shade = 1.0;
	// Edge: this pixel is in front of a neighbour (so the outline sits on the nearer object).
	float furthest = max(max(l, r), max(d, u));
	if (furthest - c > c * edge_threshold) {
		shade = edge_shade;
	} else if (c < crease_distance) {
		// Bend: the depth's change differs left and right (or up and down).
		float bend = max(abs(l + r - 2.0 * c), abs(d + u - 2.0 * c));
		if (bend > c * crease_threshold) {
			shade = crease_shade;
		}
	}
	float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = mix(vec3(luma), color, saturation) * shade;
}
