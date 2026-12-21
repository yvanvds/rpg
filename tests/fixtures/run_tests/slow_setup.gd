extends GutTest
## A test script that spends most of its time in before_all() and after_all(),
## which tests/test_run_tests_py.gd runs in GUT with tools/gut_script_times.gd:
## the hook must count that time, which the JUnit results leave out (#233).
## The file name has no "test_" prefix, so GUT does not run it otherwise.

const BEFORE_ALL_MSEC := 700
const AFTER_ALL_MSEC := 500


func before_all() -> void:
	OS.delay_msec(BEFORE_ALL_MSEC)


func after_all() -> void:
	OS.delay_msec(AFTER_ALL_MSEC)


func test_quick() -> void:
	assert_true(true)
