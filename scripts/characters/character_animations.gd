class_name CharacterAnimations
extends RefCounted
## The one place that maps game animation names to the clip names of the
## imported character models.
##
## Game code asks for a game name ("idle", "walk", ...) and never hard-codes a
## pack's clip name, so a different character pack only needs a new map here.
##
## All characters are KayKit Adventurers (assets/kaykit_adventurers/). They
## share one rig and one set of 76 clips; see CREDITS.md. The clips listed in
## LOOPING are set to loop in each model's .glb.import file.

## Character model scenes. Player and NPCs all use these: one skeleton, with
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

## Game animations every character must have.
const REQUIRED: Array[StringName] = [&"idle", &"walk", &"run"]

## Game animations that loop (set in the .glb.import files).
const LOOPING: Array[StringName] = [&"idle", &"walk", &"run", &"sit"]


## The clip name for a game animation name, or &"" if it is not mapped.
static func clip(game_name: StringName) -> StringName:
	return CLIPS.get(game_name, &"")


## Plays a game animation on a character's AnimationPlayer. Returns false when
## the name is not mapped or the player has no such clip.
static func play(player: AnimationPlayer, game_name: StringName, blend := -1.0) -> bool:
	var clip_name := clip(game_name)
	if clip_name == &"" or not player.has_animation(clip_name):
		return false
	player.play(clip_name, blend)
	return true


## The first AnimationPlayer under a character model, or null.
static func find_player(model: Node) -> AnimationPlayer:
	if model is AnimationPlayer:
		return model
	var found := model.find_children("*", "AnimationPlayer", true, false)
	return found[0] if not found.is_empty() else null
