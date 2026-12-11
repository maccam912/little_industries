shader_type canvas_item;
// The valley floor, drawn in tile space from three small data maps.
// TEXTURE (64 x 64): r worn paths, g building yards, b construction dirt.
// terrain_map (64 x 64): r rock, g forest floor, b ballast, a platform.
// water_map (256 x 256): r is 0.5 at the river's edge, rising inward.

uniform sampler2D terrain_map : filter_linear, repeat_disable;
uniform sampler2D water_map : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float grid = 0.0;
uniform float map_size = 64.0;
uniform float regional_chapter = 1.0;
uniform vec2 market_location = vec2(37.5, 18.5);
uniform vec2 siding_location = vec2(56.5, 35.4);

const vec3 GRASS_LIGHT = vec3(0.620, 0.690, 0.478);
const vec3 GRASS_DARK = vec3(0.490, 0.580, 0.380);
const vec3 FOREST_FLOOR = vec3(0.400, 0.490, 0.340);
const vec3 ROCK = vec3(0.560, 0.570, 0.545);
const vec3 YARD = vec3(0.660, 0.565, 0.420);
const vec3 DIRT = vec3(0.700, 0.610, 0.460);
const vec3 GRAVEL = vec3(0.520, 0.500, 0.465);
const vec3 SAND = vec3(0.760, 0.700, 0.560);
const vec3 WATER_SHALLOW = vec3(0.420, 0.600, 0.630);
const vec3 WATER_DEEP = vec3(0.275, 0.430, 0.490);
const vec3 FOAM = vec3(0.880, 0.920, 0.880);
const vec3 INK = vec3(0.094, 0.169, 0.169);

float noise(vec2 p) {
	return texture(noise_tex, p).r;
}

void fragment() {
	vec2 t = UV * map_size;
	vec4 dyn = texture(TEXTURE, UV);
	vec4 ter = texture(terrain_map, UV);
	float w = texture(water_map, UV).r;
	float n1 = noise(t * 0.035);
	float n2 = noise(t * 0.19 + vec2(0.37, 0.11));
	float n3 = noise(t * 0.83 + vec2(0.71, 0.53));

	vec3 col = mix(GRASS_DARK, GRASS_LIGHT, smoothstep(0.3, 0.72, n1));
	col *= 0.93 + 0.13 * n2;
	col = mix(col, col * vec3(1.06, 1.08, 1.0), step(0.74, n3) * 0.6);
	col = mix(col, FOREST_FLOOR * (0.92 + 0.14 * n3), clamp(ter.g * 1.1, 0.0, 1.0) * 0.8);

	// Weathered red earth at the ore siding, and open straw-green meadows around the market.
	float hill = 1.0 - smoothstep(4.0, 13.5, length((t - siding_location) * vec2(0.78, 0.85)));
	float meadow = 1.0 - smoothstep(2.0, 12.0, length((t - market_location) * vec2(0.88, 1.12)));
	col = mix(col, vec3(0.625, 0.532, 0.402) * (0.9 + 0.18*n2),
		hill * step(1.5, regional_chapter) * (0.40 + 0.18*n1));
	col = mix(col, vec3(0.698, 0.715, 0.452) * (0.90 + 0.12*n2),
		meadow * step(2.5, regional_chapter) * (0.30 + 0.28*n1));

	float rock = smoothstep(0.38, 0.62, ter.r + (n2 - 0.5) * 0.35);
	col = mix(col, ROCK * (0.86 + 0.24 * n3), rock);

	float yard = smoothstep(0.28, 0.62, dyn.g + (n2 - 0.5) * 0.3);
	col = mix(col, YARD * (0.92 + 0.14 * n3), yard * 0.92);
	float site = smoothstep(0.3, 0.7, dyn.b + (n2 - 0.5) * 0.3);
	col = mix(col, DIRT * (0.9 + 0.16 * n3), site * 0.9);

	float ballast = smoothstep(0.42, 0.58, ter.b + (n3 - 0.5) * 0.12);
	col = mix(col, GRAVEL * (0.84 + 0.3 * n3), ballast);
	col = mix(col, YARD * 0.9, smoothstep(0.45, 0.55, ter.a) * 0.6);

	float wear = smoothstep(0.06, 0.55, dyn.r + (n2 - 0.5) * 0.16);
	col = mix(col, DIRT * (0.94 + 0.1 * n3), wear * 0.88);

	// The river: a sandy bank, a wet edge with foam, then deepening water.
	float edge = w + (n2 - 0.5) * 0.05;
	col = mix(col, SAND * (0.94 + 0.1 * n3), smoothstep(0.34, 0.46, edge));
	float wet = smoothstep(0.485, 0.515, edge);
	float depth = smoothstep(0.52, 0.92, w);
	float flow = TIME * 0.06;
	float ripple = noise(t * vec2(0.42, 0.16) + vec2(0.0, -flow)) * 0.6 + noise(t * vec2(0.9, 0.35) + vec2(0.31, -flow * 1.7)) * 0.4;
	vec3 water = mix(WATER_SHALLOW, WATER_DEEP, depth);
	water = mix(water, water * 1.18, smoothstep(0.6, 0.74, ripple) * (1.0 - depth * 0.4));
	water = mix(water, water * 0.9, smoothstep(0.45, 0.3, ripple) * 0.5);
	float foam = 1.0 - smoothstep(0.0, 0.035, abs(edge - 0.535 - (ripple - 0.5) * 0.04));
	water = mix(water, FOAM, foam * 0.55);
	col = mix(col, water, wet);

	if (grid > 0.0) {
		vec2 g = abs(fract(t) - 0.5);
		float line = smoothstep(0.46, 0.5, max(g.x, g.y));
		col = mix(col, INK, line * grid * 0.28 * (1.0 - wet));
	}

	float border = min(min(t.x, t.y), min(map_size - t.x, map_size - t.y));
	col *= mix(0.78, 1.0, smoothstep(0.0, 3.5, border));
	COLOR = vec4(col, 1.0);
}
