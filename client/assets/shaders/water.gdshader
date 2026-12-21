shader_type spatial;
render_mode diffuse_toon, specular_disabled;
// Low-poly water: gentle vertex waves, colour shift and pixel-y sparkle lines.
// No textures and no transparency, so it stays cheap on phones and in browsers.
// rain_amount (0 to 1, set by the game world) adds expanding raindrop rings.

uniform vec3 deep_color : source_color = vec3(0.05, 0.18, 0.24);
uniform vec3 shallow_color : source_color = vec3(0.14, 0.40, 0.42);
uniform vec3 sparkle_color : source_color = vec3(1.0, 0.82, 0.58);
uniform float wave_height = 0.06;
uniform float wave_speed = 0.8;
uniform float rain_amount = 0.0;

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
	// Raindrop rings: one per 0.8 m cell, each starting at its own moment and growing outwards.
	float rings = 0.0;
	if (rain_amount > 0.01) {
		vec2 cell = floor(v_world.xz / 0.8);
		vec2 local = fract(v_world.xz / 0.8) - 0.5;
		float seed = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
		vec2 offset = vec2(fract(seed * 7.13), fract(seed * 3.71)) * 0.5 - 0.25;
		float age = fract(TIME * 0.9 + seed);
		float radius = age * 0.4;
		float ring = 1.0 - smoothstep(0.0, 0.03, abs(length(local - offset) - radius));
		rings = ring * (1.0 - age) * step(seed, rain_amount);
	}
	ALBEDO = mix(color, sparkle_color, sparkle * 0.5 * (1.0 - rain_amount * 0.7) + rim * 0.15);
	ALBEDO = mix(ALBEDO, vec3(0.75, 0.85, 0.9), rings * 0.6);
	ROUGHNESS = 0.04;  // toon: a hard edge between lit and shade
	SPECULAR = 0.0;
}
