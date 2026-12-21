shader_type spatial;
// The ground, drawn with the Knoflook Idle tileset (assets/art/ground/ground_tiles.png). A map
// texture holds each square's ground kind (GroundPaint.Kind); each square is one 16-pixel tile,
// split into quarters that pick an edge, corner or middle piece from the neighbours, as in
// Knoflook Idle's groundTile(). Thick grass gets a flower, pebble or tuft now and then.
render_mode diffuse_toon, specular_disabled;

uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform sampler2D kind_map : filter_nearest, repeat_disable;
uniform vec2 map_origin;
uniform int map_cells;
uniform float cell_size = 0.5;
uniform float decor_chance = 0.08;

const int GRASS = 0;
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

// Ground that joins up without an edge between them (sand runs on under the water; rock into snow).
bool joins(int a, int b) {
	if (a == b) return true;
	if ((a == SAND && b == BED) || (a == BED && b == SAND)) return true;
	if ((a == ROCK && b == SNOW) || (a == SNOW && b == ROCK)) return true;
	return false;
}

vec3 atlas_pixel(int block, ivec2 at) {
	return texelFetch(atlas, ivec2(block * BLOCK, 0) + at, 0).rgb;  // source_color: already linear
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = (world_position.xz - map_origin) / cell_size;
	ivec2 cell = ivec2(floor(at));
	ivec2 p = ivec2(floor(fract(at) * 16.0));  // pixel inside the square's 16x16 tile
	int kind = kind_of(cell);
	vec3 color;
	if (kind == GRASS) {
		color = atlas_pixel(GRASS, p);
		float roll = hash(vec2(cell));
		if (roll < decor_chance) {
			int pick = int(hash(vec2(cell) + 17.0) * 6.0);  // the first 6 decorations
			color = atlas_pixel(DECOR_BLOCK, ivec2(pick % 3, pick / 3) * TILE + p);
		}
	} else {
		int dx = p.x >= 8 ? 1 : 0;
		int dy = p.y >= 8 ? 1 : 0;
		int sx = dx == 1 ? 1 : -1;
		int sy = dy == 1 ? 1 : -1;
		bool side = joins(kind, kind_of(cell + ivec2(sx, 0)));
		bool updown = joins(kind, kind_of(cell + ivec2(0, sy)));
		ivec2 piece;
		if (side && updown && !joins(kind, kind_of(cell + ivec2(sx, sy)))) {
			int corner = dx == 0 ? (dy == 0 ? 0 : 3) : (dy == 0 ? 1 : 2);  // TL, TR, BR, BL
			piece = ivec2(corner * TILE, 3 * TILE);
		} else {
			int tx = side ? 1 : dx * 2;
			int ty = updown ? 1 : dy * 2;
			piece = ivec2(tx * TILE, ty * TILE);
		}
		color = atlas_pixel(kind, piece + p);
	}
	ALBEDO = color;
	ROUGHNESS = 0.04;  // toon: a hard edge between lit and shade
}
