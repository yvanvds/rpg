extends GutTest
## No dead links in the docs (#248): every relative Markdown link in the
## project's documents points to a file that exists and, with a #heading, to a
## heading that file has; and every docs/ file a script or data file names
## exists. The index of docs/design/ and docs/DESIGN.md link to every concept
## file (#249).
##
## Links inside code (fences and `spans`) are not links, and are skipped. Only
## "# Heading" headings count, not underlined ones.

## Documents outside [constant DOC_DIRS].
const DOC_FILES: Array[String] = ["res://CLAUDE.md", "res://README.md", "res://CREDITS.md", "res://LICENSING.md"]
## Scanned recursively for .md files.
const DOC_DIRS: Array[String] = ["res://docs/", "res://design_system/"]
## Scanned recursively for files that name a document, in a comment or a string.
const SCRIPT_DIRS: Array[String] = [
	"res://scripts/", "res://tests/", "res://tools/", "res://scenes/", "res://data/", "res://asset_batches/",
]
const SCRIPT_EXTENSIONS: Array[String] = ["gd", "gdshader", "gdshaderinc", "py", "sh", "json"]
## Holds dead links on purpose, so the scans leave it out.
const FIXTURES := "res://tests/fixtures/doc_links/"

## A link's or an image's target, "](target)" or "](<target> "title")", or a
## reference's, "[name]: target" at the start of a line.
const LINK := "\\]\\(\\s*(?|<([^>\\n]*)>|((?:[^\\s()]|\\([^\\s()]*\\))+))(?:\\s+(?:\"[^\"]*\"|'[^']*'))?\\s*\\)" \
		+ "|(?m:^) {0,3}\\[[^\\]\\n]+\\]:[ \\t]*<?([^\\s>]+)"
## Another site, or another scheme such as mailto:.
const EXTERNAL := "^(?:[A-Za-z][A-Za-z0-9+.-]*:|//)"
const FENCE := "^\\s*(`{3,}|~{3,})"
## A code span, which can't run past the end of its paragraph.
const CODE_SPAN := "(?<!`)(`+)(?!`)(?:[^\\n]|\\n(?![ \\t]*\\n))+?(?<!`)\\1(?!`)"
const HEADING := "^ {0,3}#{1,6}[ \\t]+(.*?)(?:[ \\t]+#+)?[ \\t]*$"
## A document's path from the repo root.
const MENTION := "(?<![\\w/.-])(?:res://)?(docs/[\\w./-]*\\.md)\\b"

## The anchors of each file already read, by its path.
static var _anchors := {}


## The dead links in the Markdown file at [param path], as "line N: target
## (why)" strings.
static func dead_links(path: String) -> PackedStringArray:
	var found := PackedStringArray()
	var external := RegEx.create_from_string(EXTERNAL)
	var text := _without_code(FileAccess.get_file_as_string(path))
	for link in RegEx.create_from_string(LINK).search_all(text):
		var target := link.get_string(1) + link.get_string(2)
		if external.search(target):
			continue
		var why := _why_dead(path, target)
		if why != "":
			found.append("line %d: %s (%s)" % [_line_of(text, link.get_start()), target, why])
	return found


## Why [param target], a relative link in the file at [param path], leads
## nowhere, or "" when it leads somewhere.
static func _why_dead(path: String, target: String) -> String:
	var file := target.get_slice("#", 0).uri_decode()
	var to := path
	if file.begins_with("/"):
		to = ("res:/" + file).simplify_path()
	elif file != "":
		to = path.get_base_dir().path_join(file).simplify_path()
	if to.begins_with("res://.."):
		return "outside the repo"
	if not FileAccess.file_exists(to):
		return "" if DirAccess.dir_exists_absolute(to) else "no such file"
	if not target.contains("#") or to.get_extension() != "md":
		return ""
	if not _anchors.has(to):
		_anchors[to] = heading_anchors(FileAccess.get_file_as_string(to))
	return "" if _anchors[to].has(target.get_slice("#", 1).uri_decode()) else "no such heading"


## The anchors GitHub gives the headings of the Markdown [param text]: the
## heading as shown, in lower case, without punctuation, with a hyphen for
## each space, and -1, -2… after one that is already taken.
static func heading_anchors(text: String) -> PackedStringArray:
	var heading := RegEx.create_from_string(HEADING)
	var link := RegEx.create_from_string("\\[([^\\]]*)\\]\\([^)]*\\)")
	var emphasis := RegEx.create_from_string("(?<!\\w)(_+)(?=\\S)(.+?)(?<=\\S)\\1(?!\\w)")
	var punctuation := RegEx.create_from_string("[^\\p{L}\\p{M}\\p{N}\\p{Pc} -]")
	var taken := {}
	for line in _without_fences(text).split("\n"):
		var found := heading.search(line)
		if not found:
			continue
		var shown := emphasis.sub(link.sub(found.get_string(1), "$1", true), "$2", true)
		var base := punctuation.sub(shown.to_lower(), "", true).replace(" ", "-")
		var anchor := base
		while taken.has(anchor):
			taken[base] += 1
			anchor = "%s-%d" % [base, taken[base]]
		taken[anchor] = 0
	return PackedStringArray(taken.keys())


