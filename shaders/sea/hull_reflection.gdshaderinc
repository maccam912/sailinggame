// A compact hull proxy supplies the local reflection missing from the sky cubemap.
// Test the reflected ray in the boat's current frame so a lifted bow can clear it.
uniform mat4 water_to_hull;
uniform vec2 hull_scale = vec2(1.0);
uniform vec3 topside_reflectance : source_color = vec3(.84,.82,.73);
uniform vec3 boot_reflectance : source_color = vec3(.15,.25,.27);
uniform float boot_waterline = .21;

// The ten sections follow Sailing.HULL_STATIONS and the Blender deck moulding.
uniform vec3 deck_sections[10]; // local z, half-beam, deck height

vec2 deck_section(float station) {
	station = clamp(station, deck_sections[9].x, deck_sections[0].x);
	for (int i = 1; i < 10; i++) {
		vec3 aft = deck_sections[i - 1];
		vec3 fore = deck_sections[i];
		if (station >= fore.x) return mix(aft.yz, fore.yz, (aft.x - station) / (aft.x - fore.x));
	}
	return deck_sections[9].yz;
}

float clear_deck(vec2 xz, float height) {
	float reach = 6.0 * hull_scale.y;
	if (dot(xz, xz) > reach * reach) return height;
	vec3 origin = (water_to_hull * vec4(xz.x, 0., xz.y, 1.)).xyz;
	vec3 vertical = water_to_hull[1].xyz;
	float scale = 1. / max(.50, vertical.y);
	vec3 crest = origin + vertical * height;
	if (crest.y < .52) return height;
	// Find where the crest's vertical passes through the sloping deck. Dip the
	// surface under it and blend back to the free wave just outside the rail.
	vec3 at_deck = origin + vertical * ((.85 - origin.y) * scale);
	vec2 section = deck_section(at_deck.z / hull_scale.y);
	at_deck = origin + vertical * ((section.y - origin.y) * scale);
	section = deck_section(at_deck.z / hull_scale.y);
	float ends = max(at_deck.z - deck_sections[0].x * hull_scale.y, deck_sections[9].x * hull_scale.y - at_deck.z);
	float margin = max(abs(at_deck.x) - section.x * hull_scale.x, ends);
	float clearance = (section.y - .19 - origin.y) * scale;
	float excess = max(0., height - clearance);
	float outer = mix(.69, 1.11, smoothstep(.45, 1.55, excess));
	return height - excess * (1. - smoothstep(.07, outer, margin));
}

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
