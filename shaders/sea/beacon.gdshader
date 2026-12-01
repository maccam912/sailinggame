shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, blend_add, depth_draw_never;
uniform vec3 tint : source_color = vec3(.718,.851,.812);
void vertex(){
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment(){
	float r=length(UV-.5)*2.;
	float halo=exp(-r*r*7.)*.25;
	float lamp=1.-smoothstep(.04,.17,r);
	ALBEDO=tint*(.81+lamp);
	ALPHA=(halo+lamp)*smoothstep(1.,.7,r);
}
