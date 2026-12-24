class_name CharacterAnimations
extends RefCounted
## The one place that maps game animation names to the clip names of the
## imported character models.
##
## Game code asks for a game name ("idle", "walk", ...) and never hard-codes a
## pack's clip name, so a different character pack only needs a new map here.
##
## There are two rigs, each with its own map:
##
## - The NPCs are KayKit Adventurers (assets/kaykit_adventurers/), in
##   CHARACTER_SCENES with the clips in CLIPS. They share one rig and one set
##   of 76 clips; see CREDITS.md. The clips listed in LOOPING are set to loop
##   in each model's .glb.import file.
## - The player is the base body (BASE_BODY_SCENE,
##   docs/design/player-character.md): the MPFB human from
##   tools/blender/build_base_body.py, with the Quaternius Universal Animation
##   Library's clips (BASE_BODY_CLIPS), retargeted at import onto Godot's
##   SkeletonProfileHumanoid. Those clips loop by their "_Loop" name suffix,
##   which the import strips. Its idle is the library's idle reworked into a
##   relaxed stance (#109), in a library of its own ("base_body",
##   tools/build_base_body_idle.gd).
##
## [method play] and [method clip_for] find the right map from the clips an
## AnimationPlayer has ([method clips_for]), so callers never need to know
## the rig.

## KayKit character model scenes, used by the NPCs: one skeleton, with
## per-character head, body, arm and leg meshes.
const CHARACTER_SCENES: Array[String] = [
	"res://assets/kaykit_adventurers/Knight.glb",
	"res://assets/kaykit_adventurers/Mage.glb",
	"res://assets/kaykit_adventurers/Rogue.glb",
	"res://assets/kaykit_adventurers/Barbarian.glb",
]

## Game animation name -> clip name in the KayKit Adventurers models.
## The pack has no talking clip: "talk" uses the cheer gesture for now.
const CLIPS := {
	&"idle": &"Idle",
	&"walk": &"Walking_A",
	&"run": &"Running_A",
	&"interact": &"Interact",
	&"gesture": &"Cheer",
	&"talk": &"Cheer",
	&"pick_up": &"PickUp",
	&"use_item": &"Use_Item",
	&"sit": &"Sit_Chair_Idle",
}

## The player's model: the base body, with an AnimationPlayer holding the
## Quaternius Universal Animation Library.
const BASE_BODY_SCENE := "res://scenes/characters/base_body.tscn"

## Game animation name -> clip name in the Quaternius Universal Animation
## Library, for the base body; "idle" plays the base body's own idle (see
## above). The library has no gesture or use clip: both
## take the nearest, "gesture" the talking idle (as KayKit's "talk" shares
## its cheer) and "use_item" the interact reach.
## The two swimming clips (#295) have the body round y 0, which is the surface of the
## water: PlayerSwimming puts them there. KayKit has none.
const BASE_BODY_CLIPS := {
	&"idle": &"base_body/Idle",
	&"walk": &"Walk",
	&"run": &"Jog_Fwd",
	&"interact": &"Interact",
	&"gesture": &"Idle_Talking",
	&"talk": &"Idle_Talking",
	&"pick_up": &"PickUp_Table",
	&"use_item": &"Interact",
	&"sit": &"Sitting_Idle",
	&"swim": &"Swim_Fwd",
	&"swim_idle": &"Swim_Idle",
}

## The ground speed, in m/s, at which a moving clip's feet do not slide when
## it plays at speed_scale 1, on the base body. From the library's
## root-motion variant (Walk 1.3 m and Jog_Fwd 5.0 m per cycle), scaled by
## the base body's hip height over the library mannequin's (0.955 / 0.917),
## as the import's position-track normalisation scales them. The 1.2 cm the
## import lifts the base body by (#155) raises it, not its legs, so it is
## left out; its planted feet move within 3% of these.
const GROUND_SPEEDS := {
	&"Walk": 1.015,
	&"Jog_Fwd": 5.58,
}

