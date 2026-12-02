shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, blend_add, depth_draw_never;
uniform vec3 tint : source_color = vec3(.718,.851,.812);
void vertex(){
	vec4 eye = VIEW_MATRIX * MODEL_MATRIX[3];
	vec4 clip = PROJECTION_MATRIX * eye;
	// Preserve a small optical bloom when the lamp itself becomes subpixel.
	vec2 projection = abs(vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]));
	vec2 clip_scale = max(projection, 16.0 * clip.w / VIEWPORT_SIZE);
	clip.xy += VERTEX.xy * clip_scale;
	POSITION = clip;
}
void fragment(){
	float r=length(UV-.5)*2.;
	float halo=exp(-r*r*7.)*.25;
	float lamp=1.-smoothstep(.04,.17,r);
	ALBEDO=tint*(.81+lamp);
	ALPHA=(halo+lamp)*(1.-smoothstep(.7,1.,r));
}
