extends GutTest
## The unattended vast.ai sessions of the AI asset pipeline (#86;
## docs/ASSET_PIPELINE.md): vast_session.py's dry run and its refusal without
## a budget and a duration, or on too little credit (#105); its up, status and down against fake_vast.py (a
## stand-in for vast.ai's CLI, ssh and scp), with a machine that fails its
## checks, one whose dead-man switch does not arm, an error mid-way and a
## budget too small; destroying without the CLI's confirmation prompt, and
## failing loudly when an instance outlives its destroy (#157); the dead-man switch (deadman.sh) against a fake curl; and
## the machine checks (instance_check.sh, memcheck.sh) against a fake
## nvidia-smi and md5sum. Nothing here needs an account, a key or money.

const SESSION := "res://tools/asset_pipeline/vast_session.py"
const FAKE := "res://tools/asset_pipeline/fake_vast.py"
const DEADMAN := "res://tools/asset_pipeline/deadman.sh"
const MEMCHECK := "res://tools/asset_pipeline/memcheck.sh"
const CHECK := "res://tools/asset_pipeline/instance_check.sh"
const SCRATCH := "user://test_vast_session/"
## A stand-in API key: it must never appear in the output or a file.
const KEY := "sekrit-test-key-0123456789"


func before_each() -> void:
	if OS.get_name() == "Windows":
		pending("the pipeline runs on Linux")
	DirAccess.make_dir_recursive_absolute(_scratch(""))


func after_each() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))


func _scratch(path: String) -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join(path)


func _write(path: String, text: String, executable: bool = false) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	if executable:
		OS.execute("chmod", PackedStringArray(["+x", path]))


## Runs [argv] under env with [env] (NAME=value strings, and "-u", NAME
## pairs to unset); returns [exit code, combined output].
func _run(env: Array, argv: Array) -> Array:
	var args := PackedStringArray()
	var i := 0
	while i < env.size():
		if env[i] == "-u":
			args.append("-u")
			args.append(env[i + 1])
			i += 1
		i += 1
	for item: String in env:
		if item != "-u" and item.contains("="):
			args.append(item)
	for item: String in argv:
		args.append(item)
	var output := []
	var code := OS.execute("env", args, output, true)
	return [code, "".join(output)]


## The environment that points vast_session.py at fake_vast.py.
func _fake_env(extra: Array = []) -> Array:
	var fake := "python3 -I " + ProjectSettings.globalize_path(FAKE)
	return ["FAKE_VAST_DIR=" + _scratch("fake"), "RPG_VAST_STATE=" + _scratch("state"),
		"RPG_VASTAI=%s vastai" % fake, "RPG_SSH=%s ssh" % fake, "RPG_SCP=%s scp" % fake,
		"RPG_VAST_POLL=0", "VAST_API_KEY=" + KEY] + extra


func _session(env: Array, args: Array) -> Variant:
	var result := _run(env, ["python3", "-I", ProjectSettings.globalize_path(SESSION)] + args)
	if result[0] == 127:
		return null
	return result


## The fake's instances still there.
func _instances() -> Array:
	var text := FileAccess.get_file_as_string(_scratch("fake/instances.json"))
	if text.is_empty():
		return []
	return JSON.parse_string(text)["instances"]


## The fake's calls, as argv arrays.
func _calls() -> Array:
	var calls := []
	for line in FileAccess.get_file_as_string(_scratch("fake/calls.jsonl")).split("\n", false):
		calls.append(JSON.parse_string(line))
	return calls


func _destroyed() -> Array:
	var ids := []
	for call: Array in _calls():
		if call.slice(0, 3) == ["vastai", "destroy", "instance"]:
			ids.append(int(call[3]))
	return ids


## Every destroy the tool asked for skips the CLI's confirmation prompt
## (#157), and there was at least one.
func _assert_every_destroy_says_yes() -> void:
	var destroys := 0
	for call: Array in _calls():
		if call.slice(0, 3) == ["vastai", "destroy", "instance"]:
			destroys += 1
			assert_true(call.has("-y"), "destroy without -y: %s" % [call])
	assert_gt(destroys, 0, "something was destroyed")


