shader_type canvas_item;
// Turns the 3D view into chunky pixel art: big pixels in a fixed palette, dithered
// between neighbouring colours, with sharp changes inked. outline.gdshader has already
// drawn round the shapes by the time this runs.

uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform sampler2D palette : filter_nearest;  // the colours in a row
uniform sampler2D palette_lut : filter_nearest;  // made with it, by tools/make_palette.py
uniform float block = 2.0;  // screen pixels per art pixel
uniform float outline : hint_range(0.0, 1.0) = 0.5;  // how dark the inked edges are
uniform float edge_at : hint_range(0.0, 1.0) = 0.16;  // how sharp a change gets inked
uniform vec3 ink : source_color = vec3(0.36, 0.17, 0.42);  // tints the colour underneath

const float LEVELS = 32.0;  // as in tools/make_palette.py

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

// The 4 x 4 ordered dither pattern, as thresholds between 0 and 1.
float bayer(vec2 cell) {
	ivec2 p = ivec2(mod(cell, 4.0));
	const mat4 pattern = mat4(
		vec4(0.0, 8.0, 2.0, 10.0), vec4(12.0, 4.0, 14.0, 6.0),
		vec4(3.0, 11.0, 1.0, 9.0), vec4(15.0, 7.0, 13.0, 5.0));
	return (pattern[p.x][p.y] + 0.5) / 16.0;
}

vec3 to_palette(vec3 colour, vec2 cell) {
	ivec3 c = ivec3(clamp(colour, 0.0, 1.0) * (LEVELS - 1.0) + 0.5);
	vec3 found = texelFetch(palette_lut, ivec2(c.b * int(LEVELS) + c.r, c.g), 0).rgb;
	float index = bayer(cell) < found.b ? found.g : found.r;
	return texelFetch(palette, ivec2(int(index * 255.0 + 0.5), 0), 0).rgb;
}

void fragment() {
	vec2 cell = floor(FRAGCOORD.xy / block);
	vec2 step_uv = SCREEN_PIXEL_SIZE * block;
	vec2 uv = (cell + 0.5) * step_uv;
	vec3 colour = textureLod(screen, uv, 0.0).rgb;

	// Ink the darker side of any sharp change in brightness: eyes, stones, windows.
	float here = luma(colour);
	float edge = 0.0;
	edge = max(edge, luma(textureLod(screen, uv + vec2(step_uv.x, 0.0), 0.0).rgb) - here);
	edge = max(edge, luma(textureLod(screen, uv - vec2(step_uv.x, 0.0), 0.0).rgb) - here);
	edge = max(edge, luma(textureLod(screen, uv + vec2(0.0, step_uv.y), 0.0).rgb) - here);
	edge = max(edge, luma(textureLod(screen, uv - vec2(0.0, step_uv.y), 0.0).rgb) - here);
	colour *= mix(vec3(1.0), ink, step(edge_at, edge) * outline);

	COLOR = vec4(to_palette(colour, cell), 1.0);
}
