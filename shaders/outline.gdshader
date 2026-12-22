shader_type spatial;
// Draws round every shape by looking for steps in depth, so things of the same colour
// still stand apart. It covers the whole view and darkens what is already there, so an
// outline takes the tint of the colour underneath. It is separate from pixelate.gdshader
// because 2D shaders can't read depth.
render_mode unshaded, blend_mul, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform float block = 2.0;  // screen pixels per art pixel, the same as in pixelate.gdshader
uniform float strength : hint_range(0.0, 1.0) = 0.7;
uniform float step_at = 0.16;  // how deep a step gets an outline, in tiles
uniform vec3 ink : source_color = vec3(0.36, 0.17, 0.42);

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);  // a 1 x 1 quad fills the view
}

float distance_at(vec2 uv, mat4 inv_projection) {
	float raw = textureLod(depth, uv, 0.0).r;
	vec4 view = inv_projection * vec4(uv * 2.0 - 1.0, raw * 2.0 - 1.0, 1.0);
	return -view.z / view.w;
}

void fragment() {
	vec2 cell = floor(SCREEN_UV * VIEWPORT_SIZE / block);
	vec2 step_uv = block / VIEWPORT_SIZE;
	vec2 uv = (cell + 0.5) * step_uv;
	float twice = 2.0 * distance_at(uv, INV_PROJECTION_MATRIX);
	// Flat ground slopes evenly away, so both sides cancel out. Only a real step is left.
	float across = twice - distance_at(uv + vec2(step_uv.x, 0.0), INV_PROJECTION_MATRIX)
		- distance_at(uv - vec2(step_uv.x, 0.0), INV_PROJECTION_MATRIX);
	float down = twice - distance_at(uv + vec2(0.0, step_uv.y), INV_PROJECTION_MATRIX)
		- distance_at(uv - vec2(0.0, step_uv.y), INV_PROJECTION_MATRIX);
	ALBEDO = mix(vec3(1.0), ink, step(step_at, max(across, down)) * strength);
}
