shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap;

void fragment() {
	float fine = texture(grain, UV).r;
	float coarse = texture(grain, mat2(vec2(0.33, 0.26), vec2(-0.26, 0.33)) * UV).g;
	float salt = clamp(0.38 + 0.7 * fine + 0.35 * coarse, 0.0, 1.0);
	vec3 land = mix(vec3(0.82, 0.44, 0.47), vec3(1.0, 0.77, 0.67), salt);
	ALBEDO = land * COLOR.rgb;
}
