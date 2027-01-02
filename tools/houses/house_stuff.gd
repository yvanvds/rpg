extends RefCounted
## What a part of a house is built of (#494; docs/design/houses.md, "What of, and in what shape"): the land decides that, and the town's records say it in words. The shape of a house knows nothing of it.

## The words by which the records name each, in the order in which they are looked for.
const WALLS := {
	"coach": ["ash and leather"], "bundles": ["reed bundle"], "half_brick": ["up to the windows"], "clay": ["lake clay", "and clay"], "limed_brick": ["lime on it"], "brick": ["brick"],
	"daub": ["daub", "limewash", "plaster"], "stone": ["stone"], "boards": ["board", "plank"],
}
const ROOFS := {"hull": ["hull of"], "leather": ["leather"], "reed": ["their own reed", "cut reed"], "thatch": ["thatch", "reed", "straw"], "slate": ["slate"], "turf": ["turf", "sod"]}
## What there is without a word.
const USUAL_WALLS := "daub"
const USUAL_ROOF := "thatch"
## Walls of grey clay and of reed cover the posts in them, and are the same on the side of the rooms.
const COVERS: PackedStringArray = ["clay", "bundles"]
## Roofs that somebody bent, of a barge and of a carriage: they have no ridge.
const BENT: PackedStringArray = ["hull", "leather"]


static func walls(words: String) -> String:
	return _find(WALLS, words, USUAL_WALLS)


## What of [param words], about the houses of a town, holds for one of which its history says nothing: the first sentence. What comes after that is about others, as who is rich and has brick.
static func usual(words: String) -> String:
	return words.get_slice(". ", 0)


static func roof(words: String) -> String:
	return _find(ROOFS, words, USUAL_ROOF)


## What the outer walls are washed with: lime as it is, or with "ochre" in it, as they have it in towns in the wheat (#505).
static func lime(words: String) -> String:
	return "ochre" if "ochre" in words.to_lower() else "limewash"


## Whether what stands on [param words] has nothing but air under its floor, or water: piles, one leg, or blocks.
static func on_piles(words: String) -> bool:
	return words.begins_with("piles") or "leg" in words or "keel" in words


## Whether boards are tarred there.
static func is_tarred(words: String) -> bool:
	return "tarred" in words


static func _find(kinds: Dictionary, words: String, usual: String) -> String:
	for kind: String in kinds:
		for word: String in kinds[kind]:
			if word in words.to_lower():
				return kind
	return usual
