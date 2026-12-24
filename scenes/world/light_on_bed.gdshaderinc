// The lines of light that the waves draw on the bottom of shallow water, for the sea seen from
// above (sea.gdshader) and for all water seen from below (underwater.gdshader, #296): the same
// lines on either side of the surface.

// How bright the light is at [at] (x, z), from 0 to 1 and 0.4 on average, from a noise of cells.
float light_on_bed(sampler2D cells, vec2 at) {
	return min(texture(cells, at / 5.3 + TIME * vec2(0.021, 0.013)).r,
			texture(cells, at.yx / 4.1 - TIME * vec2(0.017, 0.019)).r);
}
