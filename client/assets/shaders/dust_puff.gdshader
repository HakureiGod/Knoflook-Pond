shader_type spatial;
// The little white cloud of a dash or a landing (DustPuff): one flat colour that dissolves in a
// pixel pattern instead of turning see-through, to fit the flat pixel look.
render_mode diffuse_toon, specular_disabled, shadows_disabled, depth_draw_always;

uniform vec4 color : source_color = vec4(0.97, 0.975, 0.96, 1.0);
// 1 = solid, 0 = gone.
uniform float solid = 1.0;

const float PATTERN[16] = { 0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0 };

void fragment() {
	ivec2 pixel = ivec2(FRAGCOORD.xy) % 4;
	if ((PATTERN[pixel.y * 4 + pixel.x] + 0.5) / 16.0 > solid) discard;
	ALBEDO = color.rgb;
	ROUGHNESS = 0.04;
	ALPHA = 1.0;  // drawn with the see-through things, so after the outlines: a cloud has none
}
