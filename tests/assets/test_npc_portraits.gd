extends GutTest
## The NPC portraits tools/render_npc_portraits.gd rendered, and the
## silhouette for an NPC without one, measured: square and at least 264 px.
## An asset test (#237): how the game finds them (NpcPortrait) is in
## tests/test_npc_portrait.gd.

const WorldDataScript := preload("res://scripts/world/world_data.gd")


func test_every_portrait_and_the_silhouette_are_square_and_at_least_264_px() -> void:
	var world: WorldDataScript = WorldDataScript.new()
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	var ids := world.npc_ids()
	world.free()
	assert_gt(ids.size(), 0, "the world has NPCs")
	var paths := []
	for npc_id: String in ids:
		paths.append(NpcPortrait.path_for(npc_id))
	paths.append(NpcPortrait.SILHOUETTE)
	for path: String in paths:
		var texture: Texture2D = load(path)
		assert_not_null(texture, "%s loads" % path)
		if texture == null:
			continue
		assert_eq(texture.get_width(), texture.get_height(), "%s is square" % path)
		assert_gte(texture.get_width(), 264, "%s is at least 264 px" % path)
