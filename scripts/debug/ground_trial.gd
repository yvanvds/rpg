extends RefCounted
## The trial of three grounds (#277, #282; docs/design/world-building.md, "The trial of three
## grounds"), for the walk on the continent: beach sand, grassland soil and mountain rock
## from scans, in place of the painted ones. The owner has not judged it yet, so nothing
## uses it but [code]world_walk.tscn -- --trial[/code] and
## tools/render_ground_trial.gd.
##
## The regions stay as they are built: the shader reads from them which of the old
## textures lies where, and puts the new grounds there, mixed as [GroundMix] says.

const TEXTURES := "res://assets/ground/trial/trial_textures.tres"
const MATERIAL := "res://assets/ground/trial/trial_material.tres"
## The places to judge it, the first three of about 200 x 200 m each: where one starts (x, z)
## and which way one looks, in degrees from north over east.
const PLACES := {
	"beach": {"name": "Trial: Beach Sand", "at": [-1770, 5310], "look": 320.0},
	"grassland": {"name": "Trial: Grassland Soil", "at": [334, 256], "look": 0.0},
	"mountain": {"name": "Trial: Mountain Rock", "at": [5220, 1202], "look": 0.0},
	"border": {"name": "Trial: Where Sand Meets Grassland", "at": [-1736, 5306], "look": 322.0},
	"ledge": {"name": "Trial: Where Rock Meets Grassland", "at": [5308, 1242], "look": 300.0},
}


## Lays the new grounds on [param terrain].
static func lay_on(terrain: Terrain3D, sea_level: float) -> void:
	terrain.material = load(MATERIAL)
	terrain.assets = load(TEXTURES)
	# Not with set_shader_param(): Terrain3D 1.1.0 forgets what it is told before the terrain
	# is in the tree.
	var parameters: Dictionary = terrain.material.get(&"_shader_parameters").duplicate()
	parameters.merge(GroundMix.parameters(GroundMix.read(), terrain.assets), true)
	parameters["sea_level"] = sea_level
	terrain.material.set(&"_shader_parameters", parameters)
