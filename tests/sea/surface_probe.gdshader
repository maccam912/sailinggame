shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/sea/surface.gdshaderinc"
uniform vec2 points[32];
void fragment(){
	vec2 p=points[clamp(int(FRAGCOORD.x),0,31)];
	float h=resolved_surface(p,wave_footprint(p)).x;
	float packed_height=round(clamp((h+8.)/16.,0.,1.)*65535.);
	COLOR=vec4(floor(packed_height/256.)/255.,mod(packed_height,256.)/255.,0.,1.);
}
