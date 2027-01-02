class_name PlayerSave
extends RefCounted
## What a save holds of the player and the clock, the same on every map (docs/design/saves.md),
## and the player's own save, on F5. A map calls [method register] once its [Player] is in the
## tree, and [method unregister] as it leaves it.

const SECTIONS := ["clock", "player", "appearance", "inventory", "equipment", "recipes", "laps"]


## Registers [constant SECTIONS] with the SaveSystem, which hands over what a loaded save or a new
## game holds of them at once, and then gives the player what everybody has ([method Player.receive_kit]). [param save_player] and [param load_player] stand in for
## [method Player.save_state] and [method Player.load_state].
static func register(player: Player, save_player := player.save_state, load_player: Callable = player.load_state) -> void:
	var save_system := player.get_node_or_null(^"/root/SaveSystem")
	if save_system == null:
		return
	var clock := player.get_node_or_null(^"/root/GameClock")
	if clock != null:
		save_system.register_section("clock", clock.save_state, clock.load_state)
	save_system.register_section("player", save_player, load_player)
	save_system.register_section("appearance", player.appearance_state, player.load_appearance)
	save_system.register_section("inventory", player.inventory.to_dict, player.inventory.load_dict)
	save_system.register_section("equipment", player.equipment.to_dict, player.equipment.load_dict)
	save_system.register_section("recipes", player.recipe_book.to_dict, player.recipe_book.load_dict)
	save_system.register_section("laps", player.lap_times.to_dict, player.lap_times.load_dict)
	# After all of it is loaded: now, or later when the game loads another save.
	player.receive_kit()
	save_system.loaded.connect(player.receive_kit.unbind(1))


## Takes them away again; [param node] is any node in the tree.
static func unregister(node: Node) -> void:
	var save_system := node.get_node_or_null(^"/root/SaveSystem")
	if save_system != null:
		for section: String in SECTIONS:
			save_system.unregister_section(section)


## Saves the game and tells [param player] how it went. Outside a game session (a map run on its
## own, or in a test) it only says that saving is off. Returns whether it saved.
static func save_game(player: Player) -> bool:
	var save_system := player.get_node_or_null(^"/root/SaveSystem")
	if save_system == null or not save_system.session_active:
		player.show_message("Saving is off", "No game session", "Start the game from the main menu.",
				BvToasts.KIND_WARNING)
		return false
	var err: Error = save_system.save_game()
	if err == OK:
		var clock := player.get_node_or_null(^"/root/GameClock")
		player.show_message("Game saved", "Day %d, %s" % [clock.day, clock.format_time()] if clock != null else "")
	else:
		player.show_message("Save failed", error_string(err), "Try again, or quit and check the disk.",
				BvToasts.KIND_DANGER)
	return err == OK
