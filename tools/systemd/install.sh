#!/usr/bin/env bash
# Installs (or removes) the systemd user timer that runs the live-LLM tests
# weekly (tools/run_llm_tests.sh; CLAUDE.md "Tests that need the runtime AI").
#
#     tools/systemd/install.sh              # install and start the timer
#     tools/systemd/install.sh --uninstall  # stop and remove it
#
# Install copies rpg-llm-tests.service and .timer into ~/.config/systemd/user/,
# with @REPO@ in the service replaced by this checkout's path, then reloads
# systemd and enables the timer. Run it again after changing the units.
set -euo pipefail

UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
NAME="rpg-llm-tests"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/../.." && pwd)"

case "${1:-}" in
	"")
		mkdir -p "$UNIT_DIR"
		sed "s|@REPO@|$repo|g" "$here/$NAME.service" >"$UNIT_DIR/$NAME.service"
		cp "$here/$NAME.timer" "$UNIT_DIR/$NAME.timer"
		systemctl --user daemon-reload
		systemctl --user enable --now "$NAME.timer"
		systemctl --user list-timers "$NAME.timer"
		;;
	--uninstall)
		systemctl --user disable --now "$NAME.timer" 2>/dev/null || true
		rm -f "$UNIT_DIR/$NAME.service" "$UNIT_DIR/$NAME.timer"
		systemctl --user daemon-reload
		echo "removed $NAME.timer and $NAME.service"
		;;
	*)
		echo "usage: tools/systemd/install.sh [--uninstall]" >&2
		exit 2
		;;
esac