func _assert_no_key_anywhere(output: String) -> void:
	assert_false(output.contains(KEY), "the API key is never printed")
	for dir in [_scratch("state"), _scratch("fake")]:
		var found := []
		OS.execute("grep", PackedStringArray(["-rl", KEY, dir]), found)
		assert_eq("".join(found).strip_edges(), "", "the API key is in no file the tool writes")


func test_dry_run_prints_the_filters_the_price_cap_the_steps_and_the_dead_man_switch() -> void:
	# No CLI and no key: a missing command and an empty HOME.
	var result: Variant = _session(["RPG_VASTAI=/nonexistent/vastai", "HOME=" + _scratch("home"),
		"-u", "VAST_API_KEY", "-u", "XDG_CONFIG_HOME"], ["--dry-run", "up", "--budget", "5", "--max-hours", "4"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	var text: String = result[1]
	assert_string_contains(text, "dry run: no vastai CLI or API key needed, nothing rented")
	assert_string_contains(text, "budget: $5.00 over at most 4 h")
	assert_string_contains(text, "price cap: $1.250/h")
	assert_string_contains(text, "plus downloading 80 GB and uploading 10 GB")
	assert_string_contains(text, "credit floor: the account's credit must be at least $5.00 (the larger of "
		+ "--min-credit $5.00 and the budget)")
	assert_string_contains(text, "GPU one of 4090, L40S, A6000, A100, H100")
	assert_string_contains(text, "never a 50-series card")
	for term in ["compute_cap>=700", "compute_cap<=900", "num_gpus=1", "reliability>=0.99", "disk_space>=170",
			"inet_down>=1000", "verified=true", "dph<=1.250"]:
		assert_string_contains(text, term)
	assert_string_contains(text, "--image vastai/pytorch:cuda-12.4.1-auto --disk 170 --ssh")
	assert_string_contains(text, "instance_check.sh --gpu MODEL --min-vram-mb 23000 --min-disk-gb 150")
	assert_string_contains(text, "at most 3 machines")
	assert_string_contains(text, "Ctrl-C: destroy what it rented")
	assert_string_contains(text, "destroying: vastai destroy instance ID -y --raw (up to 3 times)")
	assert_string_contains(text, "dry run; nothing rented.")
	assert_false(DirAccess.dir_exists_absolute(_scratch("home/.cache")), "a dry run writes nothing")


func test_the_dry_run_prints_the_dead_man_switch_command_and_it_is_deadman_sh() -> void:
	var result: Variant = _session([], ["up", "--dry-run", "--budget", "1", "--max-hours", "0.25"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	var regex := RegEx.create_from_string(
		"(?m)^  echo (\\S+) \\| base64 -d \\| gunzip > /root/rpg_deadman.sh && \\(nohup sh /root/rpg_deadman.sh (\\d+) ")
	var found := regex.search(result[1])
	assert_not_null(found, "the dry run prints the on-start command: " + result[1])
	if found == null:
		return
	var deadline := int(found.get_string(2))
	var now := int(Time.get_unix_time_from_system())
	assert_almost_eq(deadline, now + 900, 60, "the deadline is now + --max-hours")
	var script := _scratch("deadman_from_onstart.sh")
	var decode := []
	OS.execute("sh", PackedStringArray(["-c", "echo %s | base64 -d | gunzip > '%s' && sh -n '%s'" % [
		found.get_string(1), script, script]]), decode, true)
	var text := FileAccess.get_file_as_string(script)
	assert_true(text.begins_with("#!/bin/sh\n"), "the on-start command carries deadman.sh: " + "".join(decode))
	assert_string_contains(text, "-X DELETE -H \"@$auth\" \"$api/instances/$id/\"")
	assert_false(text.contains("\n#"), "without its comments, to keep the on-start command short")
	assert_lt(found.get_string(1).length(), 3000, "the on-start command stays short")


func test_up_refuses_without_a_budget_and_a_duration() -> void:
	for args: Array in [["up"], ["up", "--budget", "5"], ["up", "--max-hours", "4"],
			["--dry-run", "up", "--max-hours", "4"], ["up", "--budget", "0", "--max-hours", "4"]]:
		var result: Variant = _session(_fake_env(), args)
		if result == null:
			pending("python3 is not available")
			return
		assert_eq(result[0], 2, "%s exits 2: %s" % [args, result[1]])
		assert_string_contains(result[1], "nothing rented")
	var missing: Variant = _session(_fake_env(), ["up", "--budget", "5"])
	assert_string_contains(missing[1], "up needs --max-hours H: the budget and the duration the owner approved")
	assert_false(FileAccess.file_exists(_scratch("fake/calls.jsonl")), "nothing was asked of vast.ai")


func test_up_without_a_key_rents_nothing() -> void:
	var env := _fake_env(["HOME=" + _scratch("home"), "-u", "VAST_API_KEY", "-u", "XDG_CONFIG_HOME"])
	env.erase("VAST_API_KEY=" + KEY)
	var result: Variant = _session(env, ["up", "--budget", "5", "--max-hours", "4"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "no vast.ai API key")
	assert_false(FileAccess.file_exists(_scratch("fake/calls.jsonl")), "nothing was asked of vast.ai")


## The calls up made that search or rent.
func _searched_or_rented() -> Array:
	var found := []
	for call: Array in _calls():
		if call.slice(0, 3) in [["vastai", "search", "offers"], ["vastai", "create", "instance"]]:
			found.append(call)
	return found


func test_up_refuses_on_too_little_credit_or_credit_it_cannot_read() -> void:
	var cases := [
		[["FAKE_CREDIT=4.99"], ["--budget", "1"], "the account's credit is $4.99, below the $5.00 floor: $5.00 is needed"],
		[["FAKE_CREDIT=7.50"], ["--budget", "10"], "the account's credit is $7.50, below the session's $10.00 budget: $10.00 is needed"],
		[["FAKE_CREDIT=fail"], ["--budget", "5"], "could not read the account's credit (`vastai show user` failed"],
		[["FAKE_CREDIT=none"], ["--budget", "5"], "could not read the account's credit (`vastai show user` gave no credit"],
		[["FAKE_CREDIT=3"], ["--budget", "2", "--min-credit", "4"], "the account's credit is $3.00, below the $4.00 floor"],
	]
	for c: Array in cases:
		after_each()
		DirAccess.make_dir_recursive_absolute(_scratch(""))
		var result: Variant = _session(_fake_env(c[0]), ["up", "--max-hours", "4"] + c[1])
		if result == null:
			pending("python3 is not available")
			return
		assert_eq(result[0], 1, "%s exits 1: %s" % [c, result[1]])
		assert_string_contains(result[1], c[2])
		assert_string_contains(result[1], "nothing rented")
		if not c[0][0].ends_with("fail") and not c[0][0].ends_with("none"):
			assert_string_contains(result[1], "Ask the owner to top up the vast.ai account first")
		assert_eq(_searched_or_rented(), [], "%s: no offer searched, nothing rented" % [c])
		assert_eq(_instances(), [])


func test_up_proceeds_with_enough_credit() -> void:
	# Exactly the floor and the budget; and below $5 when --min-credit allows it.
	for c: Array in [[["FAKE_CREDIT=5"], ["--budget", "5"]],
			[["FAKE_CREDIT=3"], ["--budget", "2", "--min-credit", "0"]]]:
		after_each()
		DirAccess.make_dir_recursive_absolute(_scratch(""))
		var result: Variant = _session(_fake_env(c[0]), ["up", "--max-hours", "4"] + c[1])
		if result == null:
			pending("python3 is not available")
			return
		assert_eq(result[0], 0, "%s: %s" % [c, result[1]])
		assert_string_contains(result[1], "SSH port: 20001")
		assert_eq(_instances().size(), 1)


func test_up_refuses_a_negative_credit_floor() -> void:
	var result: Variant = _session(_fake_env(), ["up", "--budget", "5", "--max-hours", "4", "--min-credit", "-1"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 2, result[1])
	assert_string_contains(result[1], "--min-credit can't be below 0; nothing rented")
	assert_false(FileAccess.file_exists(_scratch("fake/calls.jsonl")), "nothing was asked of vast.ai")


func test_up_destroys_a_machine_that_fails_its_checks_and_rents_the_next_then_status_and_down() -> void:
	var result: Variant = _session(_fake_env(["FAKE_CHECK_FAIL=1"]), ["up", "--budget", "5", "--max-hours", "4"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	var text: String = result[1]
	# The cheapest estimate on the list: not the 5090 or 3090 (not on it),
	# nor the H100 (over the budget).
	assert_string_contains(text, "6 offers found, 3 on the GPU list and within the $5.00 left of the budget")
	assert_string_contains(text, "renting offer 103: RTX 4090")
	assert_string_contains(text, "check: FAILED: memory")
	assert_string_contains(text, "destroying instance 1001: it failed the machine checks")
	assert_string_contains(text, "renting offer 101: RTX 4090")
	assert_string_contains(text, "SSH host: ssh.fake.invalid")
	assert_string_contains(text, "SSH port: 20002")
	assert_string_contains(text, "armed: destroys instance 1002")
	assert_eq(_destroyed(), [1001])
	var left := _instances()
	assert_eq(left.size(), 1)
	assert_eq(left[0]["label"], "rpg-asset-pipeline")
	assert_eq(left[0]["image"], "vastai/pytorch:cuda-12.4.1-auto")
	assert_string_contains(left[0]["onstart"], "nohup sh /root/rpg_deadman.sh ")
	for call: Array in _calls():
		assert_false(call.has("--api-key"), "the key is never passed on a command line")

	var status: Variant = _session(_fake_env(), ["status"])
	assert_eq(status[0], 0, status[1])
	assert_string_contains(status[1], "instance 1002: RTX 4090, running, $0.420/h")
	assert_string_contains(status[1], "so far")
	assert_string_contains(status[1], "dead-man deadline")
	var again: Variant = _session(_fake_env(), ["up", "--budget", "5", "--max-hours", "4"])
	assert_eq(again[0], 1, "a second up refuses while one runs")
	assert_string_contains(again[1], "is already there (1002)")

	var down: Variant = _session(_fake_env(), ["down"])
	assert_eq(down[0], 0, down[1])
	assert_string_contains(down[1], "destroyed: 1002; vast.ai no longer lists them")
	assert_eq(_instances(), [])
	var twice: Variant = _session(_fake_env(), ["down"])
	assert_eq(twice[0], 0, "down is idempotent")
	assert_string_contains(twice[1], "nothing to destroy")
	_assert_every_destroy_says_yes()
	_assert_no_key_anywhere(text + status[1] + down[1])


## The weights (59 GB) and the environment (20 GB) count in full on a host
## that charges for bandwidth (#196): 4 h at $1 plus 80 GB at $0.014 is $5.15
## with the upload, over the budget, where 60 GB would have fitted.
func test_up_refuses_an_offer_whose_download_does_not_fit_the_budget() -> void:
	_write(_scratch("offers.json"), JSON.stringify([{"id": 101, "machine_id": 1, "gpu_name": "RTX 4090",
		"num_gpus": 1, "dph_total": 1.0, "reliability": 0.995, "inet_down": 2000, "inet_down_cost": 0.014,
		"inet_up_cost": 0.003}]))
	var result: Variant = _session(_fake_env(["FAKE_OFFERS=" + _scratch("offers.json")]),
		["up", "--budget", "5", "--max-hours", "4"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "1 offers found, 0 on the GPU list and within the $5.00 left of the budget")
	assert_string_contains(result[1], "no offer fits; nothing more rented")
	assert_eq(_instances(), [], "nothing was rented")


func test_up_gives_up_after_three_failed_machines_and_leaves_nothing_running() -> void:
	var result: Variant = _session(_fake_env(["FAKE_CHECK_FAIL=1,2,3"]), ["up", "--budget", "5", "--max-hours", "4"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 1, result[1])
	assert_eq(_destroyed(), [1001, 1002, 1003])
	assert_eq(_instances(), [], "nothing is left running")
	assert_string_contains(result[1], "after 3 machine(s); nothing left running")
	_assert_every_destroy_says_yes()


func test_up_destroys_a_machine_whose_dead_man_switch_does_not_arm() -> void:
	var result: Variant = _session(_fake_env(["FAKE_UNARMED=1,2,3"]), ["up", "--budget", "5", "--max-hours", "4"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "the dead-man switch is not armed")
	assert_eq(_instances(), [], "no instance is left without its switch")


func test_up_destroys_a_machine_the_cli_fails_on_and_tries_the_next() -> void:
	var result: Variant = _session(_fake_env(["FAKE_SHOW_FAIL=1"]), ["up", "--budget", "5", "--max-hours", "4"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "destroying instance 1001: `vastai show instance` failed")
	assert_eq(_destroyed(), [1001])
	assert_eq(_instances().size(), 1, "the next machine is up")


func test_up_destroys_what_it_rented_on_an_error_in_the_tool_itself() -> void:
	var result: Variant = _session(_fake_env(["FAKE_SHOW_GARBLED=1"]), ["up", "--budget", "5", "--max-hours", "4"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "error: ")
	assert_string_contains(result[1], "destroying instance 1001: up stopped (error: ")
	assert_eq(_destroyed(), [1001])
	assert_eq(_instances(), [], "nothing is left running")


func test_up_destroys_what_it_rented_when_it_is_killed() -> void:
	# The fake's machine check sends up a SIGTERM.
	var result: Variant = _session(_fake_env(["FAKE_KILL_IN_CHECK=1"]), ["up", "--budget", "5", "--max-hours", "4"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 130, result[1])
	assert_true(FileAccess.file_exists(_scratch("fake/killed_in_check")), "it was killed during the machine check")
	assert_string_contains(result[1], "interrupted")
	assert_string_contains(result[1], "destroying instance 1001: up stopped (interrupted)")
	assert_eq(_destroyed(), [1001])
	assert_eq(_instances(), [], "nothing is left running")
	_assert_every_destroy_says_yes()


func test_up_rents_nothing_when_no_offer_fits_the_budget() -> void:
	var result: Variant = _session(_fake_env(), ["up", "--budget", "0.5", "--max-hours", "4"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "0 on the GPU list and within the $0.50 left of the budget")
	assert_eq(_destroyed(), [])
	assert_eq(_instances(), [])


func test_status_warns_about_a_stopped_instance() -> void:
	_write(_scratch("fake/instances.json"), JSON.stringify({"next": 2, "instances": [{"id": 1001, "n": 1,
		"label": "rpg-asset-pipeline", "gpu_name": "RTX 4090", "dph_total": 0.4, "actual_status": "exited",
		"intended_status": "stopped", "start_date": Time.get_unix_time_from_system() - 3600}]}))
	var result: Variant = _session(_fake_env(), ["status"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "up 1 h 00 min, about $0.40 so far")
	assert_string_contains(result[1], "is stopped, and a stopped instance still bills its disk")


# --- destroying (#157) -----------------------------------------------------------

## Rents one instance through the fake (up succeeds) and returns up's result.
func _rent_one() -> Variant:
	return _session(_fake_env(), ["up", "--budget", "5", "--max-hours", "4"])


## The fake's instances.json still names [id].
func _still_there(id: int) -> bool:
	for inst: Dictionary in _instances():
		if int(inst["id"]) == id:
			return true
	return false


func test_the_fake_cli_asks_to_confirm_a_destroy_and_aborts_on_eof_like_vastai_1_14() -> void:
	# What the owner's CLI did in #153: the bug this guards against.
	if _rent_one() == null:
		pending("python3 is not available")
		return
	var fake := ProjectSettings.globalize_path(FAKE)
	var asked := _run(["FAKE_VAST_DIR=" + _scratch("fake")], ["sh", "-c",
		"exec python3 -I '%s' vastai destroy instance 1001 --raw < /dev/null" % fake])
	assert_eq(asked[0], 0, "it aborts with exit code 0, as 1.14.0 does")
	assert_string_contains(asked[1], "[y/N]")
	assert_string_contains(asked[1], "Aborted.")
	assert_true(_still_there(1001), "nothing destroyed without -y")
	var yes := _run(["FAKE_VAST_DIR=" + _scratch("fake")], ["sh", "-c",
		"exec python3 -I '%s' vastai destroy instance 1001 -y --raw < /dev/null" % fake])
	assert_eq(yes[0], 0, yes[1])
	assert_eq(yes[1].strip_edges(), "", "with -y and --raw it prints nothing")
	assert_false(_still_there(1001), "destroyed with -y")


func test_down_destroys_without_the_cli_prompt() -> void:
	if _rent_one() == null:
		pending("python3 is not available")
		return
	var down: Variant = _session(_fake_env(), ["down"])
	assert_eq(down[0], 0, down[1])
	assert_string_contains(down[1], "destroyed: 1001; vast.ai no longer lists them")
	assert_eq(_instances(), [])
	assert_eq(_destroyed(), [1001], "one destroy was enough")
	_assert_every_destroy_says_yes()
	assert_false(FileAccess.file_exists(_scratch("state/session.json")), "the state is cleared")


func test_down_fails_loudly_when_vast_ai_still_lists_the_instance() -> void:
	if _rent_one() == null:
		pending("python3 is not available")
		return
	var down: Variant = _session(_fake_env(["FAKE_DESTROY_IGNORED=1", "RPG_VAST_DOWN_TIMEOUT=1"]), ["down"])
	assert_eq(down[0], 1, down[1])
	assert_string_contains(down[1], "ERROR: NOT DESTROYED: vast.ai still lists instance(s) 1001 after 3 tries")
	assert_string_contains(down[1], "destroy them by hand now: `vastai destroy instance ID -y`")
	assert_false(down[1].contains("destroyed: "), "it does not claim it destroyed anything")
	assert_eq(_destroyed(), [1001, 1001, 1001], "asked three times")
	_assert_every_destroy_says_yes()
	assert_true(_still_there(1001))
	assert_true(FileAccess.file_exists(_scratch("state/session.json")), "the state still names the instance")


func test_down_asks_again_after_a_cli_error() -> void:
	if _rent_one() == null:
		pending("python3 is not available")
		return
	var down: Variant = _session(_fake_env(["FAKE_DESTROY_FAIL_FIRST=1", "RPG_VAST_DOWN_TIMEOUT=5"]), ["down"])
	assert_eq(down[0], 0, down[1])
	assert_string_contains(down[1], "destroy, try 1 of 3: `vastai destroy instance` failed: error: 502 Bad Gateway")
	assert_string_contains(down[1], "destroyed: 1001; vast.ai no longer lists them")
	assert_eq(_destroyed(), [1001, 1001])
	assert_eq(_instances(), [])


func test_a_cli_that_asks_to_confirm_in_spite_of_yes_fails_down_at_once() -> void:
	if _rent_one() == null:
		pending("python3 is not available")
		return
	# A long timeout: it must not wait for it.
	var start := Time.get_ticks_msec()
	var down: Variant = _session(_fake_env(["FAKE_DESTROY_PROMPTS_ANYWAY=1", "RPG_VAST_DOWN_TIMEOUT=600"]), ["down"])
	assert_lt(Time.get_ticks_msec() - start, 60000, "it fails at once")
	assert_eq(down[0], 1, down[1])
	assert_string_contains(down[1], "`vastai destroy instance` asked for a confirmation and did nothing")
	assert_string_contains(down[1], "ERROR: NOT DESTROYED")
	assert_string_contains(down[1], "asked for a confirmation in spite of -y")
	assert_eq(_destroyed(), [1001])
	assert_true(_still_there(1001))


func test_down_does_not_take_an_error_answer_for_an_empty_list() -> void:
	if _rent_one() == null:
		pending("python3 is not available")
		return
	var down: Variant = _session(_fake_env(["FAKE_INSTANCES_ERROR=1"]), ["down"])
	assert_eq(down[0], 1, down[1])
	assert_string_contains(down[1], "`vastai show instances` gave no list of instances")
	assert_false(down[1].contains("nothing to destroy"))
	assert_true(FileAccess.file_exists(_scratch("state/session.json")), "the state still names the instance")


func test_up_fails_loudly_when_it_cannot_destroy_a_machine_that_failed_its_checks() -> void:
	var result: Variant = _session(_fake_env(["FAKE_CHECK_FAIL=1", "FAKE_DESTROY_IGNORED=1",
		"RPG_VAST_DOWN_TIMEOUT=1"]), ["up", "--budget", "5", "--max-hours", "4"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "destroying instance 1001: it failed the machine checks")
	assert_string_contains(result[1], "ERROR: NOT DESTROYED: vast.ai still lists instance(s) 1001")
	assert_false(result[1].contains("renting offer 101"), "no next machine while one is left running")
	assert_eq(_destroyed(), [1001, 1001, 1001])
	_assert_every_destroy_says_yes()


func test_up_fails_loudly_when_it_cannot_destroy_what_it_rented_on_an_error() -> void:
	var result: Variant = _session(_fake_env(["FAKE_SHOW_GARBLED=1", "FAKE_DESTROY_IGNORED=1",
		"RPG_VAST_DOWN_TIMEOUT=1"]), ["up", "--budget", "5", "--max-hours", "4"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "destroying instance 1001: up stopped (error: ")
	assert_string_contains(result[1], "ERROR: NOT DESTROYED: vast.ai still lists instance(s) 1001")
	assert_false(result[1].contains("instance 1001 is gone"))
	assert_true(FileAccess.file_exists(_scratch("state/session.json")), "the state still names the instance")
	_assert_every_destroy_says_yes()


func test_up_fails_loudly_when_it_cannot_destroy_what_it_rented_when_killed() -> void:
	var result: Variant = _session(_fake_env(["FAKE_KILL_IN_CHECK=1", "FAKE_DESTROY_IGNORED=1",
		"RPG_VAST_DOWN_TIMEOUT=1"]), ["up", "--budget", "5", "--max-hours", "4"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 130, result[1])
	assert_string_contains(result[1], "destroying instance 1001: up stopped (interrupted)")
	assert_string_contains(result[1], "ERROR: NOT DESTROYED: vast.ai still lists instance(s) 1001")
	_assert_every_destroy_says_yes()


## A fake curl that logs its arguments and answers [code].
func _fake_curl(code: String) -> String:
	var bin := _scratch("bin")
	_write(bin.path_join("curl"), "#!/bin/sh\necho \"$*\" >> \"%s\"\nprintf %s\n" % [
		_scratch("curl.log"), code], true)
	return bin


func _deadman(env: Array, deadline: int) -> Array:
	return _run(env + ["RPG_DEADMAN_DIR=" + _scratch("dm"), "RPG_DEADMAN_SLEEP=0.2", "RPG_DEADMAN_RETRY=0"],
		["sh", ProjectSettings.globalize_path(DEADMAN), str(deadline)])


func test_the_dead_man_switch_destroys_the_instance_at_its_deadline() -> void:
	var bin := _fake_curl("200")
	var now := int(Time.get_unix_time_from_system())
	var result := _deadman(["PATH=%s:/usr/bin:/bin" % bin, "CONTAINER_ID=4242", "CONTAINER_API_KEY=" + KEY], now + 2)
	assert_eq(result[0], 0, result[1])
	var log := FileAccess.get_file_as_string(_scratch("dm/rpg-deadman.log"))
	assert_string_contains(log, "armed: destroys instance 4242 at ")
	assert_string_contains(log, "destroy, try 1: HTTP 200")
	var curl := FileAccess.get_file_as_string(_scratch("curl.log"))
	assert_string_contains(curl, "-X DELETE -H @%s https://console.vast.ai/api/v0/instances/4242/" % _scratch(
		"dm/.rpg-deadman-auth"))
	assert_false(curl.contains("PUT"), "it destroys; it does not stop")
	assert_false(log.contains(KEY) or curl.contains(KEY), "the key is never logged nor on curl's command line")
	assert_true(Time.get_unix_time_from_system() >= now + 2, "not before its deadline")


func test_the_dead_man_switch_also_stops_an_instance_it_may_not_destroy() -> void:
	var bin := _fake_curl("403")
	var now := int(Time.get_unix_time_from_system())
	var result := _deadman(["PATH=%s:/usr/bin:/bin" % bin, "CONTAINER_ID=4242", "CONTAINER_API_KEY=" + KEY,
		"RPG_DEADMAN_MAX_TRIES=3"], now - 1)
	assert_eq(result[0], 1, result[1])
	var log := FileAccess.get_file_as_string(_scratch("dm/rpg-deadman.log"))
	assert_string_contains(log, "destroy, try 3: HTTP 403")
	assert_string_contains(log, "destroy refused; stop, try 3")
	assert_string_contains(FileAccess.get_file_as_string(_scratch("curl.log")),
		"-X PUT -H @%s -H Content-Type: application/json -d {\"state\": \"stopped\"}" % _scratch("dm/.rpg-deadman-auth"))


func test_the_dead_man_switch_says_so_when_it_cannot_arm() -> void:
	if FileAccess.open("/proc/1/environ", FileAccess.READ) != null:
		pending("this test runs as root, where /proc/1/environ is readable")
		return
	var bin := _fake_curl("200")
	var result := _deadman(["PATH=%s:/usr/bin:/bin" % bin, "-u", "CONTAINER_ID", "-u", "CONTAINER_API_KEY"],
		int(Time.get_unix_time_from_system()) - 1)
	assert_eq(result[0], 1, result[1])
	assert_string_contains(FileAccess.get_file_as_string(_scratch("dm/rpg-deadman.log")), "NOT ARMED")
	assert_false(FileAccess.file_exists(_scratch("curl.log")), "it calls nothing")


func test_memcheck_fails_when_the_same_data_hashes_differently() -> void:
	var bin := _scratch("bin")
	_write(bin.path_join("md5sum"), ("#!/bin/sh\ncat >/dev/null\nn=$(cat '%s' 2>/dev/null || echo 0)\n"
		+ "n=$((n+1)); echo $n > '%s'\necho \"d41d8cd98f00b204e9800998ecf8427$n  -\"\n") % [
		_scratch("counter"), _scratch("counter")], true)
	var result := _run(["PATH=%s:/usr/bin:/bin" % bin],
		["sh", ProjectSettings.globalize_path(MEMCHECK), "1", "5", _scratch("")])
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "memcheck: FAILED: the same 1 MB hashed differently in 4 of 5 rounds")
	assert_false(FileAccess.file_exists(_scratch("rpg-memcheck.bin")), "it removes its data")


func test_memcheck_passes_on_sound_memory() -> void:
	var result := _run([], ["sh", ProjectSettings.globalize_path(MEMCHECK), "1", "5", _scratch("")])
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "memcheck: ok: 1 MB hashed the same 5 times")
	assert_eq(result[1].count("round "), 5, "at least 5 rounds")


## A fake nvidia-smi reporting [name], [vram] MB and [cap], and a fake nvcc.
func _fake_gpu(name: String, vram: String, cap: String) -> String:
	var bin := _scratch("gpu")
	_write(bin.path_join("nvidia-smi"), ("#!/bin/sh\ncase \"$*\" in\n*name*) echo '%s' ;;\n"
		+ "*memory.total*) echo '%s' ;;\n*compute_cap*) echo '%s' ;;\nesac\n") % [name, vram, cap], true)
	_write(bin.path_join("nvcc"), "#!/bin/sh\necho 'Cuda compilation tools, release 12.6, V12.6.85'\n", true)
	return bin


func _check(bin: String, gpu: String) -> Array:
	return _run(["PATH=%s:/usr/bin:/bin" % bin], ["sh", ProjectSettings.globalize_path(CHECK), "--gpu", gpu,
		"--min-disk-gb", "0", "--dir", _scratch(""), "--memcheck-mb", "1"])


func test_instance_check_passes_the_gpu_that_was_rented() -> void:
	var result := _check(_fake_gpu("NVIDIA GeForce RTX 4090", "24564", "8.9"), "4090")
	assert_eq(result[0], 0, result[1])
	for line in ["check: ok: GPU NVIDIA GeForce RTX 4090 (rented as 4090)", "check: ok: 24564 MB of VRAM",
			"check: ok: compute capability 8.9", "check: ok: nvcc: 12.6", "memcheck: ok", "check: PASSED"]:
		assert_string_contains(result[1], line)


func test_instance_check_fails_a_gpu_other_than_the_one_rented() -> void:
	var result := _check(_fake_gpu("NVIDIA GeForce RTX 5090", "32607", "12.0"), "4090")
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "check: FAILED: the GPU is \"NVIDIA GeForce RTX 5090\", not the 4090 that was rented")
	assert_string_contains(result[1], "check: FAILED: compute capability 12.0")
	assert_string_contains(result[1], "memory check skipped")
	var small := _check(_fake_gpu("NVIDIA GeForce RTX 4080", "16376", "8.9"), "4080")
	assert_eq(small[0], 1, small[1])
	assert_string_contains(small[1], "check: FAILED: 16376 MB of VRAM; at least 23000 MB needed")
