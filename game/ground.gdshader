shader_type canvas_item;
render_mode unshaded, blend_disabled;

// The cached map is opaque and covers the screen.
void fragment() {
	COLOR = texture(TEXTURE, UV);
}
