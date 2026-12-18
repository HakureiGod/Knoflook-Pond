shader_type spatial;
// Milestone 0 test water: gentle vertex waves, colour shift and pixel-y sparkle lines.
// No textures and no transparency, so it stays cheap on phones and in browsers.

uniform vec3 deep_color : source_color = vec3(0.05, 0.18, 0.24);
uniform vec3 shallow_color : source_color = vec3(0.14, 0.40, 0.42);
uniform vec3 sparkle_color : source_color = vec3(1.0, 0.82, 0.58);
uniform float wave_height = 0.06;
uniform float wave_speed = 0.8;

varying float v_wave;
varying vec3 v_world;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = sin(world.x * 0.9 + TIME * wave_speed) * cos(world.z * 0.7 + TIME * wave_speed * 0.8);
	VERTEX.y += wave * wave_height;
	v_wave = wave;
	v_world = world;
}

void fragment() {
	float ripple = sin(v_world.x * 3.1 + TIME * 1.3) * sin(v_world.z * 2.7 - TIME * 1.1);
	float sparkle = step(0.93, ripple);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0);
	vec3 color = mix(deep_color, shallow_color, 0.5 + 0.5 * v_wave);
	ALBEDO = mix(color, sparkle_color, sparkle * 0.5 + rim * 0.15);
	ROUGHNESS = 0.3;
	SPECULAR = 0.6;
}
