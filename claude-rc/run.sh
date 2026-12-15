#!/usr/bin/env bash
# claude-rc/run.sh -- ExecStart wrapper for hs-claude-rc.service. Runs as dev.
#
# Claude Code allows ONE `claude remote-control` per device: a second one prints
# "already served by a terminal `claude remote-control`" and exits ~a minute later.
# So if Ethan has a hand-started rc open (e.g. on the tty1 console), this wrapper
# waits for it to go away instead of crash-looping against it, then execs the real
# server. The net effect: whenever no terminal rc is running, the service one is --
# exiting the console rc hands over to the service within RC_WAIT_SECS.
#
# Config comes from the unit's environment (config-as-code there):
#   RC_DIR        folder to serve (must already be trusted: run `claude` there once)
#   RC_NAME       session name shown in claude.ai/code and the app
#   RC_ARGS       extra args for `claude remote-control` (word-split on purpose)
#   RC_PRE_ARGS   global claude flags placed before the subcommand (word-split)
#   RC_WAIT_SECS  poll interval while another rc holds the device (default 30)
set -euo pipefail

CLAUDE="${CLAUDE_BIN:-$HOME/.local/bin/claude}"
RC_DIR="${RC_DIR:-/srv/dev}"
RC_NAME="${RC_NAME:-$(hostname)}"
RC_WAIT_SECS="${RC_WAIT_SECS:-30}"

[ -x "$CLAUDE" ] || { echo "claude-rc: $CLAUDE not found/executable"; exit 1; }
cd "$RC_DIR"

# A terminal rc = any other dev process whose argv runs claude's rc/remote-control
# subcommand (e.g. "claude --dangerously-skip-permissions rc --permission-mode auto").
# Its spawned sessions run the versioned binary with --print, so they never match.
other_rc() {
  pgrep -u "$(id -u)" -f -- '(^|/)claude( .*)? (rc|remote-control)( |$)' \
    | grep -vx "$$" || true
}

announced=
while pids="$(other_rc)"; [ -n "$pids" ]; do
  if [ -z "$announced" ]; then
    echo "claude-rc: another remote-control is running (pid $(echo $pids)); waiting for it to exit (poll ${RC_WAIT_SECS}s)"
    announced=1
  fi
  sleep "$RC_WAIT_SECS"
done
[ -n "$announced" ] && echo "claude-rc: the other remote-control exited; taking over"

echo "claude-rc: serving $RC_DIR as '$RC_NAME' ($("$CLAUDE" --version 2>/dev/null || echo '?'))"
# shellcheck disable=SC2086  # RC_PRE_ARGS / RC_ARGS are intentionally word-split
exec "$CLAUDE" ${RC_PRE_ARGS:-} remote-control --name "$RC_NAME" ${RC_ARGS:-}
