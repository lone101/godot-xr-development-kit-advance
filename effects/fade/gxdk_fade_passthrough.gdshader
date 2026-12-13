// GXDK Advance (P49): fade to the real world. Multiplies the colour and the alpha already drawn
// by (1 - alpha), so where alpha is 1 the frame is transparent and an alpha-blend passthrough
// compositor shows the real world.
shader_type spatial;
render_mode blend_mul, depth_test_disabled, skip_vertex_transform, unshaded, cull_disabled, fog_disabled;

uniform float alpha = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.x, -VERTEX.y, 1.0, 1.0);
}

void fragment() {
	ALBEDO = vec3(1.0 - alpha);
	ALPHA = 1.0 - alpha;
}
