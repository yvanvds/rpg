extends RefCounted
## Where to look at the grounds of the continent (#305; docs/design/world-building.md, "How a
## ground is mixed"): one place for each, where it lies all round, and one on the common
## borders between two. "meadow" is grassland too, where the grass (#283) stands high. They are in the list of places of the walk on the continent, and
## tools/render_grounds.gd takes its pictures there.

## Before a place's id in the walk: [code]world_walk.tscn -- --at ground_desert[/code].
const PREFIX := "ground_"
## Where one starts (x, z) and which way one looks, in degrees from north over east.
const PLACES := {
	"beach": {"name": "Beach", "at": [-1770, 5310], "look": 320.0},
	"grassland": {"name": "Grassland", "at": [334, 256], "look": 0.0},
	"meadow": {"name": "Tall Grass over a Valley", "at": [424, 172], "look": 20.0},
	"plains": {"name": "Dry Plains", "at": [2062, 1606], "look": 60.0},
	"heath": {"name": "Heath", "at": [-1102, 1926], "look": 0.0},
	"leaf_wood": {"name": "Floor of a Leaf Wood", "at": [74, 5738], "look": 300.0},
	"fir_wood": {"name": "Floor of a Fir Wood", "at": [4662, -5010], "look": 230.0},
	"desert": {"name": "Desert", "at": [5362, 3082], "look": 220.0},
	"desert_pan": {"name": "Hard Ground in the Desert", "at": [3894, 4526], "look": 0.0},
	"earth": {"name": "Bare Earth", "at": [-818, 3078], "look": 30.0},
	"river": {"name": "Stones of a Brook", "at": [-2962.5, 1133.5], "look": 225.0},
	"scree": {"name": "Scree", "at": [5114, -1398], "look": 270.0},
	"mountain": {"name": "Mountain Rock", "at": [5220, 1202], "look": 0.0},
	"snow": {"name": "Snow", "at": [878, -4938], "look": 90.0},
	"beach_grassland": {"name": "Beach and Grassland", "at": [-1736, 5306], "look": 322.0},
	"beach_wood": {"name": "Beach and Leaf Wood", "at": [-5954, -2746], "look": 21.0},
	"rock_grassland": {"name": "Rock and Grassland", "at": [5308, 1242], "look": 300.0},
	"grassland_plains": {"name": "Grassland and Dry Plains", "at": [3318, 1386], "look": 332.0},
	"grassland_heath": {"name": "Grassland and Heath", "at": [-2894, -126], "look": 286.0},
	"grassland_wood": {"name": "Grassland and Leaf Wood", "at": [-1366, -870], "look": 93.0},
	"heath_wood": {"name": "Heath and Leaf Wood", "at": [-1234, 682], "look": 176.0},
	"woods": {"name": "Leaf Wood and Fir Wood", "at": [-1242, -2066], "look": 119.0},
	"earth_grassland": {"name": "Bare Earth and Grassland", "at": [1370, -3842], "look": 117.0},
	"river_grassland": {"name": "River and Grassland", "at": [671, 441], "look": 90.0},
	"river_wood": {"name": "River and Leaf Wood", "at": [-4974, -2546], "look": 178.0},
	"desert_grassland": {"name": "Desert and Grassland", "at": [5934, 3778], "look": 331.0},
	"desert_rock": {"name": "Desert and Rock", "at": [3670, 2706], "look": 284.0},
	"desert_lake": {"name": "Desert and the Shore of a Lake", "at": [3976, 3986], "look": 146.0},
	"scree_rock": {"name": "Scree and Rock", "at": [3386, -5106], "look": 348.0},
	"rock_snow": {"name": "Rock and Snow", "at": [4458, -1438], "look": 160.0},
}
