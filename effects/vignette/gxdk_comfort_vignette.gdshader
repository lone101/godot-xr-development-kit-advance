// GXDK Advance: comfort vignette (GXDKComfortVignette). Darkens the edge of the view of each eye.
shader_type spatial;
render_mode depth_test_disabled, depth_draw_never, skip_vertex_transform, unshaded, cull_disabled,
	shadows_disabled;

// 0: no vignette, 1: the opening is reduced to radius.
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
// Radius of the clear opening at full intensity (1.0 is the edge of the view, at its middle).
uniform float radius : hint_range(0.0, 1.5) = 0.55;
// Width of the gradient from clear to fully dark.
uniform float softness : hint_range(0.01, 1.0) = 0.3;
uniform vec3 color : source_color = vec3(0.0);

void vertex() {
	// Full screen in clip space, for each eye.
	POSITION = vec4(VERTEX.x, -VERTEX.y, 1.0, 1.0);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	// The opening closes from beyond the corners of the view (1.5) down to radius.
	float inner = mix(1.5, radius, intensity);
	ALBEDO = color;
	ALPHA = smoothstep(inner, inner + softness, r);
}
