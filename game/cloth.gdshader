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
		// Red enamel can reflect white highlights. Keep warm gold trim undyed.
		float red = tex.r - max(tex.g,tex.b) - 1.3 * max(0.0,tex.g - tex.b);
		float crimson = smoothstep(0.04, 0.18, red);
		vec3 dyed = ink.rgb * (0.02 + tex.r * 0.97 - tex.g * 0.58) + vec3(tex.g * 0.86);
		COLOR = vec4(mix(tex.rgb, dyed, crimson), tex.a);
	}
}
