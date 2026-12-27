class_name PlayerSwimming
extends RefCounted
## The maths of wading, swimming and diving (#295; docs/design/player-character.md,
## "Swimming"), kept free of nodes as [PlayerMovement] is.
##
## A swimmer's origin is where the feet would be if they stood up: so far below the surface
## that the water comes to the chest. So nothing jumps where walking goes over into
## swimming, or back. The clips have the body round the surface of the water at y 0, so the
## model is lifted from that origin: [method pose].

## How deep the water is, as a part of the height of the neck, where one starts to swim (to
## the chest), and where one stands again. What lies between keeps the two from taking turns.
const FLOAT_SHARE := 0.85
const STAND_SHARE := 0.68
## The part of the walking speed that is left in water to the chest.
const WADE_SLOWEST := 0.45
## Water to this part of the chest, at the ankles, slows nobody.
const WADE_FREE := 0.12
## The camera looks down this much when nobody asks for anything: that is straight ahead.
const LOOK_AHEAD := deg_to_rad(-15.0)
## Looking down farther than this, a swimmer at the surface who swims on dives.
const LOOK_TO_DIVE := deg_to_rad(-40.0)
const STEEPEST := deg_to_rad(65.0)

## How much deeper the clips lie in the water than they are made, treading water and
## swimming, in metres: the same for every body with the base body's thickness, however short
## its legs are. One that is smaller altogether (CharacterAppearance.size_of) lies as much less deep.
const SINK_IDLE := 0.15
const SINK_STROKE := 0.14
## The rest is for the base body, in metres, and scaled with another.
## How far the feet reach below the surface in the clip that treads water, and how far they
## kick back.
const TREAD_REACH := 1.5
const TREAD_BEHIND := 0.35
## The hands before the origin of the swimming clip, and the feet behind it.
const HANDS_AHEAD := 0.95
const FEET_BEHIND := 1.1
## How far above the bed the middle, the hands and the feet of a swimming body stay.
const OVER_BED := 0.42
const HANDS_OVER_BED := 0.4
const FEET_OVER_BED := 0.28
## Swimming farther than CLEAR_OF_BED from the bed the body is this far above the origin,
## its middle about where it is when it treads water there.
const STROKE_LIFT := 0.93
const CLEAR_OF_BED := 0.6
const TREAD_LIFT := 1.42
## Halfway from one clip to the other the feet hang lower than in either: so much higher then.
const BETWEEN_LIFT := 0.06
## So far below the floating height a body has the pose of a diver altogether.
const UNDER_AT := 0.6


## The part of the walking speed that is left in [param depth] metres of water, for a body
## that swims in [param float_depth].
static func wade_factor(depth: float, float_depth: float) -> float:
	return lerpf(1.0, WADE_SLOWEST, smoothstep(WADE_FREE, 1.0, depth / float_depth))


## The way under water for a move input (as in PlayerMovement.camera_relative_direction):
## forward is where the camera looks, up and down too, and [param rise] is 1 for straight up
## and -1 for down. Never longer than 1.
static func direction(input: Vector2, rise: float, yaw: float, pitch: float) -> Vector3:
	var local := Vector3(input.x, 0.0, input.y).limit_length(1.0)
	var tilt := clampf(pitch - LOOK_AHEAD, -STEEPEST, STEEPEST)
	return (Basis.from_euler(Vector3(tilt, yaw, 0.0)) * local + Vector3.UP * rise).limit_length(1.0)


## How a body lies in the water: [x: metres of the model above the origin; y: how far its
## head is down, in radians].
##
## [param to_surface] and [param to_bed] are metres up and down from the origin,
## [param float_depth] is the depth of the origin at the surface, [param size] the body's
## size next to the base body's, [param stroke] 0 for treading water and 1 for swimming,
## [param dive] how far down it swims, in radians. [param bed_ahead], [param bed_behind] and
## [param bed_near] are how much higher than the origin the bed is at the hands and the feet
## of a swimming body, and at the feet of one that treads water. [param thickness] is how thick
## the body is next to the base body.
static func pose(to_surface: float, to_bed: float, float_depth: float, size: float, stroke: float,
		dive: float, bed_ahead: float, bed_behind: float, bed_near: float, thickness := 1.0) -> Vector2:
	var under := smoothstep(0.0, 1.0, (to_surface - float_depth) / (UNDER_AT * size))
	var tread := lerpf(to_surface - SINK_IDLE * thickness, TREAD_LIFT * size, under)
	tread = maxf(tread, TREAD_REACH * size + maxf(bed_near, -to_bed))
	var clear := smoothstep(0.0, 1.0, to_bed / (CLEAR_OF_BED * size))
	var swim := lerpf(to_surface - SINK_STROKE * thickness, lerpf(OVER_BED, STROKE_LIFT, clear) * size, under)
	# Nose down as it dives, but neither the hands nor the feet in the bed.
	var down := dive * under
	var hands := maxf(swim - sin(down) * HANDS_AHEAD * size, bed_ahead + HANDS_OVER_BED * size)
	var feet := maxf(swim + sin(down) * FEET_BEHIND * size, bed_behind + FEET_OVER_BED * size)
	var length := (HANDS_AHEAD + FEET_BEHIND) * size
	swim = lerpf(feet, hands, FEET_BEHIND * size / length)
	down = asin(clampf((feet - hands) / length, -0.9, 0.9))
	var between := BETWEEN_LIFT * size * 4.0 * stroke * (1.0 - stroke) * under
	return Vector2(lerpf(tread, swim, stroke) + between, down * stroke)
