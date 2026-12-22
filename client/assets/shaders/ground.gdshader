shader_type spatial;
// The ground, in the colours and style of the Knoflook Idle tileset
// (assets/art/ground/ground_tiles.png), with edges that run smoothly at any angle. Two field
// textures (GroundPaint.field_textures) say how far a spot is from the edge of each kind of ground.
// Every 1/32 m "ground pixel" decides for itself which kind it is, so edges are hard pixels, never
// blurred. A little noise makes them ragged, and grass gets a one-pixel line of dark tufts along
// them, as on the tiles. Thick grass gets a flower, pebble or tuft now and then.
render_mode diffuse_toon, specular_disabled;

uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform sampler2D kind_map : filter_nearest, repeat_disable;
uniform sampler2D field_a : filter_linear, repeat_disable;  // paths, short grass, sand, rock
uniform sampler2D field_b : filter_linear, repeat_disable;  // lake bed, snow
uniform bool sand_over_paths = false;
// How ragged the edges are, in ground pixels.
uniform float ragged = 1.5;
uniform vec2 map_origin;
uniform int map_cells;
uniform float cell_size = 0.5;
uniform float decor_chance = 0.08;
// The two greens of the tufts along the tiles' edges.
uniform vec4 tuft_dark : source_color = vec4(0.141, 0.322, 0.231, 1.0);
uniform vec4 tuft_light : source_color = vec4(0.137, 0.404, 0.306, 1.0);

const int GRASS = 0;
const int SHORT = 1;
const int DIRT = 2;
const int SAND = 3;
const int ROCK = 4;
const int SNOW = 5;
const int BED = 6;
const int DECOR_BLOCK = 7;
const int BLOCK = 68;
const int TILE = 17;

varying vec3 world_position;

int kind_of(ivec2 cell) {
	cell = clamp(cell, ivec2(0), ivec2(map_cells - 1));
	return int(texelFetch(kind_map, cell, 0).r * 255.0 + 0.5);
}

vec3 atlas_pixel(int block, ivec2 at) {
	return texelFetch(atlas, ivec2(block * BLOCK, 0) + at, 0).rgb;  // source_color: already linear
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Which kind of ground this ground pixel is: the topmost kind whose edge it is inside.
int kind_at_pixel(vec2 pixel) {
	vec2 uv = (pixel + 0.5) / (16.0 * float(map_cells));
	vec4 a = textureLod(field_a, uv, 0.0);
	vec4 b = textureLod(field_b, uv, 0.0);
	// Noise in blobs of two pixels plus a little per pixel, as a shift of the edge.
	vec2 wrapped = mod(pixel, 512.0);
	float noise = (hash(floor(wrapped / 2.0)) - 0.5) * 1.4 + (hash(wrapped + 31.0) - 0.5) * 0.6;
	float edge = 0.5 + noise * ragged * 0.0234;  // 0.0234: how much a field changes per ground pixel
	if (b.r > edge) return BED;
	if (a.a > edge) return b.g > edge ? SNOW : ROCK;
	if (sand_over_paths && a.b > edge) return SAND;
	if (a.r > edge) return DIRT;
	if (a.b > edge) return SAND;
	if (a.g > edge) return SHORT;
	return GRASS;
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = (world_position.xz - map_origin) / cell_size;
	vec2 pixel = floor(at * 16.0);
	int kind = kind_at_pixel(pixel);
	vec3 color;
	bool tuft = false;
	if (kind == GRASS || kind == SHORT) {
		// The grass side of an edge gets the line of tufts.
		tuft = kind_at_pixel(pixel + vec2(1.0, 0.0)) > kind || kind_at_pixel(pixel - vec2(1.0, 0.0)) > kind
			|| kind_at_pixel(pixel + vec2(0.0, 1.0)) > kind || kind_at_pixel(pixel - vec2(0.0, 1.0)) > kind;
	}
	if (tuft) {
		color = hash(mod(pixel, 512.0) + 7.0) < 0.5 ? tuft_dark.rgb : tuft_light.rgb;
	} else if (kind == GRASS) {
		ivec2 cell = ivec2(floor(at));
		ivec2 p = ivec2(pixel) - cell * 16;  // pixel inside the square's 16x16 tile
		color = atlas_pixel(GRASS, p);
		if (hash(vec2(cell)) < decor_chance && kind_of(cell) == GRASS && kind_of(cell + ivec2(1, 0)) == GRASS
				&& kind_of(cell - ivec2(1, 0)) == GRASS && kind_of(cell + ivec2(0, 1)) == GRASS
				&& kind_of(cell - ivec2(0, 1)) == GRASS) {
			int pick = int(hash(vec2(cell) + 17.0) * 6.0);  // the first 6 decorations
			color = atlas_pixel(DECOR_BLOCK, ivec2(pick % 3, pick / 3) * TILE + p);
		}
	} else {
		color = atlas_pixel(kind, ivec2(TILE) + ivec2(mod(pixel, 16.0)));  // the patch's middle tile
	}
	ALBEDO = color;
	ROUGHNESS = 0.04;  // toon: a hard edge between lit and shade
}
