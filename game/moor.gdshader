shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D salt : source_color, repeat_enable, filter_linear_mipmap;
uniform float phase;
varying vec3 light;
varying float basin;

void vertex() {
	// Low ridges catch warm light. A broad band of cloud shade crosses the flats.
	vec2 p = VERTEX.xz;
	float clouds = sin(p.x * 0.13 - p.y * 0.17 + phase) +
		0.53 * sin(p.x * 0.24 + p.y * 0.09) + 0.32 * cos(p.y * 0.38 + phase);
	float sun = smoothstep(-1.38, 0.24, clouds + VERTEX.y * 0.4);
	float slope = dot(NORMAL.xz, vec2(0.85, -0.5));
	light = mix(vec3(0.57,0.65,0.87), vec3(1.09,1.04,0.98), sun) + slope * 0.55;
	basin = 1.0 - smoothstep(-1.6, 0.3, VERTEX.y);
}

void fragment() {
	// Crossfade two scales at tile boundaries so no straight seams repeat.
	vec2 uv = UV + vec2(phase, 0.0);
	vec2 edge = abs(fract(uv) - 0.5);
	float seam = smoothstep(0.33, 0.5, max(edge.x, edge.y));
	vec2 detail = abs(fract(uv * 0.5 + 0.25) * 2.0 - 1.0) * 0.92 + 0.04;
	vec3 sand = mix(texture(salt, uv).rgb, texture(salt, detail.yx).rgb, seam);
	vec3 mineral = vec3(0.42, 0.65, 0.66) * (sand.g + 0.36);
	sand = mix(sand, mineral, basin * 0.54);
	ALBEDO = sand * light * COLOR.rgb;
}
