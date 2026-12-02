shader_type spatial;

uniform sampler2D wood : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 heartwood : source_color = vec3(.61,.48,.34);
varying float height;

void vertex() {
	height = VERTEX.y;
}

void fragment() {
	vec2 grain_uv = vec2(UV.x+UV2.y, UV.y*.64);
	vec3 grain = texture(wood,grain_uv).rgb;
	float value = dot(grain,vec3(.30,.57,.13));
	float rings = sin(52.*length(UV-.5)+1.9*sin(UV.x*6.));
	vec3 end_grain = heartwood*(.83+.24*value+.052*rings);
	float wet = 1.-smoothstep(-.05,.27,height+.041*(value-.4));
	ALBEDO = mix(grain,end_grain,UV2.x)*mix(.90,.48,wet);
	ROUGHNESS = mix(.86,.42,wet);
	SPECULAR = .28;
}
