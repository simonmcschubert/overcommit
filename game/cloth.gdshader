shader_type canvas_item;
varying vec4 ink;

void vertex() {
	ink = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (ink.a < 1.0) {
		// Shadows use the sprite silhouette, including openings in the arches.
		COLOR = vec4(ink.rgb, tex.a * ink.a);
	} else {
		float crimson = smoothstep(0.035, 0.20, tex.r - tex.g * 1.85);
		vec3 dyed = ink.rgb * (0.08 + tex.r * 1.05) + vec3(tex.g * 0.25);
		COLOR = vec4(mix(tex.rgb, dyed, crimson), tex.a);
	}
}