## How a clip's ground speed follows a shaped body's legs (#47): the share
## that scales with the thigh's length; the rest scales with the shin's.
## The retargeted clips keep their joint rotations on any body, so a planted
## foot's speed is the sum of what the thigh's and the shin's swing give it.
## Fitted to the planted-foot speeds of 17 bodies (leg_length and height
## from -1 to 1, the dwarf preset, and short thighs on long shins), by least
## squares, with the retarget of #155: the walk's within 6.3% of the fit,
## the jog's within 2%. A foot is planted in the same frames on every body,
## the ones where the base body's foot is at its lowest: the foot turns the
## same way on any legs (#165). While the jog's foot is down, the thigh's
## swing works against the shin's, so its share is about nothing, a little
## negative: a longer thigh does not speed the planted foot up. A clip not
## here scales with the two alike.
const STRIDE_THIGH_SHARES := {
	&"Walk": 0.56,
	&"Jog_Fwd": -0.05,
}

## The clip maps, one per rig.
const RIG_CLIPS: Array[Dictionary] = [CLIPS, BASE_BODY_CLIPS]

## Game animations every character must have.
const REQUIRED: Array[StringName] = [&"idle", &"walk", &"run"]

## Game animations that loop (set in the .glb.import files).
const LOOPING: Array[StringName] = [&"idle", &"walk", &"run", &"sit"]


## The clip name for a game animation name in [param clips] (a rig's map;
## the KayKit one by default), or &"" if it is not mapped.
static func clip(game_name: StringName, clips: Dictionary = CLIPS) -> StringName:
	return clips.get(game_name, &"")


## The clip map of the rig [param player] animates: the first map in
## RIG_CLIPS whose REQUIRED clips the player all has, or {} if none fits.
static func clips_for(player: AnimationPlayer) -> Dictionary:
	for clips in RIG_CLIPS:
		var fits := true
		for game_name in REQUIRED:
			fits = fits and player.has_animation(clip(game_name, clips))
		if fits:
			return clips
	return {}


## The clip name for a game animation name on [param player], in its rig's
## map (see [method clips_for]), or &"" if it is not mapped or missing.
static func clip_for(player: AnimationPlayer, game_name: StringName) -> StringName:
	var clip_name := clip(game_name, clips_for(player))
	return clip_name if clip_name != &"" and player.has_animation(clip_name) else &""


## The ground speed, in m/s, at which [param clip_name] plays without the
## feet sliding at speed_scale 1, or 0.0 when it is not known.
static func ground_speed(clip_name: StringName) -> float:
	return GROUND_SPEEDS.get(clip_name, 0.0)


## The ground speed, in m/s, at which [param clip_name] plays without the
## feet sliding at speed_scale 1 on the character [param player] animates:
## [method ground_speed] scaled to its legs (CharacterAppearance.leg_scales),
## by STRIDE_THIGH_SHARES. 0.0 when it is not known.
static func ground_speed_on(player: AnimationPlayer, clip_name: StringName) -> float:
	var legs := CharacterAppearance.leg_scales(player.get_node_or_null(player.root_node))
	var share: float = STRIDE_THIGH_SHARES.get(clip_name, 0.5)
	return ground_speed(clip_name) * (share * legs.x + (1.0 - share) * legs.y)


## Plays a game animation on a character's AnimationPlayer. Returns false when
## the name is not mapped or the player has no such clip.
static func play(player: AnimationPlayer, game_name: StringName, blend := -1.0) -> bool:
	var clip_name := clip_for(player, game_name)
	if clip_name == &"":
		return false
	player.play(clip_name, blend)
	return true


## The first AnimationPlayer under a character model, or null.
static func find_player(model: Node) -> AnimationPlayer:
	if model is AnimationPlayer:
		return model
	var found := model.find_children("*", "AnimationPlayer", true, false)
	return found[0] if not found.is_empty() else null