## The documents the file at [param path] names that don't exist, as "line N:
## path" strings.
static func dead_mentions(path: String) -> PackedStringArray:
	var found := PackedStringArray()
	var text := FileAccess.get_file_as_string(path)
	for mention in RegEx.create_from_string(MENTION).search_all(text):
		var doc := mention.get_string(1)
		if not FileAccess.file_exists("res://" + doc):
			found.append("line %d: %s" % [_line_of(text, mention.get_start()), doc])
	return found


## [param text] with its code fences and code spans emptied, on the same lines.
static func _without_code(text: String) -> String:
	text = _without_fences(text)
	var kept := ""
	var from := 0
	for code in RegEx.create_from_string(CODE_SPAN).search_all(text):
		kept += text.substr(from, code.get_start() - from) + "\n".repeat(code.get_string().count("\n"))
		from = code.get_end()
	return kept + text.substr(from)


static func _without_fences(text: String) -> String:
	var fence := RegEx.create_from_string(FENCE)
	var lines := text.split("\n")
	var open := ""
	for i in lines.size():
		var found := fence.search(lines[i])
		var mark := found.get_string(1) if found else ""
		if open == "":
			open = mark
			if open == "":
				continue
		elif mark.begins_with(open) and lines[i].strip_edges() == mark:
			open = ""
		lines[i] = ""
	return "\n".join(lines)


static func _line_of(text: String, position: int) -> int:
	return text.substr(0, position).count("\n") + 1


## The files under [param dirs] (recursively) with one of [param extensions].
static func files_in(dirs: Array[String], extensions: Array[String]) -> Array[String]:
	var found: Array[String] = []
	for dir in dirs:
		if dir == FIXTURES:
			continue
		for file in DirAccess.get_files_at(dir):
			if file.get_extension() in extensions:
				found.append(dir + file)
		var subs: Array[String] = []
		for sub in DirAccess.get_directories_at(dir):
			subs.append(dir + sub + "/")
		found.append_array(files_in(subs, extensions))
	return found


## What [param check] finds in each of [param files], as "path: …" strings.
static func scan(files: Array[String], check: Callable) -> PackedStringArray:
	var found := PackedStringArray()
	for path in files:
		for problem: String in check.call(path):
			found.append("%s: %s" % [path.trim_prefix("res://"), problem])
	return found


func test_the_docs_have_no_dead_links() -> void:
	var files := DOC_FILES + files_in(DOC_DIRS, ["md"])
	for path in DOC_FILES + ["res://docs/DESIGN.md", "res://docs/design/README.md", "res://design_system/README.md"]:
		assert_true(FileAccess.file_exists(path), "%s exists" % path)
		assert_has(files, path)
	assert_eq("\n".join(scan(files, dead_links)), "", "every link leads to a file and a heading that exist")


func test_the_index_and_the_overview_link_to_every_concept_file() -> void:
	var index := FileAccess.get_file_as_string("res://docs/design/README.md")
	var overview := FileAccess.get_file_as_string("res://docs/DESIGN.md")
	var files := files_in(["res://docs/design/"], ["md"])
	assert_has(files, "res://docs/design/runtime-ai.md")
	for path in files:
		var file := path.get_file()
		if file == "README.md":
			continue
		assert_string_contains(index, "| [`%s`](%s) |" % [file, file])
		assert_string_contains(overview, "](design/%s" % file)


func test_the_docs_that_scripts_name_exist() -> void:
	var files := files_in(SCRIPT_DIRS, SCRIPT_EXTENSIONS)
	for path in ["res://scripts/world/world_data.gd", "res://tests/test_doc_links.gd", "res://tools/run_tests.py"]:
		assert_has(files, path)
	assert_does_not_have(files, FIXTURES + "names_docs.gd")
	assert_eq("\n".join(scan(files, dead_mentions)), "", "every docs/ file a script names exists")


func test_catches_a_dead_link_and_a_dead_anchor() -> void:
	assert_eq(dead_links(FIXTURES + "dead.md"), PackedStringArray([
		"line 5: no_such_file.md (no such file)",
		"line 6: target.md#no-such-heading (no such heading)",
		"line 7: #not-here (no such heading)",
		"line 8: no_such_image.png (no such file)",
		"line 9: target.md#Two-Words (no such heading)",
		"line 11: no_such_dir/target.md (no such file)",
		"line 13: ../../../../outside.md (outside the repo)",
		"line 15: no_such_reference.md (no such file)",
		"line 21: target.md#in-a-fence (no such heading)",
	]))


func test_passes_live_links_and_ignores_code_and_other_sites() -> void:
	assert_eq(dead_links(FIXTURES + "live.md"), PackedStringArray())


func test_heading_anchors_follow_githubs_rules() -> void:
	assert_eq(heading_anchors(FileAccess.get_file_as_string(FIXTURES + "target.md")), PackedStringArray([
		"target",
		"two-words",
		"knowledge-events-and-the-law",
		"the-look-fixed-226",
		"16--16-km-not-8",
		"a-link-and-code_name",
		"stressed-words",
		"café-au-lait",
		"closed",
		"twice",
		"twice-1",
		"twice-2",
	]))


func test_catches_a_script_that_names_a_missing_doc() -> void:
	# The fixture's missing files, put together here so that this script does
	# not name them itself.
	assert_eq(dead_mentions(FIXTURES + "names_docs.gd"), PackedStringArray([
		"line 4: docs/" + "no_such_doc.md",
		"line 7: docs/" + "design/no-such-concept.md",
	]))
