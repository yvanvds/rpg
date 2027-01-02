extends GutTest
## tools/town_families.py (#601): what it counts of the couples of a few small towns of its own, never of those of the game,
## whose families may change. It needs python3, and is skipped without.

const TOOL := "res://tools/town_families.py"
const SCRATCH := "user://test_town_families/"


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SCRATCH)


func after_all() -> void:
	for file in DirAccess.get_files_at(SCRATCH):
		DirAccess.remove_absolute(SCRATCH + file)
	DirAccess.remove_absolute(SCRATCH)


func before_each() -> void:
	if OS.execute("sh", ["-c", "command -v python3"]) != 0:
		pending("python3 is not available")


## The two of a couple; each is [pronouns, age, race] and as needed what else they have.
static func _couple(id: String, one: Array, other: Array) -> Array:
	var two: Array = []
	for i in 2:
		var who: Array = [one, other][i]
		var person := {"id": "%s_%d" % [id, i], "name": "%s %d" % [id.capitalize(), i], "pronouns": who[0], "age": who[1],
			"race": who[2], "partner": "%s_%d" % [id, 1 - i]}
		if who.size() > 3:
			person.merge(who[3])
		two.append(person)
	return two


static func _write(id: String, people: Array) -> void:
	var gone := func(person: Dictionary) -> bool: return person.has("how")
	var town := {"households": [{"people": people.filter(func(person: Dictionary) -> bool: return not gone.call(person)), "gone": people.filter(gone)}]}
	FileAccess.open(SCRATCH + id + ".json", FileAccess.WRITE).store_string(JSON.stringify(town))


## The exit code, and what it says with the spaces made single.
static func _run(arguments: Array) -> Array:
	var said: Array = []
	var code := OS.execute("python3", [ProjectSettings.globalize_path(TOOL), "--folder", ProjectSettings.globalize_path(SCRATCH)] + arguments, said, true)
	return [code, RegEx.create_from_string(" +").sub(said[0], " ", true)]


func test_it_counts_each_town_and_all_together() -> void:
	_write("ham", _couple("ash", ["he", 40, "human"], ["she", 36, "human"])
		+ _couple("birch", ["she", 50, "human"], ["he", 45, "human"])
		+ _couple("cedar", ["she", 30, "human"], ["she", 30, "gnome"])
		+ _couple("dogwood", ["he", 60, "human", {"how": "died", "years_ago": 15}], ["she", 64, "human"])
		+ [{"id": "alone", "name": "Alone", "pronouns": "they", "age": 30, "race": "human"}])
	_write("farport", _couple("elm", ["he", 70, "human"], ["he", 50, "human", {"half": "elf"}])
		+ _couple("fir", ["they", 30, "elf"], ["he", 20, "elf"])
		+ _couple("gorse", ["she", 33, "human"], ["he", 33, "human"]))
	var ran := _run([])
	assert_eq(ran[0], 0)
	for line: String in [
			" farport ham together",
			"couples 3 + 0 3 + 1 6 + 1",
			"of two women 0 + 0 1 + 0 1 + 0",
			"of two men 1 + 0 0 + 0 1 + 0",
			"with somebody who is they 1 + 0 0 + 0 1 + 0",
			"of a woman and a man 1 + 0 2 + 1 3 + 1",
			"of two peoples 1 + 0 1 + 0 2 + 0",
			"gap of 0 to 4 years 1 + 0 2 + 0 3 + 0",
			"gap of 5 to 10 years 1 + 0 1 + 0 2 + 0",
			"gap of 11 to 19 years 0 + 0 0 + 1 0 + 1",
			"gap of 20 years or more 1 + 0 0 + 0 1 + 0",
			"the woman is older 0 + 0 1 + 0 1 + 0",
			"the man is older 0 + 0 1 + 1 1 + 1",
			"a woman and a man, same age 1 + 0 0 + 0 1 + 0",
			" farport: Elm 0 (70, human) and Elm 1 (50, human and elf): 20 years",
			" ham: Dogwood 0 (75, human, died 15 years ago) and Dogwood 1 (64, human): 11 years"]:
		assert_string_contains(ran[1], "\n" + line + "\n")
	assert_false("Fir" in ran[1], "ten years isn't listed")

	var one := _run(["ham"])
	assert_eq(one[0], 0)
	assert_string_contains(one[1], "\n ham together\n")


func test_a_file_that_cannot_be_read_fails() -> void:
	var ran := _run(["nowhere"])
	assert_eq(ran[0], 1)
	assert_string_contains(ran[1], "nowhere.json can't be read")
