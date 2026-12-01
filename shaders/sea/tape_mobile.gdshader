shader_type canvas_item;
render_mode unshaded, blend_mix;

// Grain and scanlines blend over the upscaled 3D picture, below the native HUD.
// This pass needs no screen copy on tile-based graphics hardware.
void fragment() {
	vec2 cell = floor(FRAGCOORD.xy) + floor(TIME * 23.0);
	float noise = fract(52.9829189 * fract(dot(cell, vec2(0.06711056, 0.00583715))));
	float field = fract(FRAGCOORD.y * 0.5);
	float opacity = 0.009 + 0.002 * field;
	COLOR = vec4(vec3(step(0.50, noise)), opacity);
}
