// Keeps the lake out of a boat (#543; docs/design/plots.md, "Over the water"). The floor of a boat lies lower than the water round it, and the surface of that is drawn right through it.
// This lies over the boat from rail to rail and is not seen: it only says how near it is, so that the water behind it, which is what stands in the boat, is not drawn.
//
// So its material comes after what one sees through in the boat itself, such as a net, and before the water (render_priority: 0, 1 here, and 2 in water_material.tres). Not before the sea,
// which is drawn with the first of those.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, depth_draw_always, cull_back;

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
