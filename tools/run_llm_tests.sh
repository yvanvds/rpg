#!/usr/bin/env bash
# Runs the live-LLM tests (the GUT scripts that extend LlmTest, tests/llm_test.gd)
# against the real `claude` CLI, on the latest origin/main. A systemd user timer
# runs it weekly on the owner's machine (tools/systemd/, CLAUDE.md "Tests that
# need the runtime AI").
#
#     tools/run_llm_tests.sh            # test origin/main, unless already tested
#     tools/run_llm_tests.sh --force    # test origin/main even if already tested
#     tools/run_llm_tests.sh --list     # print the LlmTest scripts of this checkout
#
# What a run does:
#   1. `git fetch origin main`. If origin/main is the commit the last run tested
#      (STATE_DIR/last_sha), it logs "no changes since <sha>, skipping" and exits
#      0 without calling `claude`, whether that run passed or failed.
#   2. Checks origin/main out in one persistent worktree (WORKTREE), never in
#      the main checkout, so work in progress is never touched. The worktree's
#      .godot/ import cache survives between runs.
#   3. Runs gate 1 (import and script check), then GUT on every test script
#      that says `extends LlmTest`, with RPG_SKIP_LLM_TESTS unset. A script that
#      GUT skips (it ran no tests) counts as a failure.
#   4. On success it only logs. On failure it files a GitHub issue labelled
#      `bug` titled "[Bug]: Weekly live-LLM tests failed on <short sha>", or
#      comments on the open issue whose title starts with that prefix.
#
# Each run writes a timestamped log to STATE_DIR, with gate 1's output in a
# .gate1.log beside it. Exit code: 0 when every test passed (or the run was
# skipped), 1 when a test or gate failed, 2 when the run could not happen (bad
# usage, no network, a missing tool, another run active).
#
# Environment:
#   RPG_LLM_TESTS_STATE_DIR  logs and last_sha (default: .llm-test-runs/ in the
#                            main checkout; gitignored)
#   RPG_LLM_TESTS_WORKTREE   the worktree (default: ~/.cache/rpg-llm-tests/worktree)
#   RPG_LLM_TESTS_SELF_CHECK set to "fail" to check the failure path: it implies
#                            --force, runs only an injected failing LlmTest
#                            (no `claude` call), files or comments on the issue
#                            as a real failure would, and leaves last_sha alone.
#                            Close the issue it files afterwards.
set -euo pipefail

ISSUE_TITLE_PREFIX="[Bug]: Weekly live-LLM tests failed"
SELF_CHECK_SCRIPT="tests/test_zz_self_check_fail_live.gd"
GUT_TIMEOUT="3h"
LOG_TAIL_LINES=80

usage() {
	echo "usage: tools/run_llm_tests.sh [--force | --list]" >&2
	exit 2
}

# Prints the res:// path of every test script under <root>/tests that extends
# LlmTest, sorted. tests/test_run_llm_tests_sh.gd checks that this finds the
# same scripts as Godot's own inheritance check.
list_llm_tests() {
	local root="$1"
	(cd "$root" && grep -rlE --include='test_*.gd' '^extends[[:space:]]+LlmTest([[:space:]]|$)' tests) \
		| LC_ALL=C sort | sed 's|^|res://|'
}

force=0
case "${1:-}" in
	"") ;;
	--force) force=1 ;;
	--list)
		[ "$#" -eq 1 ] || usage
		list_llm_tests "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
		exit 0
		;;
	*) usage ;;
esac
[ "$#" -le 1 ] || usage

self_check=0
case "${RPG_LLM_TESTS_SELF_CHECK:-}" in
	"") ;;
	fail) self_check=1; force=1 ;;
	*) echo "RPG_LLM_TESTS_SELF_CHECK must be empty or \"fail\"" >&2; exit 2 ;;
esac

