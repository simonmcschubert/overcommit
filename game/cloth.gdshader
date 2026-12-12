shader_type canvas_item;
varying vec3 heraldry;
void vertex() {
	heraldry = COLOR.rgb;
}
void fragment() {
	vec4 tex = texture(TEXTURE,UV);
	float crimson = smoothstep(0.06,0.20,tex.r - tex.g * 1.75);
	vec3 dyed = heraldry * (0.13 + tex.r * 1.04) + vec3(tex.g * 0.3);
	COLOR = vec4(mix(tex.rgb, dyed, crimson),tex.a);
}
