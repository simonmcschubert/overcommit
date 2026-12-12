shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D grass : source_color, repeat_enable, filter_linear_mipmap;

void fragment() {
	vec3 brush = texture(grass, UV).rgb;
	vec3 coarse = texture(grass, mat2(vec2(0.33, 0.26), vec2(-0.26, 0.33)) * UV).rgb;
	vec3 land = mix(brush, coarse, 0.27);
	vec3 normal = normalize(NORMAL) * sign(NORMAL.z);
	float relief = clamp(dot(normal, normalize(vec3(-0.82, 0.55, 0.42))), 0.0, 1.0);
	vec3 sun = mix(vec3(0.54,0.61,0.73),vec3(1.63,1.56,1.43),relief);
	ALBEDO = land * sun * COLOR.rgb;
}
