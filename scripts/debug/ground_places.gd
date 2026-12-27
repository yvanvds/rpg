extends RefCounted
## Where to look at the grounds of the continent (#305; docs/design/world-building.md, "How a
## ground is mixed"): one place for each, where it lies all round, and one on the common
## borders between two. "meadow" is grassland too, where the grass stands high, and so are "dry_knoll" and
## "wet_hollow" (#365). The last are on the roads (#382), along them. They are in the list of places of the walk on the continent, and
## tools/render_grounds.gd takes its pictures there.

## Before a place's id in the walk: [code]world_walk.tscn -- --at ground_desert[/code].
const PREFIX := "ground_"
## Where one starts (x, z) and which way one looks, in degrees from north over east.
const PLACES := {
	"beach": {"name": "Beach", "at": [-6631, -575], "look": 191.0},
	"grassland": {"name": "Grassland", "at": [334, 256], "look": 0.0},
	"meadow": {"name": "Tall Grass over a Valley", "at": [424, 172], "look": 20.0},
	"dry_knoll": {"name": "Grassland on a Dry Knoll", "at": [-80, 2264], "look": 20.0},
	"wet_hollow": {"name": "Grassland in a Wet Hollow", "at": [-2160, -2832], "look": 0.0},
	"plains": {"name": "Dry Plains", "at": [2062, 1606], "look": 60.0},
	"heath": {"name": "Heath", "at": [-1102, 1926], "look": 0.0},
	"leaf_wood": {"name": "Floor of a Leaf Wood", "at": [466, 5334], "look": 300.0},
	"fir_wood": {"name": "Floor of a Fir Wood", "at": [4662, -5010], "look": 230.0},
	"marsh": {"name": "Marsh of the Delta", "at": [-48, 6348], "look": 200.0},
	"desert": {"name": "Desert", "at": [5362, 3082], "look": 220.0},
	"desert_pan": {"name": "Hard Ground in the Desert", "at": [4020, 4750], "look": 0.0},
	"earth": {"name": "Bare Earth", "at": [34, 1744], "look": 30.0},
	"river": {"name": "Stones of a Brook", "at": [-2962.5, 1133.5], "look": 225.0},
	"scree": {"name": "Scree", "at": [5114, -1398], "look": 270.0},
	"mountain": {"name": "Mountain Rock", "at": [5220, 1202], "look": 0.0},
	"snow": {"name": "Snow", "at": [878, -4938], "look": 90.0},
	"boulders": {"name": "Boulders of a Mountain Brook", "at": [2602, -4052], "look": 32.0},
	"leaf_mud": {"name": "Leaves and Mud of a Brook in a Wood", "at": [-2609, -2331], "look": 223.0},
	"river_sand": {"name": "Sand of a Brook on the Plains", "at": [2206, -103], "look": 44.0},
	"brook": {"name": "Brook in Grassland", "at": [32, -642], "look": 80.0},
	"spring": {"name": "Spring of a Brook", "at": [2086, 2456], "look": 28.0},
	"wadi": {"name": "The Wadi", "at": [4060, 3243], "look": 125.0},
	"mud": {"name": "Mud of the Delta", "at": [-597, 6536], "look": 111.0},
	"shingle": {"name": "Shingle Coast", "at": [-5389, -5352], "look": 233.0},
	"sea_rock": {"name": "Rock Coast", "at": [-5745, -4744], "look": 235.0},
	"beach_grassland": {"name": "Beach and Grassland", "at": [-6600, -560], "look": 100.0},
	"beach_wood": {"name": "Beach and Leaf Wood", "at": [-5954, -2746], "look": 21.0},
	"rock_grassland": {"name": "Rock and Grassland", "at": [5752, 1404], "look": 243.0},
	"grassland_plains": {"name": "Grassland and Dry Plains", "at": [3318, 1386], "look": 332.0},
	"grassland_heath": {"name": "Grassland and Heath", "at": [-2894, -126], "look": 286.0},
	"grassland_wood": {"name": "Grassland and Leaf Wood", "at": [-1998, -1076], "look": 253.0},
	"heath_wood": {"name": "Heath and Leaf Wood", "at": [-1184, 908], "look": 135.0},
	"woods": {"name": "Leaf Wood and Fir Wood", "at": [-1242, -2066], "look": 119.0},
	"earth_grassland": {"name": "Bare Earth and Grassland", "at": [1370, -3842], "look": 117.0},
	"river_grassland": {"name": "River and Grassland", "at": [671, 441], "look": 90.0},
	"river_wood": {"name": "River and Leaf Wood", "at": [-4974, -2546], "look": 178.0},
	"desert_grassland": {"name": "Desert and Grassland", "at": [5934, 3778], "look": 331.0},
	"desert_rock": {"name": "Desert and Rock", "at": [4286, 2620], "look": 216.0},
	"desert_lake": {"name": "Desert and the Shore of a Lake", "at": [3976, 3986], "look": 146.0},
	"scree_rock": {"name": "Scree and Rock", "at": [3386, -5106], "look": 348.0},
	"rock_snow": {"name": "Rock and Snow", "at": [4458, -1438], "look": 160.0},
	"road_cobbles": {"name": "Cobbled Road to Barleymoot", "at": [1873, 1401], "look": 231.0},
	"road_earth": {"name": "Road from Hazelwick to Linnetford", "at": [-2804, -325], "look": 207.0},
	"road_trail": {"name": "Elven Trail by Fellgate", "at": [-5291, -2660], "look": 257.0},
	"road_track": {"name": "Goblin Track to Crow Steps", "at": [-3588, -814], "look": 251.0},
	"road_deer_path": {"name": "Deer Path to the Old Grove", "at": [-1166, -841], "look": 191.0},
	"road_desert": {"name": "Road through the Desert", "at": [4015, 4216], "look": 90.0},
	"track_desert": {"name": "Goblin Track through the Desert", "at": [4829, 4447], "look": 116.0},
}
