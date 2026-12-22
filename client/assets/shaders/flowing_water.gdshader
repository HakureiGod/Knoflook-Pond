shader_type spatial;
render_mode diffuse_toon, specular_disabled;
// Running water: streaks that slide along the stream in crisp blocks. UV.x goes across (in metres),
// UV.y along the way down (in metres); COLOR.r is how steep it is: 0 a calm stream, 1 a waterfall.

uniform vec3 deep_color : source_color = vec3(0.06, 0.21, 0.28);
uniform vec3 shallow_color : source_color = vec3(0.12, 0.35, 0.40);
uniform vec3 fall_color : source_color = vec3(0.52, 0.72, 0.78);
uniform vec3 foam_color : source_color = vec3(0.92, 0.96, 0.98);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float steep = COLOR.r;
	float across = floor(UV.x * mix(5.0, 9.0, step(0.35, steep)));
	float pace = mix(1.4, 5.0, step(0.35, steep)) * (0.8 + 0.4 * hash(vec2(across, 3.0)));
	float along = floor((UV.y - TIME * pace) * mix(1.3, 2.2, step(0.35, steep)) + hash(vec2(across, 7.0)) * 9.0);
	float streak = hash(vec2(across, along));
	vec3 calm = mix(deep_color, shallow_color, step(0.7, streak));
	vec2 fleck = floor(vec2(UV.x * 9.0, (UV.y - TIME * pace) * 4.0));
	calm = mix(calm, foam_color, step(0.97, hash(fleck)));
	vec3 fall = mix(fall_color, foam_color, step(0.5, streak));
	fall = mix(fall, shallow_color, step(0.9, hash(vec2(along, across))) * 0.6);
	ALBEDO = mix(calm, fall, step(0.35, steep));
	ROUGHNESS = 0.04;
	SPECULAR = 0.0;
}
