extends RefCounted
## Exactly where somebody stands, which way they look and in what body, as words of a command line (#534; docs/design/playtest-notes.md). The scenes that one is started in to look at something
## (scripts/debug/world_walk.gd, scripts/world/continent.gd and scripts/debug/house_look.gd) read them, and a playtest note has them:
##
##     --at 1203.52,41.07,-88.1      # x,y,z: there, and not on the ground below it
##     --look 84.5                   # where the camera looks, in degrees from north over east
##     --pitch -12.5                 # and how far up, in degrees
##     --zoom 3.5                    # metres that the camera is behind
##     --facing 120                  # where the player themselves faces, unless that is the same way
##     --body gnome,0.93             # their race, and their height as its slider has it

## Those that come after "--at" and "--look".
const FLAGS := ["--pitch", "--zoom", "--facing", "--body"]


## "x,y,z" as a place, or Vector3.INF when it is something else.
static func place_of(text: String) -> Vector3:
	var parts := text.split(",")
	if parts.size() != 3 or not Array(parts).all(func(part: String) -> bool: return part.strip_edges().is_valid_float()):
		return Vector3.INF
	return Vector3(parts[0].to_float(), parts[1].to_float(), parts[2].to_float())


## Whether [param value] can come after [param flag], one of [constant FLAGS].
static func is_valid(flag: String, value: String) -> bool:
	return body_of(value) != null if flag == "--body" else value.is_valid_float()


## The race "elf", or that with a height "elf,1.02"; null when there is no such body.
static func body_of(text: String) -> CharacterAppearance:
	var race := text.get_slice(",", 0)
	if not CharacterRaces.get_default().has_race(race) or text.count(",") > 1:
		return null
	var look := CharacterAppearance.preset(race)
	if text.count(",") == 1:
		var height := text.get_slice(",", 1)
		if not height.is_valid_float() or look.set_value("height", height.to_float()) != "":
			return null
	return look


## Degrees from north over east, 0 to 360, of a way over the ground.
static func heading_of(way: Vector3) -> float:
	return fposmod(rad_to_deg(atan2(way.x, -way.z)), 360.0)


static func way_of(heading: float) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(heading))


## How [param player] stands and looks now, each flag with its value. "--body" is left out for who has the plain body.
static func of(player: Player) -> Dictionary[String, String]:
	var at := player.global_position
	var look := fposmod(-rad_to_deg(player.camera_yaw), 360.0)
	var found: Dictionary[String, String] = {
		"--at": "%.3f,%.3f,%.3f" % [at.x, at.y, at.z],
		"--look": "%.1f" % look,
		"--pitch": "%.1f" % rad_to_deg(player.camera_pitch),
		"--zoom": "%.2f" % player.get_zoom(),
		"--facing": "%.1f" % heading_of(player.get_facing()),
	}
	if player.appearance != null:
		found["--body"] = "%s,%.3f" % [player.appearance.race, player.appearance.get_value("height")]
	return found


## Gives [param player] the body of [param given], flags with their values, before they are put anywhere.
static func set_body(player: Player, given: Dictionary) -> void:
	if given.has("--body"):
		player.set_appearance(body_of(given["--body"]))


## Has [param player] look as [param given] says, after [method Player.look_toward].
static func set_view(player: Player, given: Dictionary) -> void:
	if given.has("--facing"):
		player.face(way_of(given["--facing"].to_float()))
	if given.has("--pitch"):
		player.camera_pitch = deg_to_rad(given["--pitch"].to_float())
		player.rotate_camera(Vector2.ZERO)
	if given.has("--zoom"):
		player.zoom(given["--zoom"].to_float() - player.get_zoom())