# The main checkout, even when this script is run from a worktree.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
common_git_dir="$(git -C "$here" rev-parse --path-format=absolute --git-common-dir)"
REPO="$(dirname "$common_git_dir")"
STATE_DIR="${RPG_LLM_TESTS_STATE_DIR:-$REPO/.llm-test-runs}"
WORKTREE="${RPG_LLM_TESTS_WORKTREE:-$HOME/.cache/rpg-llm-tests/worktree}"

mkdir -p "$STATE_DIR"
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
LOG="$STATE_DIR/$stamp.log"
exec > >(tee -a "$LOG") 2>&1

log() {
	echo "[$(date -u +%H:%M:%S)] $*"
}

fail_infra() {
	log "ERROR: $*"
	exit 2
}

exec 9>"$STATE_DIR/lock"
flock -n 9 || fail_infra "another run holds $STATE_DIR/lock"

log "live-LLM tests: repo $REPO, worktree $WORKTREE, log $LOG"
[ "$self_check" -eq 1 ] && log "SELF-CHECK: forcing a failure; no real test runs"

for tool in git godot gh; do
	command -v "$tool" >/dev/null 2>&1 || fail_infra "\`$tool\` is not on PATH ($PATH)"
done

# A run the timer catches up on at login may start before the network is up.
for attempt in 1 2 3 4 5; do
	git -C "$REPO" fetch --quiet origin main && break
	[ "$attempt" -lt 5 ] || fail_infra "git fetch origin main failed"
	log "git fetch failed; retrying in 60 s"
	sleep 60
done
sha="$(git -C "$REPO" rev-parse origin/main)"
short="$(git -C "$REPO" rev-parse --short origin/main)"
log "origin/main is $short ($sha)"

last_sha_file="$STATE_DIR/last_sha"
if [ "$force" -eq 0 ] && [ -f "$last_sha_file" ] && [ "$(cat "$last_sha_file")" = "$sha" ]; then
	log "no changes since $short, skipping"
	exit 0
fi

if [ "$self_check" -eq 0 ]; then
	command -v claude >/dev/null 2>&1 || fail_infra "\`claude\` is not on PATH ($PATH)"
fi

# The persistent worktree, at origin/main, with nothing else in it but .godot/.
if [ -e "$WORKTREE/.git" ]; then
	git -C "$WORKTREE" checkout --quiet --detach --force "$sha" || fail_infra "could not check out $short in $WORKTREE"
	git -C "$WORKTREE" clean -ffdxq -e /.godot/ || fail_infra "could not clean $WORKTREE"
else
	git -C "$REPO" worktree prune
	mkdir -p "$(dirname "$WORKTREE")"
	git -C "$REPO" worktree add --quiet --detach "$WORKTREE" "$sha" || fail_infra "could not add the worktree $WORKTREE"
fi
cd "$WORKTREE"

if [ "$self_check" -eq 1 ]; then
	cat >"$SELF_CHECK_SCRIPT" <<'EOF'
extends LlmTest
## Injected by tools/run_llm_tests.sh for RPG_LLM_TESTS_SELF_CHECK=fail.


func test_self_check_forced_failure() -> void:
	fail_test("forced failure for the run_llm_tests.sh self-check")
EOF
	scripts="res://$SELF_CHECK_SCRIPT"
else
	scripts="$(list_llm_tests "$WORKTREE")"
fi

failed_tests=""
junit="$STATE_DIR/$stamp.junit.xml"
# Gate 1 prints a banner per script and the import's progress, so it gets its
# own log, which keeps the run log (and the issue's log tail) about the tests.
gate1_log="$STATE_DIR/$stamp.gate1.log"

log "gate 1: import and script check (output in $gate1_log)"
if { godot --headless --import \
	&& find . -name "*.gd" -not -path "./addons/*" -not -path "./.godot/*" -print0 \
		| xargs -0 -n1 godot --headless --check-only -s; } >"$gate1_log" 2>&1; then
	log "gate 1 passed"
else
	failed_tests="gate 1 (import and script check)"
	log "gate 1 FAILED; its errors:"
	grep -iE 'error|fail' "$gate1_log" | tail -n "$LOG_TAIL_LINES" || true
