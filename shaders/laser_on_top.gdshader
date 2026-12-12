// GXDK Advance (P40): laser.gdshader without a depth test, for GXDKPointer.laser_on_top.

shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled;

uniform vec4 albedo : source_color = vec4(1.0, 0.0, 0.0, 1.0);

void fragment() {
	ALBEDO = albedo.rgb;
	ALPHA = clamp(UV.y, 0.0, 0.5);
}
