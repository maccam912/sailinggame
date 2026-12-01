uniform vec4 wave_x;
uniform vec4 wave_z;
uniform vec4 wave_k;
uniform vec4 wave_omega;
uniform vec4 wave_amplitude;
uniform vec4 wave_phase;
uniform vec4 wave_sharpness;
uniform vec2 boat_offset;
uniform float clock;
uniform float sea_state=1.;
uniform float flat_ring=0.;

// The same four finite-depth Stokes components supply the Newtonian hull solver.
// Below the short-wave mesh resolution, integrate that band out rather than alias it.
float wave_footprint(vec2 local) {
	return max(.28,length(local)*.039);
}
vec3 resolved_surface(vec2 local, float footprint) {
	vec2 pos=local+boat_offset;
	vec4 phase=(wave_x*pos.x+wave_z*pos.y)*wave_k-clock*wave_omega+wave_phase;
	vec4 sn=sin(phase);
	vec4 band=1.-smoothstep(vec4(.74),vec4(2.7),wave_k*footprint);
	vec4 amp=wave_amplitude*band;
	float open_sea=mix(1.,.035+.965*smoothstep(42.,66.,length(local)),flat_ring);
	float scale=sea_state*open_sea;
	float elevation=dot(amp,sn+wave_sharpness*(2.*sn*sn-1.));
	vec4 slope=amp*wave_k*cos(phase)*(1.+4.*wave_sharpness*sn);
	return vec3(elevation,dot(slope,wave_x),dot(slope,wave_z))*scale;
}
