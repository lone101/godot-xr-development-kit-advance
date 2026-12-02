// Progress ring of GXDKGazePointer: a faint circle with an arc that fills clockwise from the top.

shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, shadows_disabled;

uniform vec4 color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float inner_radius : hint_range(0.0, 0.5) = 0.34;
uniform float outer_radius : hint_range(0.0, 0.5) = 0.48;
uniform float idle_alpha : hint_range(0.0, 1.0) = 0.3;

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p);
	float aa = fwidth(r);
	float ring = smoothstep(inner_radius - aa, inner_radius + aa, r)
		* (1.0 - smoothstep(outer_radius - aa, outer_radius + aa, r));
	// 0 at the top, growing clockwise.
	float angle = fract(atan(p.x, -p.y) / 6.28318530718 + 1.0);
	float filled = progress >= 1.0 ? 1.0 : step(angle, progress);
	ALBEDO = color.rgb;
	ALPHA = ring * mix(idle_alpha, 1.0, filled) * color.a;
}
