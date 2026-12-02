shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx, diffuse_burley;
#include "res://shaders/sea/surface.gdshaderinc"
#include "res://shaders/sea/hull_reflection.gdshaderinc"

uniform sampler2D ripple_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 deep_color : source_color=vec3(.026,.049,.070);
uniform vec3 sky_horizon : source_color=vec3(.70,.74,.75);
uniform vec3 sunlight : source_color=vec3(.98,.89,.74);
uniform vec3 sun_dir=vec3(-.4,.47,-.78);
uniform float wind_strength=1.;
uniform float night=0.;
uniform vec2 bow=vec2(0.,-1.);
uniform float speed=0.;
uniform float cloudiness=.36;
uniform float fog_distance=1400.;
uniform vec4 wake_points[30]; // relative x/z, distance travelled since, remaining strength
uniform vec4 wake_bounds;
uniform int wake_count=0;
uniform vec4 impact_patches[8]; // centre relative to floating origin, age in seconds, entry strength
uniform vec2 impact_axes[8];    // outward direction at the time of entry
uniform int impact_count=0;

varying vec3 sea_pos;
varying vec2 large_slope;
varying float crest_light;
varying float lee;
varying float hull_deflection;

vec4 stern_wake(vec2 point) {
	if (wake_count < 2 || any(lessThan(point, wake_bounds.xy)) || any(greaterThan(point, wake_bounds.zw))) return vec4(0.);
	float best = 1e6;
	float travelled = 0.;
	float strength = 0.;
	float across = 0.;
	vec2 crest_normal = vec2(0.);
	for (int i = 1; i < 30; i++) {
		if (i >= wake_count) break;
		vec4 a = wake_points[i - 1];
		vec4 b = wake_points[i];
		vec2 section = b.xy - a.xy;
		float length_sq = dot(section, section);
		if (length_sq < .018) continue;
		float u = dot(point - a.xy, section) / length_sq;
		float t = clamp(u, 0., 1.);
		vec2 from_track = point - mix(a.xy, b.xy, t);
		float d = dot(from_track, from_track);
		if (d < best) {
			best = d;
			vec2 aft = section * inversesqrt(length_sq);
			vec2 side = vec2(-aft.y, aft.x);
			across = dot(from_track, side);
			travelled = mix(a.z, b.z, t);
			strength = mix(a.w, b.w, t);
			if (i == 1) strength *= smoothstep(-.55, .12, u * sqrt(length_sq));
			if (i == wake_count - 1) strength *= 1. - smoothstep(.78, 1.1, u);
			crest_normal = side * sign(across) - aft * .34;
		}
	}
	float lean = sign(across) * 1.1;
	float drift = (.07 * sin(travelled * 1.7 + lean + clock * .82) + .085 * sin(travelled * .57 - lean)) * smoothstep(.1, 2.7, travelled);
	float arm = abs(across) - (.51 + travelled * .34) + drift;
	float width = 1.06 + travelled * .036;
	float packets = .68 + .32 * sin(travelled * .92 + lean + clock * .46);
	float envelope = (1. - smoothstep(.43, width, abs(arm + .30))) * strength * packets;
	float phase = arm * 4.4;
	float trough_width = .67 + travelled * .033;
	float trough = (1. - smoothstep(.04, trough_width, abs(across))) * strength;
	float height = cos(phase) * .155 * envelope - trough * .087;
	vec2 slope = crest_normal * (-sin(phase) * .682 * envelope);
	float t = clamp((abs(across) - .04) / (trough_width - .04), 0., 1.);
	slope += normalize(crest_normal + vec2(.0001)) * (.522 * t * (1. - t) * strength / (trough_width - .04));
	float crest = smoothstep(.65, 1., cos(phase)) * envelope * smoothstep(-1.4, -.14, arm);
	return vec4(height, slope, crest + trough * .23);
}

void vertex() {
	vec2 xy=VERTEX.xz;
	float spacing=wave_footprint(xy);
	vec3 ocean=resolved_surface(xy,spacing);
	float surface=ocean.x+stern_wake(xy).x;
	VERTEX.y=clear_deck(xy,surface);
	hull_deflection=surface-VERTEX.y;
	sea_pos=VERTEX;
	large_slope=ocean.yz;
	// A crest intercepts skylight well before a trough sees the low sun.
	vec2 sunwards=normalize(sun_dir.xz+vec2(.0001));
	float near_h=resolved_surface(xy+sunwards*3.7,spacing).x;
	float far_h=resolved_surface(xy+sunwards*9.,spacing).x;
	float horizon_slope=max((near_h-ocean.x)/3.7,(far_h-ocean.x)/9.);
	lee=smoothstep(-.12,.38,horizon_slope);
	float surface_crest=sqrt(dot(wave_amplitude,wave_amplitude));
	crest_light=smoothstep(-.45,.95,ocean.x/max(.03,surface_crest));
}

