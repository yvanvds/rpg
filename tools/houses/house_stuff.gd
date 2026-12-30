extends RefCounted
## What a part of a house is built of (#494; docs/design/houses.md, "What of, and in what shape"): the land decides that, and the town's records say it in words. The shape of a house knows nothing of it.

## The words by which the records name each, in the order in which they are looked for; the first is what there is without a word.
const WALLS := {"daub": ["daub", "limewash", "plaster"], "stone": ["stone"], "boards": ["board", "plank"]}
const ROOFS := {"thatch": ["thatch", "reed", "straw"], "slate": ["slate"], "turf": ["turf", "sod"]}


static func walls(words: String) -> String:
	return _find(WALLS, words)


static func roof(words: String) -> String:
	return _find(ROOFS, words)


static func _find(kinds: Dictionary, words: String) -> String:
	for kind: String in kinds:
		for word: String in kinds[kind]:
			if word in words.to_lower():
				return kind
	return kinds.keys()[0]
