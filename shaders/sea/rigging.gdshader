shader_type spatial;
render_mode diffuse_burley;

uniform vec3 fibre_color : source_color = vec3(.75,.67,.51);
uniform vec3 tracer_color : source_color = vec3(.30,.24,.17);
uniform float metres = 1.;
uniform vec3 sag;
uniform float chafe = -1.;

varying float along;
varying float around;

void vertex() {
	along = VERTEX.y + .5;
	around = UV.x;
	VERTEX += sag * (4. * along * (1. - along));
}

void fragment() {
	// Over-under braid, laid at a fixed pitch even as the working length changes.
	float twist = along * metres * 74.;
	vec2 threads = vec2(around * 8. + twist, around * 8. - twist);
	vec2 strand = abs(fract(threads) - .5) * 2.;
	float cross_over = mod(floor(threads.x) + floor(threads.y), 2.);
	float rib = mix(strand.x, strand.y, cross_over);
	float visible_weave = 1. - smoothstep(.22, .62, max(fwidth(threads.x), fwidth(threads.y)));
	float tracker = 1. - smoothstep(.085, .25, abs(fract(around + along * metres * 9.) - .5));
	float visible_tracer = 1. - smoothstep(.10, .38, fwidth(around + along * metres * 9.));
	ALBEDO = mix(fibre_color, tracer_color, .71 * tracker * visible_tracer);
	ALBEDO *= 1. - .29 * visible_weave * smoothstep(.24, 1., rib);
	float worn = 1. - smoothstep(.035,.085,abs(along - chafe));
	ALBEDO = mix(ALBEDO, fibre_color * .64, worn * (.42 + .58 * rib));
	ROUGHNESS = .84;
	SPECULAR = .25;
}