void fragment() {
	vec2 local=sea_pos.xz;
	float range_m=length(local);
	vec2 xy=local+boat_offset;
	float flatr=mix(1.,.035+.965*smoothstep(42.,66.,range_m),flat_ring);
	float wind=clamp(wind_strength*.78,.015,1.8)*flatr;
	// Long bends and shorter gusts move continuously through ocean coordinates.
	// Different bearings and wavelengths keep neighboring gusts out of phase.
	vec4 bends=sin(xy.x*vec4(.174,-.133,.237,.089)+xy.y*vec4(.068,.207,-.119,.161)
		+clock*vec4(-.071,.056,-.102,.065)+vec4(1.7,3.1,.61,4.8));
	vec4 gusts=sin(xy.x*vec4(.51,.371,-.463,.28)+xy.y*vec4(-.301,.459,.293,.529)
		+clock*vec4(-.23,.183,-.167,.216)+bends.wxyz*1.87);
	const vec2 ua=vec2(.74,.673);
	const vec2 va=vec2(-.673,.74);
	const vec2 ub=vec2(.962,.273);
	const vec2 vb=vec2(-.273,.962);
	vec2 flow_a=vec2(dot(xy,ua),dot(xy,va))*.077+clock*vec2(-.006,.012);
	vec2 flow_b=vec2(dot(xy,ub),dot(xy,vb))*vec2(.114,.097)+clock*vec2(-.011,.014)+vec2(.417,.853);
	flow_a+=.147*bends.xy+.083*bends.zw+.032*gusts.xy;
	flow_b+=.128*bends.yw-.079*bends.xz+.029*gusts.zw;
	// The signed slopes and height are baked from the same ripple photograph.
	// Two staggered trains can use their own mip footprint with just two reads.
	vec3 train_a=texture(ripple_map,flow_a).rgb;
	vec3 train_b=texture(ripple_map,flow_b).rgb;
	float blend=.46+.22*gusts.z;
	vec2 facet_a=mat2(ua,va)*(train_a.rg-.5);
	vec2 facet_b=mat2(ub,vb)*(train_b.rg-.5);
	vec2 facet=mix(facet_a,facet_b,blend)*.78;
	float detail=mix(train_a.b,train_b.b,blend);
	float crossing=train_b.b;
	// Geometry deliberately loses unresolved waves at long range. Their optical
	// slopes remain until the pixel footprint also exceeds their wavelength.
	vec2 swell_slope=large_slope;
	if(range_m>32.) {
		float pixel_footprint=max(length(dFdx(xy)),length(dFdy(xy)));
		vec2 optical=resolved_surface(local,max(.15,pixel_footprint)).yz;
		swell_slope=mix(large_slope,optical,smoothstep(32.,72.,range_m));
	}
	vec2 slope=swell_slope+facet*wind*1.90;
	// Decimetre and metre-scale short waves travel more quickly than the smallest
	// ripples. Optical slopes from the same photograph give them broken, irregular
	// crests. Both passes use the tile in different proportions and orientations.
	const vec2 uc=vec2(.869,.495);
	const vec2 vc=vec2(-.495,.869);
	const vec2 ud=vec2(.45,.893);
	const vec2 vd=vec2(-.893,.45);
	vec2 chop_a=vec2(dot(xy,uc),dot(xy,vc))*vec2(.0137,.0113)+clock*vec2(-.0081,.0151)+.024*bends.xw+.006*gusts.yz;
	vec2 chop_b=vec2(dot(xy,ud),dot(xy,vd))*vec2(.023,.0187)+clock*vec2(-.011,.0216)-.031*bends.zy+.006*gusts.wx;
	vec3 medium_a=texture(ripple_map,chop_a).rgb;
	vec3 medium_b=texture(ripple_map,chop_b).rgb;
	vec2 chop_slope=mix(mat2(uc,vc)*(medium_a.rg-.5),mat2(ud,vd)*(medium_b.rg-.5),.44+.19*gusts.x);
	slope+=chop_slope*wind*1.79;
	// These phases only break the edges of foam. Mip filtering resolves the optical
	// slopes themselves; a pixel spanning a whole crest receives a broader highlight.
	const vec4 cx=vec4(.95,.55,-.42,.15);
	const vec4 cz=vec4(.312,.835,.907,.989);
	const vec4 k=vec4(2.80,4.74,7.55,12.4);
	vec4 phase=(cx*xy.x+cz*xy.y)*k-vec4(5.24,6.82,8.61,11.03)*clock;
	phase+=bends.wyzx*vec4(3.3,4.3,5.4,6.2)+gusts.zxyw*vec4(1.63,2.18,2.95,3.31);
	float resolved=1.-smoothstep(.07,.44,max(length(dFdx(xy)),length(dFdy(xy))));
	vec4 wake=stern_wake(local);
	slope+=wake.yz;
	if (hull_deflection > .004) {
		vec3 face = cross(dFdx(sea_pos), dFdy(sea_pos));
		vec2 fitted = -face.xz / max(.00001, abs(face.y)) * sign(face.y);
		slope = mix(slope, clamp(fitted, vec2(-1.7), vec2(1.7)) + facet * wind * .8, .74*smoothstep(.004, .065, hull_deflection));
	}
	vec3 n=normalize(vec3(-slope.x,1.,-slope.y));
	NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);

	float along=dot(local,bow)/hull_scale.y;
	float cross_ship=abs(dot(local,vec2(-bow.y,bow.x)));
	float chine=clamp((4.4-along)*.33,.05,1.47);
	float bow_wave=(1.-smoothstep(.03,.41,abs(cross_ship-chine)))*smoothstep(-4.,.0,along)*(1.-smoothstep(4.1,4.5,along));
	float foam_grain=detail*.76+crossing*.24+.033*sin(phase.x)+.021*sin(phase.z);
	float streaks=smoothstep(.234,.350,foam_grain);
	float wake_foam=wake.w*streaks*.84+bow_wave*smoothstep(.45,2.65,speed)*streaks*.60;
	float spilling=smoothstep(.29,.70,length(large_slope)+crest_light*.12)*smoothstep(.50,.88,crest_light);
	float parcels=smoothstep(.195,.32,crossing+.054*sin(phase.x)+.026*sin(phase.y));
	float whitecap=spilling*parcels*smoothstep(.62,1.5,wind);
	float froth_flecks=smoothstep(.222,.343,detail+.025*sin(phase.w));
	float impact_foam=0.;
	if(range_m<32. && impact_count>0) {
		for(int i=0;i<8;i++) {
			if(i>=impact_count)break;
			vec4 patch=impact_patches[i];
			float age=patch.z, strength=patch.w;
			vec2 axis=impact_axes[i], rel=local-patch.xy;
			float radius=(.45+strength*.85)*(1.+age*.42);
			float outward=dot(rel,axis);
			vec2 uv=vec2(outward-(.14+age*.34)*strength,dot(rel,vec2(axis.y,-axis.x)));
			uv/=vec2(radius*.80,radius*1.23);
			float edge=dot(uv,uv);
			if(edge<2.2) {
				// A ragged tongue of white water expands from the contact patch.
				float torn=(detail-.24)*2.+(crossing-.24)*1.15+.09*sin(phase.x);
				float area=1.-smoothstep(.30,1.34,edge+torn);
				float rim=1.-smoothstep(.14,.49,abs(edge+torn-.76));
				float fleck=smoothstep(.15,.34,detail+.05*sin(phase.z)+.06*sin(phase.x));
				float skirt=smoothstep(-radius*.85,-radius*.08,outward);
				float fade=1.-smoothstep(.35,4.2,age);
				impact_foam=max(impact_foam,skirt*fade*(.38+.62*strength)*clamp(area*(.24+.67*fleck)+rim*.47,0.,1.));
			}
		}
	}
	float foam=clamp(wake_foam+whitecap*(.13+.84*froth_flecks)+impact_foam,0.,.96);

	// Water is a dielectric. A refractive index of 1.333 gives F0 = 0.0204;
	// Godot uses F0 = 0.16 * specular². Its native renderer supplies the
	// filtered reflected sky, sun, Smith masking and Schlick-GGX highlight.
	vec3 through=deep_color*(.42+.76*crest_light)*(1.-lee*.47);
	through*=clamp(1.+wake.x*2.5,.73,1.26);
	// The thinnest sunlit lips scatter a little skylight back through the water.
	float lip=smoothstep(.28,.78,crest_light)*(.22+.78*smoothstep(.03,.52,dot(n,sun_dir)))*(1.-lee*.65);
	through+=vec3(.043,.053,.060)*lip*(1.-night*.88);
	ALBEDO=mix(through,vec3(.70,.72,.69),foam);
	SPECULAR=mix(.357,.18,foam);
	ROUGHNESS=mix(clamp(.086+.030*wind+.12*(1.-resolved)+.11*lee+.1*wake.w,.074,.325),.72,foam);
	METALLIC=0.;
	AO=clamp(1.-lee*.55-(1.-crest_light)*.12,.30,1.);
	AO_LIGHT_AFFECT=.73;
	if (range_m<18.) {
		vec3 outgoing=normalize(sea_pos-CAMERA_POSITION_WORLD);
		vec4 hull_light=hull_reflection(sea_pos,reflect(outgoing,n),sun_dir,night);
		RADIANCE=vec4(hull_light.rgb,hull_light.a*(1.-foam));
	}
	// Atmospheric extinction is evaluated in metres, independent of screen depth.
	float haze=1.-exp(-range_m/max(36.,fog_distance));
	FOG=vec4(sky_horizon,haze*.95);
}
