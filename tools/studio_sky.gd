extends RefCounted
## What shiny things mirror in a picture on a transparent ground (the item icons and the NPC portraits):
## without it iron and brass would mirror nothing, and be nearly black. A soft room, lighter above, and
## as blue as the sky that painterly metal is made for (metal_warmth), so that white iron is white.

const ABOVE := Color(0.78, 0.89, 1.0)
const LEVEL := Color(0.5, 0.57, 0.68)
const BELOW := Color(0.19, 0.21, 0.25)


## Lets what stands under [param environment] mirror the room; it is not drawn, and gives no other light.
static func mirror_in(environment: Environment) -> void:
	var room := ProceduralSkyMaterial.new()
	room.sky_top_color = ABOVE
	room.sky_horizon_color = LEVEL
	room.ground_horizon_color = LEVEL
	room.ground_bottom_color = BELOW
	room.sun_angle_max = 0.0
	environment.sky = Sky.new()
	environment.sky.sky_material = room
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
