shader_type sky;
uniform vec3 zenith : source_color = vec3(.32,.53,.70);
uniform vec3 horizon : source_color = vec3(.78,.82,.79);
uniform vec3 cloud_light : source_color = vec3(.89,.88,.81);
uniform vec3 cloud_shadow : source_color = vec3(.51,.58,.62);
uniform vec3 sun_color : source_color = vec3(.99,.88,.65);
uniform vec3 sun_dir=vec3(-.4,.47,-.78);
uniform float sun_radius=.004653;
uniform float cloudiness=.36;
uniform float clock=0.;
uniform float night=0.;
uniform float sky_ring=0.;
uniform vec3 nav_stars[24];

float hash(vec2 p){
	p=fract(p*vec2(.1031,.1030));
	p+=dot(p,p.yx+33.33);
	return fract((p.x+p.y)*p.x);
}
float noise(vec2 p){
	vec2 i=floor(p), f=fract(p);
	vec2 u=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0)),u.x),mix(hash(i+vec2(0.,1)),hash(i+vec2(1.)),u.x),u.y);
}
float fbm(vec2 p){
	float n=.5*noise(p);
	p = mat2(vec2(1.61,1.22),vec2(-1.22,1.61))*p+7.37;
	n+=.26*noise(p);
	p = mat2(vec2(1.61,1.22),vec2(-1.22,1.61))*p+7.37;
	n+=.135*noise(p);
	n+=.07*noise(p*2.08+2.1);
	return n+.035*noise(p*4.15+4.2);
}
void sky(){
	vec3 d=normalize(EYEDIR);
	float y=max(d.y,0.);
	float a=clamp(pow(y,.49),0.,1.);
	float sunglow=max(dot(d,sun_dir),0.);
	vec3 color=mix(horizon,zenith,a);
	color+=sun_color*pow(sunglow,14.)*.11*(1.-night);
	vec2 cloud_uv=d.xz/(y+.115)*1.30+vec2(clock*.0019,clock*.0007);
	float coarse=fbm(cloud_uv+vec2(15.2,11.));
	float detail=fbm(cloud_uv*3.25+coarse*1.1);
	float cloud=coarse*.83+detail*.17;
	float threshold=mix(.64,.325,cloudiness);
	float cover=smoothstep(threshold,threshold+.13,cloud);
	float hole=smoothstep(.80,.99,d.y)*sky_ring;
	cover*=1.-hole;
	float shadow=smoothstep(threshold-.07,threshold+.21,cloud+.09*(fbm(cloud_uv+.14*sun_dir.xz)-.43));
	vec3 clouds=mix(cloud_light,cloud_shadow,shadow);
	clouds+=sun_color*pow(sunglow,11.)*.14*(1.-shadow);
	color=mix(color,clouds,cover*smoothstep(-.02,.095,y));
	float solar_distance=length(d-sun_dir);
	float edge=clamp(fwidth(solar_distance)*.55,.00018,.0020);
	float sun_visible=(1.-.92*cover)*(1.-night);
	float disc=(1.-smoothstep(sun_radius-edge,sun_radius+edge,solar_distance))*sun_visible;
	float glare=exp(-solar_distance/.013)*.32*sun_visible;
	color+=sun_color*(disc*2.2+glare+pow(sunglow,80.)*.18*(1.-night));
	vec2 star_uv=vec2(atan(d.x,d.z),asin(clamp(d.y,-1.,1.)))*740.;
	float stars=step(.994,hash(floor(star_uv)))*(1.-smoothstep(.05,.42,length(fract(star_uv)-.5)));
	float navigators=0.;
	if(max(night,hole)>.03 && y>.01 && cover<.999){
		for(int i=0;i<24;i++){
			float proximity=dot(d,nav_stars[i]);
			navigators=max(navigators,smoothstep(.999990,.9999992,proximity)*(1.13-float(i)*.012));
		}
	}
	stars=max(stars*.55,navigators);
	color+=vec3(.8,.86,.88)*stars*max(night,hole)*smoothstep(.035,.21,y)*(1.-cover);
	// Polished metal and the ocean reflect a dark sea below the horizon.
	if (AT_CUBEMAP_PASS && d.y<0.) {
		float grazing=exp(d.y*24.);
		color=mix(mix(vec3(.027,.033,.038),vec3(.010,.013,.017),night),horizon*.58,grazing);
	}
	COLOR=color;
}
