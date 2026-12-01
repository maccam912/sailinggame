// A compact hull proxy supplies the local reflection missing from the sky cubemap.
// Test the reflected ray in the boat's current frame so a lifted bow can clear it.
uniform mat4 water_to_hull;
uniform vec2 hull_scale = vec2(1.0);
uniform vec3 topside_reflectance : source_color = vec3(.84,.82,.73);
uniform vec3 boot_reflectance : source_color = vec3(.15,.25,.27);
uniform float boot_waterline = .21;

vec4 hull_reflection(vec3 surface, vec3 reflected, vec3 sunward, float night_mix) {
	vec3 origin = (water_to_hull * vec4(surface, 1.0)).xyz;
	vec3 direction = mat3(water_to_hull) * reflected;
	vec3 radii = vec3(1.64 * hull_scale.x, 1.04, 5.13 * hull_scale.y);
	vec3 center = vec3(0., .52, .39 * hull_scale.y);
	vec3 o = (origin - center) / radii;
	vec3 d = direction / radii;
	float a = dot(d, d);
	float b = dot(o, d);
	float discriminant = b*b - a*(dot(o,o)-1.);
	if (discriminant <= 0.) return vec4(0.);
	float t = (-b - sqrt(discriminant)) / a;
	if (t < .015 || t > 12.) return vec4(0.);
	vec3 hit = origin + t * direction;
	float station = hit.z / hull_scale.y;
	float sheer = .73 + .48 * pow(clamp(abs(station)/4.8,0.,1.),2.);
	float mask = (1.-smoothstep(sheer-.09,sheer+.07,hit.y))
		* (1.-smoothstep(4.35,4.48,station)) * smoothstep(.0,.10,discriminant/a);
	if (mask <= .001) return vec4(0.);
	vec3 above = surface + reflected*t;
	float clearance = above.y - resolved_surface(above.xz,.28).x;
	mask *= smoothstep(-.025,.085,clearance);
	vec3 normal = normalize((hit-center)/(radii*radii));
	float light = max(0.,dot(normal,mat3(water_to_hull)*sunward));
	float waterline_band = hit.y-boot_waterline;
	vec3 paint = mix(vec3(.073,.033,.025),boot_reflectance,smoothstep(-.018,.015,waterline_band));
	paint = mix(paint,topside_reflectance,smoothstep(.033,.073,waterline_band));
	paint *= 1.-.63*smoothstep(sheer-.18,sheer-.09,hit.y);
	vec3 radiance = paint * (.22+.48*light) * mix(1.,.09,night_mix);
	return vec4(radiance, .76*mask*(1.-smoothstep(7.,12.,t)));
}
