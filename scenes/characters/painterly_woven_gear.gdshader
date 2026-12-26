// Gear of a cloth whose weave shows close by: linen underwear. See painterly_gear.gdshaderinc.
shader_type spatial;
// A loose leg shows its inside.
render_mode cull_disabled;

#define WOVEN
#include "res://scenes/characters/painterly_gear.gdshaderinc"
#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
