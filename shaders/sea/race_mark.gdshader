shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D canvas : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 yellow : source_color = vec3(.77,.58,.13);
uniform vec3 rubbing_strip : source_color = vec3(.29,.27,.19);

void fragment() {
	// UV.y is height above the nominal waterline; UV.x wraps the eight welded gores.
	vec3 fabric = texture(canvas, UV * vec2(5.5, 1.7)).rgb;
	float grain = dot(fabric,vec3(.30,.58,.12));
	float panel = UV.x * 8.0;
	float seam = 1.0 - smoothstep(.004,.019,abs(fract(panel+.5)-.5));
	float tape = smoothstep(.300,.315,UV.y) * (1.0-smoothstep(.435,.453,UV.y));
	float wear = .5+.5*sin(41.0*UV.x+2.1*sin(17.0*UV.x));
	float damp = 1.0-smoothstep(-.045,.20+.06*wear,UV.y);
	vec3 color = mix(yellow,rubbing_strip*(.83+.27*wear),tape);
	color *= (.77+.30*grain) * (1.0-.20*seam) * mix(1.0,.49,damp);
	float weld = 1.0-smoothstep(.008,.022,abs(UV.y-.49));
	ALBEDO = color * (1.0-.14*weld);
	ROUGHNESS = mix(.72+.07*grain,.30,damp);
	SPECULAR = .35;
}
