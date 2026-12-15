#!/bin/sh
# The dead-man switch of an unattended GPU session (#86): runs on the vast.ai
# instance and destroys the instance itself at a deadline, whatever happens to
# the session on the owner's machine. docs/ASSET_PIPELINE.md is the runbook.
#
#     deadman.sh DEADLINE
#
# DEADLINE is a Unix time. vast_session.py up rents the instance with this
# script in its on-start command (so it is armed from the first boot, before
# anyone has logged in) and runs it in the background. It is idempotent: a
# second copy (the on-start command runs again when the container restarts)
# sees the first one alive (its pid file names a live deadman process) and
# exits, and the deadline stays the same.
#
# It destroys the instance through vast.ai's API with the per-instance key
# vast.ai puts in every container, $CONTAINER_API_KEY, for $CONTAINER_ID
# (read from the container's own environment, /proc/1/environ, when the
# on-start shell lacks them). It retries every minute until the instance is
# gone. If destroying is refused three times, it also stops the instance:
# a stopped instance still bills its disk, so vast_session.py status warns
# about stopped instances, and down destroys them.
#
# It logs to $RPG_DEADMAN_DIR/rpg-deadman.log (default /root) and never logs
# the key: it goes to curl in a header file only this user can read.
#
# For the tests: RPG_DEADMAN_DIR, RPG_DEADMAN_SLEEP (seconds between checks,
# default 30), RPG_DEADMAN_RETRY (seconds between tries, default 60),
# RPG_DEADMAN_MAX_TRIES (0, the default, is forever) and RPG_VAST_API.
deadline="${1:?usage: deadman.sh DEADLINE (a Unix time)}"
dir="${RPG_DEADMAN_DIR:-/root}"
api="${RPG_VAST_API:-https://console.vast.ai/api/v0}"
log="$dir/rpg-deadman.log"
pidfile="$dir/rpg-deadman.pid"
auth="$dir/.rpg-deadman-auth"

say() { echo "$(date -u '+%Y-%m-%d %H:%M:%S') $*" >>"$log"; }

var() {
	# var NAME: $NAME, else NAME from the container's environment.
	eval "v=\${$1:-}"
	if [ -z "$v" ] && [ -r /proc/1/environ ]; then
		v="$(tr '\0' '\n' </proc/1/environ | sed -n "s/^$1=//p" | head -n 1)"
	fi
	printf '%s' "$v"
}

mkdir -p "$dir"
if [ -f "$pidfile" ] && grep -qa deadman "/proc/$(cat "$pidfile")/cmdline" 2>/dev/null; then
	exit 0
fi
id="$(var CONTAINER_ID)"
key="$(var CONTAINER_API_KEY)"
if [ -z "$id" ] || [ -z "$key" ]; then
	say "NOT ARMED: no CONTAINER_ID or CONTAINER_API_KEY in the environment"
	exit 1
fi
echo $$ >"$pidfile"
(umask 077 && printf 'Authorization: Bearer %s\n' "$key" >"$auth")
key=""
say "armed: destroys instance $id at $(date -u -d "@$deadline" '+%Y-%m-%d %H:%M:%S') UTC (deadline $deadline)"

# Short sleeps, against the clock: a long one would drift if the host
# suspended the container.
while [ "$(date +%s)" -lt "$deadline" ]; do
	sleep "${RPG_DEADMAN_SLEEP:-30}"
done

say "deadline reached: destroying instance $id"
tries=0
while :; do
	tries=$((tries + 1))
	code="$(curl -s -o /dev/null -w '%{http_code}' -X DELETE -H "@$auth" "$api/instances/$id/")"
	say "destroy, try $tries: HTTP $code"
	case "$code" in
		2??) exit 0 ;;
	esac
	if [ "$tries" -ge 3 ]; then
		code="$(curl -s -o /dev/null -w '%{http_code}' -X PUT -H "@$auth" -H 'Content-Type: application/json' \
			-d '{"state": "stopped"}' "$api/instances/$id/")"
		say "destroy refused; stop, try $tries: HTTP $code (a stopped instance still bills its disk)"
	fi
	if [ "${RPG_DEADMAN_MAX_TRIES:-0}" -gt 0 ] && [ "$tries" -ge "${RPG_DEADMAN_MAX_TRIES:-0}" ]; then
		say "giving up after $tries tries"
		exit 1
	fi
	sleep "${RPG_DEADMAN_RETRY:-60}"
done