fi

if [ -z "$failed_tests" ]; then
	if [ -z "$scripts" ]; then
		failed_tests="no test script extends LlmTest"
	else
		count="$(echo "$scripts" | wc -l)"
		log "GUT on $count LlmTest script(s):"
		echo "$scripts" | sed 's/^/    /'
		gut_status=0
		env -u RPG_SKIP_LLM_TESTS timeout "$GUT_TIMEOUT" \
			godot --headless -s addons/gut/gut_cmdln.gd -gconfig= -gdisable_colors -gexit \
			-gtest="$(echo "$scripts" | paste -sd,)" -gjunit_xml_file="$junit" || gut_status=$?
		log "GUT exited with $gut_status"

		# Failing tests, as "script: test".
		if [ -f "$junit" ]; then
			failed_tests="$(grep -oE '<testcase name="[^"]*" [^>]*status="fail" classname="[^"]*"' "$junit" \
				| sed -E 's/<testcase name="([^"]*)".*classname="([^"]*)"/\2: \1/' || true)"
			# A script GUT skipped, or could not load, ran no tests.
			empty="$(grep -oE '<testsuite name="[^"]*" tests="0"' "$junit" \
				| sed -E 's/<testsuite name="([^"]*)".*/\1: ran no tests (skipped?)/' || true)"
			suites="$(grep -c '<testsuite ' "$junit" || true)"
			if [ "$suites" -ne "$count" ]; then
				empty="${empty:+$empty$'\n'}GUT reported $suites script(s), expected $count"
			fi
			failed_tests="$(printf '%s\n%s\n' "$failed_tests" "$empty" | sed '/^$/d')"
		else
			failed_tests="GUT wrote no results ($junit)"
		fi
		if [ -z "$failed_tests" ] && [ "$gut_status" -ne 0 ]; then
			failed_tests="GUT exited with $gut_status"
		fi
	fi
fi

if [ -z "$failed_tests" ]; then
	log "PASSED: every live-LLM test passed on $short"
	[ "$self_check" -eq 1 ] || echo "$sha" >"$last_sha_file"
	exit 0
fi

log "FAILED on $short:"
echo "$failed_tests" | sed 's/^/    /'

# File the failure on GitHub: a new issue, or a comment on the open one.
sleep 1 # let tee catch up with the log
body_file="$STATE_DIR/$stamp.issue.md"
{
	if [ "$self_check" -eq 1 ]; then
		echo "**Self-check of \`tools/run_llm_tests.sh\` (RPG_LLM_TESTS_SELF_CHECK=fail): a forced failure, not a real regression.**"
		echo
	fi
	echo "The weekly live-LLM tests (\`tools/run_llm_tests.sh\`) failed on $sha."
	echo
	echo "Failing:"
	echo
	echo "$failed_tests" | sed 's/^/- `/; s/$/`/'
	echo
	echo "Full log on the test machine: \`$LOG\`. Last $LOG_TAIL_LINES lines:"
	echo
	echo '```text'
	tail -n "$LOG_TAIL_LINES" "$LOG" | sed 's/\x1b\[[0-9;]*m//g'
	echo '```'
} >"$body_file"

cd "$REPO"
existing="$(gh issue list --state open --label bug --limit 200 --json number,title \
	--jq ".[] | select(.title | startswith(\"$ISSUE_TITLE_PREFIX\")) | .number" | head -n 1)" \
	|| fail_infra "gh issue list failed; nothing filed"
if [ -n "$existing" ]; then
	gh issue comment "$existing" --body-file "$body_file" || fail_infra "could not comment on issue #$existing"
	log "commented on open issue #$existing"
else
	url="$(gh issue create --label bug --title "$ISSUE_TITLE_PREFIX on $short" --body-file "$body_file")" \
		|| fail_infra "could not file the issue"
	log "filed $url"
fi

[ "$self_check" -eq 1 ] || echo "$sha" >"$last_sha_file"
exit 1
