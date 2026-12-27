shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// The black core: a disc that sends out outlines. They grow and get thinner.
// Sizes are in world units.

uniform float quad_size = 18.0;       // must match the mesh size in main.gd
uniform float core_radius = 4.0;
uniform float max_radius = 8.5;       // where an outline disappears
uniform float start_width = 0.75;     // outline thickness when it is born
uniform int ring_count = 4;
uniform float speed = 0.22;           // higher = outlines move faster
uniform vec4 core_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
// Light behind the outlines, so black lines show up. Set alpha to 0 to remove it.
uniform vec4 halo_color : source_color = vec4(0.82, 0.78, 0.92, 0.9);

// 1 inside the shape, 0 outside, with a smooth edge.
float fill(float distance_to_edge, float soft) {
	return 1.0 - smoothstep(-soft, soft, distance_to_edge);
}

void fragment() {
	float r = length((UV - 0.5) * quad_size);

	float soft = max(fwidth(r), 0.001);
	float ink = fill(r - core_radius, soft);
	for (int i = 0; i < ring_count; i++) {
		float age = fract(TIME * speed + float(i) / float(ring_count));
		float radius = mix(core_radius, max_radius, age);
		float width = start_width * (1.0 - age);
		ink = max(ink, fill(abs(r - radius) - width * 0.5, soft) * step(0.001, width));
	}

	float halo = halo_color.a * (1.0 - smoothstep(core_radius, max_radius, r));
	float alpha = max(ink, halo);
	ALBEDO = mix(halo_color.rgb, core_color.rgb, ink / max(alpha, 0.001));
	ALPHA = alpha;
}
