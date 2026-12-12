shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D crust : repeat_enable, filter_linear_mipmap;
varying vec3 sand;
varying float shelf;

void vertex() {
	// Tint the mesh once per vertex. Only the fine salt detail needs per-pixel sampling.
	float h = VERTEX.y * 0.32 + 0.15;
	sand = mix(vec3(0.83, 0.57, 0.61), vec3(0.96, 0.74, 0.64), smoothstep(-0.7, 0.3, h));
	sand = mix(sand, vec3(0.97, 0.84, 0.76), smoothstep(0.28, 0.74, h));
	shelf = smoothstep(-0.25, 0.45, h);
}

void fragment() {
	float fine = texture(grain, UV).r;
	float vein = texture(crust, UV * 0.56).r;
	float salt = (1.0 - smoothstep(0.007, 0.032, vein)) * shelf;
	// Wind leaves long, broken streaks across the lower flats.
	float drift = texture(grain, UV * vec2(0.38, 1.8) + vec2(0.0, sin(UV.x * 4.0) * 0.13)).r;
	float bands = smoothstep(0.32, 0.55, drift) * (1.0 - shelf);
	ALBEDO = (sand + (fine - 0.34) * 0.145 + salt * 0.062 + bands * vec3(0.09,0.065,0.05)) * COLOR.rgb;
}
