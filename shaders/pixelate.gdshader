shader_type canvas_item;
// Turns the 3D view into chunky pixel art: big pixels, soft colour steps and inked edges.

uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform float block = 3.0;  // screen pixels per art pixel
uniform vec3 ink : source_color = vec3(0.36, 0.17, 0.42);

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec2 cell = floor(FRAGCOORD.xy / block);
	vec2 step_uv = SCREEN_PIXEL_SIZE * block;
	vec2 uv = (cell + 0.5) * step_uv;
	vec3 colour = textureLod(screen, uv, 0.0).rgb;

	vec2 reach = SCREEN_PIXEL_SIZE * max(block, 2.0);

	// Ink the darker side of any sharp change, like a drawn outline.
	float here = luma(colour);
	float edge = 0.0;
	edge = max(edge, luma(textureLod(screen, uv + vec2(reach.x, 0.0), 0.0).rgb) - here);
	edge = max(edge, luma(textureLod(screen, uv - vec2(reach.x, 0.0), 0.0).rgb) - here);
	edge = max(edge, luma(textureLod(screen, uv + vec2(0.0, reach.y), 0.0).rgb) - here);
	edge = max(edge, luma(textureLod(screen, uv - vec2(0.0, reach.y), 0.0).rgb) - here);

	// Limited palette with a checkerboard dither between steps.
	float dither = (mod(cell.x + cell.y, 2.0) - 0.5) / 48.0;
	colour = floor((colour + dither) * 24.0 + 0.5) / 24.0;
	colour = mix(colour, ink, step(0.11, edge) * 0.65);
	COLOR = vec4(colour, 1.0);
}
