shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/sea/surface.gdshaderinc"
#include "res://shaders/sea/hull_reflection.gdshaderinc"
uniform vec2 points[32];
void fragment(){
	vec2 p=points[clamp(int(FRAGCOORD.x),0,31)];
	float h=resolved_surface(p,wave_footprint(p)).x;
	if (FRAGCOORD.y >= 1.) h=clear_deck(p, 1.7);
	float packed_height=round(clamp((h+8.)/16.,0.,1.)*65535.);
	COLOR=vec4(floor(packed_height/256.)/255.,mod(packed_height,256.)/255.,0.,1.);
}
