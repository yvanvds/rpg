extends GutTest
## What somebody wrote by hand (#546; docs/design/plots.md, "What is written"): no two letters and no two lines alike, and the same each time; it knows how large it is before it is made, so that no word runs over the edge
## of its board; and its mesh is made only in the main thread, when it comes into the world (#526).

const BRACK := "NO FISH\nTHAT MOVES"


func _words(text: String, hand: String, stuff := "chalk") -> HandWords:
	var words := HandWords.new()
	words.text = text
	words.hand = hand
	words.stuff = stuff
	words.high = 0.06
	return words


func test_every_hand_writes_every_letter_and_no_two_are_alike() -> void:
	for hand: String in HandWords.HANDS:
		var laid := HandWords.lay("EEEE\nEEEE", hand)
		assert_eq(laid, HandWords.lay("EEEE\nEEEE", hand), "the same each time")
		assert_ne(laid, HandWords.lay("EEEE\nEEEE", hand, false, 1), "but not when it is written again")
		var large := {}
		var turned := {}
		var high := {}
		for one: Array in laid.letters:
			var lies: Transform2D = one[1]
			large[snappedf(lies.y.length(), 0.0001)] = true
			turned[snappedf(lies.get_rotation(), 0.0001)] = true
			high[snappedf(lies.origin.y, 0.0001)] = true
		for seen: Dictionary in [large, turned, high]:
			assert_gt(seen.size(), 6, hand)
		for letter in HandWords.LETTERS.replace(" ", ""):
			assert_gt(HandWords.size_of(letter, hand).x, 0.0, "%s writes %s" % [hand, letter])


func test_the_letters_stay_within_the_size_that_is_said() -> void:
	for hand: String in HandWords.HANDS:
		var words := _words(BRACK, hand, "ink")
		add_child_autofree(words)
		var size := HandWords.size_of(BRACK, hand, 0.06)
		# What is drawn is larger only by what stays free round each letter on its sheet.
		var free := 2.0 * 0.06 * 0.3
		assert_between(words.get_aabb().size.x, size.x, size.x + free, hand)
		assert_between(words.get_aabb().size.y, size.y, size.y + free, hand)
		assert_almost_eq(words.get_aabb().get_center(), Vector3.ZERO, Vector3.ONE * 0.01, hand)


func test_words_that_run_over_their_board_are_refused() -> void:
	var size := HandWords.size_of(BRACK, "neat", 0.06) + Vector2.ONE * 2.0 * HandWords.MARGIN * 0.06
	assert_eq(HandWords.problem_of(BRACK, "neat", size + Vector2.ONE * 0.001, 0.06), "")
	for short: Vector2 in [Vector2(0.01, 0.0), Vector2(0.0, 0.01)]:
		assert_string_contains(HandWords.problem_of(BRACK, "neat", size - short, 0.06), "NO FISH / THAT MOVES")
	assert_string_contains(HandWords.problem_of("x", "nobody", Vector2.ONE), "nobody")
	assert_string_contains(HandWords.problem_of("fish€", "neat", Vector2.ONE), "€")
	# And what is engraved or printed.
	assert_eq(CutWords.problem_of("No. 9", Vector2(0.4, 0.1), 0.05), "")
	assert_string_contains(CutWords.problem_of("THE MAYOR OF IT ALL", Vector2(0.4, 0.1), 0.05), "THE MAYOR OF IT ALL")
	assert_string_contains(CutWords.problem_of("No. 9", Vector2(0.4, 0.04), 0.05), "No. 9")


func test_it_is_made_when_it_comes_into_the_world() -> void:
	var words := _words("OPEN", "quick")
	assert_null(words.mesh, "nothing for another thread to make")
	add_child_autofree(words)
	assert_not_null(words.mesh)
	assert_eq(words.mesh.get_surface_count(), 1)
	# Four letters, and where the slate was wiped under them.
	assert_eq(words.mesh.surface_get_array_index_len(0), 5 * 6)
	var painted := _words("OPEN", "quick", "paint")
	add_child_autofree(painted)
	assert_eq(painted.mesh.surface_get_array_index_len(0), 4 * 6, "a board wasn't wiped")
	var again := _words("SHUT", "quick")
	add_child_autofree(again)
	assert_same(again.material_override, words.material_override, "all in one hand and stuff have one material")
	var nothing := _words("", "quick")
	add_child_autofree(nothing)
	assert_null(nothing.mesh)
