shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled;

// One shared material is used by every pooled ring; the colour/alpha is set
// per instance from GDScript via set_instance_shader_parameter().
instance uniform vec4 ring_color : source_color = vec4(0.55, 0.8, 1.0, 0.55);

void fragment() {
	ALBEDO = ring_color.rgb;
	ALPHA = ring_color.a;
}
