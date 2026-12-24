class_name Witnesses
extends RefCounted
## What the NPCs of a [Village] see and hear of the player, and what that makes
## of a theft (docs/design/law.md, "Witnesses and evidence"). Kept crude on
## purpose: distance, a free line of sight and daylight, with no vision cones
## and no stealth.
##
## [method theft] records that the player took something, with those who
## perceived it as witnesses. [method look_round], which the village calls every
## [constant LOOK_SEC], has the NPCs notice what there is to notice: goods that
## are gone, stolen goods the player wears, whether the player looks like whoever
## did something (NpcSuspicion), and the player near a place, which counts when a
## theft there comes out. All of it ends up in the village's event
## log (WorldEvents), where the numbers are too.

## How well an NPC perceives someone, the best first: it knows who it is; it
## sees only what they look like; it hears that something is going on; nothing.
const CLEARLY := "clearly"
const DIMLY := "dimly"
const HEARS := "hears"
const NOT := "not"

## How often, in seconds, the NPCs look round.
const LOOK_SEC := 1.0
## How high above their feet, in metres, an NPC's eyes are, and the middle of
## whom it looks at.
const EYE_HEIGHT := 1.4
const BODY_HEIGHT := 1.1
## A line of sight that ends this close to its target, in metres, is free: what
## it meets there is the target's own rack or shelf.
const TARGET_RADIUS := 0.8

# Untyped: naming Village here would make a preload cycle.
var _village: Node3D


func _init(village: Node3D) -> void:
	_village = village


## How well someone [param distance] metres away is perceived, with or without
## a free line of sight ([param in_sight]), in [param light] (0: night, 1: day).
static func perceive(distance: float, in_sight: bool, light: float) -> String:
	var lit := light >= WorldEvents.MIN_LIGHT
	if in_sight and lit and distance <= WorldEvents.CLEAR_SIGHT:
		return CLEARLY
	if in_sight and distance <= (WorldEvents.FAR_SIGHT if lit else WorldEvents.DARK_SIGHT):
		return DIMLY
	return HEARS if distance <= WorldEvents.EARSHOT else NOT


## How well [param npc] perceives the player now.
func perceives_player(npc: Npc) -> String:
	var distance := npc.distance_to_player()
	if distance > WorldEvents.FAR_SIGHT:
		return NOT
	return perceive(distance, sees(npc, _village.player.global_position + Vector3.UP * BODY_HEIGHT),
			_village.daylight())


## Whether nothing but people stands between [param npc]'s eyes and
## [param target], up to [param radius] metres from it.
func sees(npc: Npc, target: Vector3, radius := TARGET_RADIUS) -> bool:
	var query := PhysicsRayQueryParameters3D.create(npc.global_position + Vector3.UP * EYE_HEIGHT, target)
	var people: Array[RID] = [_village.player.get_rid()]
	for other: Npc in _village.npc_spawner.get_npcs():
		people.append(other.get_rid())
	query.exclude = people
	var hit := npc.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.position.distance_to(target) <= radius


## What anyone sees of the player now: race, build, and what they wear.
func player_looks() -> String:
	return NpcPromptBuilder.seen_text(_village.player.appearance, _village.player.equipment)


## The player took [param goods]: records the theft, or adds to the one under
## way, with everyone who perceives it. Returns the event.
func theft(goods: OwnedGoods) -> Dictionary:
	var events: WorldEvents = _village.events
	var at := goods.global_position
	var place: String = _village.nearest_place(at)
	var looks := player_looks()
	var event := events.recent_theft(WorldEvents.PLAYER, goods.owner_id, place, looks)
	if event.is_empty():
		event = events.record("theft", WorldEvents.PLAYER, goods.owner_id, place)
		if event.is_empty():
			return event
		events.set_looks(event, looks)
		event["site"] = [at.x, at.y, at.z]
	events.add_taken(event, goods.item, goods.count)
	for npc: Npc in _village.npc_spawner.get_npcs():
		match perceives_player(npc):
			CLEARLY:
				events.add_witness(event, npc.npc_id, true)
			DIMLY:
				events.add_looks(event, npc.npc_id)
			HEARS:
				events.add_hearer(event, npc.npc_id)
	return event


## Has every NPC notice what it can see from where it is now.
func look_round() -> void:
	var player: Player = _village.player
	var place := ""
	var nearest: String = _village.nearest_place(player.global_position)
	if nearest != "" and _village.get_place_position(nearest).distance_to(player.global_position) \
			<= WorldEvents.SIGHTING_RANGE:
		place = nearest
	var looks := player_looks()
	for npc: Npc in _village.npc_spawner.get_npcs():
		_discover(npc)
		var how := perceives_player(npc)
		if not how in [CLEARLY, DIMLY]:
			continue
		if place != "":
			_village.events.note_sighting(npc.npc_id, place, how == CLEARLY, looks)
		if how == CLEARLY:
			NpcSuspicion.note_looks(npc.npc_id, looks, _village.events)
		if npc.distance_to_player() <= WorldEvents.NOTICE_RANGE:
			for item: Item in player.equipment.worn().values():
				_village.events.find_stolen(npc.npc_id, item)


## [param npc] notices the goods that are gone where it is.
func _discover(npc: Npc) -> void:
	var events: WorldEvents = _village.events
	for event in events.events:
		if not event.has("site") or events.now() > WorldEvents.fades_at(event) \
				or WorldEvents.knows(event, npc.npc_id) or event.actor == npc.npc_id:
			continue
		var site := Vector3(event.site[0], event.site[1], event.site[2])
		if npc.global_position.distance_to(site) <= WorldEvents.NOTICE_RANGE and sees(npc, site):
			events.add_witness(event, npc.npc_id, false)
