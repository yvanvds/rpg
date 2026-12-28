extends GutTest
## user:// per lane (#106; CLAUDE.md "### Parallel"). Parallel /work-issues
## lanes run the gates in separate worktrees at the same time, and nearly
## every test writes fixed paths under user:// (test saves, scratch dirs, the
## AI sandbox). project.godot sets no custom user dir, so on Linux user:// is
## $XDG_DATA_HOME/godot/app_userdata/<project name>, and each lane sets its own
## XDG_DATA_HOME. These tests check that Godot honours it: this run's own
## user://, and two Godot processes, one per lane, that must not see each
## other's file.

const PROBE := "res://tests/fixtures/user_data/probe.gd"
const SCRATCH := "user://test_user_data_isolation/"
const MARKER := "test_user_data_isolation_marker.txt"


func before_each() -> void:
	if OS.get_name() != "Linux":
		pending("XDG_DATA_HOME places user:// on Linux only")


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))


## Where Godot puts user:// for a given XDG_DATA_HOME and HOME: an absolute
## XDG_DATA_HOME wins, else $HOME/.local/share.
static func expected_user_dir(xdg_data_home: String, home: String) -> String:
	var base := xdg_data_home if xdg_data_home.is_absolute_path() else home.path_join(".local/share")
	return base.path_join("godot/app_userdata").path_join(str(ProjectSettings.get_setting("application/config/name")))


## Runs the probe in its own Godot process with XDG_DATA_HOME set to [param data_home];
## returns {code, user_dir, before, output}.
func _probe(data_home: String, label: String) -> Dictionary:
	var output := []
	var code := OS.execute("env", PackedStringArray(["XDG_DATA_HOME=" + data_home, OS.get_executable_path(),
		"--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", PROBE, "--", label, MARKER]),
		output, true)
	var text := "".join(output)
	var result := {"code": code, "user_dir": "", "before": null, "output": text}
	for line in text.split("\n"):
		if line.begins_with("USER_DIR="):
			result.user_dir = line.trim_prefix("USER_DIR=")
		elif line.begins_with("BEFORE="):
			result.before = line.trim_prefix("BEFORE=")
	return result


func test_user_dir_follows_xdg_data_home() -> void:
	# Under tools/run_tests.py, so in CI too, this is the shard's own
	# XDG_DATA_HOME; where that is unset, it is ~/.local/share.
	assert_false(ProjectSettings.get_setting("application/config/use_custom_user_dir", false),
		"project.godot sets no custom user dir (expected_user_dir assumes Godot's default layout)")
	assert_eq(OS.get_user_data_dir(),
		expected_user_dir(OS.get_environment("XDG_DATA_HOME"), OS.get_environment("HOME")))


func test_expected_user_dir_ignores_a_relative_xdg_data_home() -> void:
	assert_eq(expected_user_dir("/lanes/a", "/home/me"), "/lanes/a/godot/app_userdata/rpg")
	assert_eq(expected_user_dir("", "/home/me"), "/home/me/.local/share/godot/app_userdata/rpg")
	assert_eq(expected_user_dir("lanes/a", "/home/me"), "/home/me/.local/share/godot/app_userdata/rpg")


func test_a_file_lane_a_writes_to_user_dir_is_not_seen_in_lane_b() -> void:
	var lane_a := ProjectSettings.globalize_path(SCRATCH).path_join("lane-a")
	var lane_b := ProjectSettings.globalize_path(SCRATCH).path_join("lane-b")

	var a := _probe(lane_a, "written by lane a")
	assert_eq(a.code, 0, a.output)
	assert_eq(a.user_dir, expected_user_dir(lane_a, ""), "lane a's user:// is under its XDG_DATA_HOME")
	assert_eq(a.before, "", "lane a starts without the file")

	var b := _probe(lane_b, "written by lane b")
	assert_eq(b.code, 0, b.output)
	assert_eq(b.user_dir, expected_user_dir(lane_b, ""), "lane b's user:// is under its XDG_DATA_HOME")
	assert_eq(b.before, "", "lane b doesn't see the file lane a wrote")

	var a_again := _probe(lane_a, "written by lane a again")
	assert_eq(a_again.code, 0, a_again.output)
	assert_eq(a_again.before, "written by lane a", "lane a sees its own file, not lane b's")

	assert_eq(FileAccess.get_file_as_string(expected_user_dir(lane_b, "").path_join(MARKER)), "written by lane b")
	assert_false(FileAccess.file_exists("user://" + MARKER), "neither lane wrote to this run's user://")
