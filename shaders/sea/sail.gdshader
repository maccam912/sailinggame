shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D canvas : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cloth_surface : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 base : source_color = vec3(.88,.86,.75);
uniform float clock=0.;
uniform float luff=.2;
uniform float pressure=.6;
uniform float side=1.;
uniform float reef=0.;
uniform float damage=0.;
void vertex(){
	float belly=sin(UV.x*3.14159)*sin(UV.y*2.8+.15);
	VERTEX.x+=side*(belly*(.11+.37*pressure)+.045*luff*UV.x*sin(UV.y*15.-clock*7.+UV.x*4.));
}
void fragment(){
	vec2 cloth_uv=UV*vec2(2.3,3.8);
	vec3 cloth=mix(base,texture(canvas,cloth_uv).rgb,.50);
	vec3 weave=texture(cloth_surface,cloth_uv).rgb;
	// Recover the filled sail's local frame after the wind has deformed the mesh.
	vec3 dx=dFdx(VERTEX), dy=dFdy(VERTEX);
	vec2 ux=dFdx(UV), uy=dFdy(UV);
	vec3 face=normalize(cross(dx,dy));
	if(dot(face,VIEW)<0.) face=-face;
	float handed=sign(ux.x*uy.y-ux.y*uy.x);
	vec3 warp=(dx*uy.y-dy*ux.y)*handed;
	vec3 weft=(dy*ux.x-dx*uy.x)*handed;
	vec2 fibers=(weave.rg*2.-1.)*.28;
	NORMAL=normalize(face + warp*inversesqrt(max(dot(warp,warp),1e-16))*fibers.x
		+ weft*inversesqrt(max(dot(weft,weft),1e-16))*fibers.y);
	float seam=1.-smoothstep(.0,.025,abs(fract(UV.y*9.0+.085*UV.x)-.5));
	float stitch=(1.-smoothstep(.0,.009,abs(fract(UV.x*4.0)-.5)))*.35;
	cloth*=1.-.15*seam-.12*stitch;
	float edge=smoothstep(.023,.031,UV.x)*(1.-smoothstep(.955,.972,UV.x));
	cloth=mix(cloth*.78,cloth,edge);
	float patch=step(.18,UV.x)*step(UV.x,.48)*step(.36,UV.y)*step(UV.y,.515)*damage;
	cloth=mix(cloth,cloth*vec3(.76,.79,.75),patch);
	ALBEDO=cloth;
	ROUGHNESS=weave.b;
	SPECULAR=.32;
	BACKLIGHT=cloth*.40;
}
