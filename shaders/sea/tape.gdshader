shader_type canvas_item;
render_mode unshaded;
uniform sampler2D frame : hint_screen_texture, repeat_disable, filter_linear;
void fragment(){
	vec2 p=SCREEN_UV;
	vec2 pixel=SCREEN_PIXEL_SIZE;
	vec3 c=texture(frame,p).rgb;
	vec3 soft=texture(frame,p+vec2(pixel.x*.72,0.)).rgb;
	c=mix(c,soft,.10);
	c.r=mix(c.r,texture(frame,p-vec2(pixel.x*.90,0.)).r,.15);
	float grain=fract(sin(dot(FRAGCOORD.xy+floor(TIME*23.),vec2(12.9898,78.233)))*43758.55)-.5;
	float scan=sin(FRAGCOORD.y*3.14159)*.0017;
	float dist=dot(p-.5,p-.5);
	COLOR=vec4(c*(1.-.064*dist)+grain*.009+scan,1.);
}
