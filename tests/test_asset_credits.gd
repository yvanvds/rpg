extends GutTest
## Every asset pack under res://assets/ is credited and keeps its licence file
## (CLAUDE.md, "Asset licensing").

const ASSETS_DIR := "res://assets/"
const LICENCE_FILES: Array[String] = ["LICENSE.txt", "License.txt", "LICENSE", "LICENSE.md"]
## Licences that allow redistribution, as they appear in a pack's licence file.
const ALLOWED_LICENCES: Array[String] = ["Creative Commons Zero", "CC0", "CC-BY", "CC BY"]


func _pack_dirs() -> PackedStringArray:
	return DirAccess.get_directories_at(ASSETS_DIR)


func test_there_are_asset_packs() -> void:
	assert_gt(_pack_dirs().size(), 0)


func test_no_loose_files_outside_a_pack() -> void:
	for file in DirAccess.get_files_at(ASSETS_DIR):
		fail_test("res://assets/%s is not inside a pack folder" % file)
	pass_test("checked")


func test_every_pack_has_a_credits_row() -> void:
	var credits := FileAccess.get_file_as_string("res://CREDITS.md")
	assert_ne(credits, "", "CREDITS.md is readable")
	for pack in _pack_dirs():
		var row := ""
		for line in credits.split("\n"):
			if line.begins_with("|") and line.contains("`assets/%s/`" % pack):
				row = line
		assert_ne(row, "", "CREDITS.md has a row for assets/%s/" % pack)
		var allowed := false
		for licence in ["CC0", "CC-BY"]:
			allowed = allowed or row.contains(licence)
		assert_true(allowed, "assets/%s/ is credited as CC0 or CC-BY" % pack)


func test_every_pack_keeps_a_redistributable_licence_file() -> void:
	for pack in _pack_dirs():
		var text := ""
		for name in LICENCE_FILES:
			var path := ASSETS_DIR + pack + "/" + name
			if FileAccess.file_exists(path):
				text = FileAccess.get_file_as_string(path)
		assert_ne(text, "", "assets/%s/ has a licence file" % pack)
		var allowed := false
		for licence in ALLOWED_LICENCES:
			allowed = allowed or text.contains(licence)
		assert_true(allowed, "assets/%s/ licence file names CC0 or CC-BY" % pack)
