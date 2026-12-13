extends GutTest
## The NPC portraits (NpcPortrait) rendered by tools/render_npc_portraits.gd:
## one for every NPC in the world data, square and at least 264 px, and the
## silhouette for an NPC id without one.

const WorldDataScript := preload("res://scripts/world/world_data.gd")


func test_every_npc_has_a_square_portrait_of_at_least_264_px() -> void:
	var world: WorldDataScript = WorldDataScript.new()
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	var ids := world.npc_ids()
	world.free()
	assert_eq(ids.size(), 4, "the four villagers")
	for npc_id: String in ids:
		assert_true(NpcPortrait.has_portrait(npc_id), "%s has a portrait" % npc_id)
		var texture := NpcPortrait.load_for(npc_id)
		assert_eq(texture.resource_path, NpcPortrait.path_for(npc_id))
		assert_eq(texture.get_width(), texture.get_height(), "%s's portrait is square" % npc_id)
		assert_gte(texture.get_width(), 264, "%s's portrait is at least 264 px" % npc_id)


func test_an_unknown_npc_gets_the_silhouette() -> void:
	assert_false(NpcPortrait.has_portrait("nobody"))
	assert_false(NpcPortrait.has_portrait(""))
	var texture := NpcPortrait.load_for("nobody")
	assert_not_null(texture)
	assert_eq(texture.resource_path, NpcPortrait.SILHOUETTE)
	assert_eq(texture.get_width(), texture.get_height())
	assert_gte(texture.get_width(), 264)
	assert_eq(NpcPortrait.load_for("").resource_path, NpcPortrait.SILHOUETTE)
