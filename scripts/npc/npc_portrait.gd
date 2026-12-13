class_name NpcPortrait
extends RefCounted
## NPC portraits for the conversation panel's porthole
## (design_system/components/Dialogue): square head-and-shoulders busts on a
## dark ground, one per NPC id, in [constant DIR]. They are rendered from
## each NPC's own 3D model by tools/render_npc_portraits.gd until painted
## portraits replace them. An NPC without one gets the silhouette.

## Where the portraits are: <npc_id>.png.
const DIR := "res://assets/mossbrook_portraits"
## The portrait for an NPC id that has none.
const SILHOUETTE := "res://assets/mossbrook_portraits/silhouette.png"
## A portrait's side, in pixels (the design system asks for 264 or more).
const SIZE := 264


## The portrait file for [param npc_id] (it may not exist).
static func path_for(npc_id: String) -> String:
	return "%s/%s.png" % [DIR, npc_id]


## Whether [param npc_id] has a portrait of its own.
static func has_portrait(npc_id: String) -> bool:
	return npc_id != "" and ResourceLoader.exists(path_for(npc_id))


## [param npc_id]'s portrait, or the silhouette when it has none.
static func load_for(npc_id: String) -> Texture2D:
	return load(path_for(npc_id) if has_portrait(npc_id) else SILHOUETTE)
