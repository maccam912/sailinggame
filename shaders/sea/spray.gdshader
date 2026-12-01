shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float night=0.;
uniform sampler2D spray_atlas : source_color, filter_linear_mipmap, repeat_disable;
varying vec3 drop_data;

void vertex() {
	drop_data=INSTANCE_CUSTOM.rgb;
	vec2 travel=(VIEW_MATRIX*vec4(MODEL_MATRIX[2].xyz,0.)).xy;
	travel=length(travel)>.08?normalize(travel):vec2(0.,1.);
	vec2 across=vec2(travel.y,-travel.x);
	vec4 center=VIEW_MATRIX*MODEL_MATRIX[3];
	float spread=.70+.80*drop_data.y;
	center.xy+=across*VERTEX.x*length(MODEL_MATRIX[0].xyz)*spread
		+travel*VERTEX.y*length(MODEL_MATRIX[1].xyz)*(.62+.52*drop_data.z);
	POSITION=PROJECTION_MATRIX*center;
}

void fragment() {
	float id=min(3.,floor(drop_data.x*4.));
	vec2 cell=vec2(mod(id,2.),floor(id*.5));
	vec2 uv=UV;
	if(fract(drop_data.x*7.249)>.5)uv.x=1.-uv.x;
	vec4 water=texture(spray_atlas,(uv+cell)*.5);
	// The suspended sheet drains into loose beads near the top of its arc.
	vec4 beads=texture(spray_atlas,(uv+vec2(1.,0.))*.5);
	water=mix(water,beads,smoothstep(.32,.76,drop_data.y));
	float glint=dot(water.rgb,vec3(.26,.60,.14));
	float fade=smoothstep(0.,.065,drop_data.y)*(1.-smoothstep(.59,1.,drop_data.y));
	ALBEDO=mix(vec3(.40,.49,.52),vec3(.93,.96,.94),glint)*mix(1.,.13,night);
	ALPHA=water.a*fade*(.37+.41*glint);
}
