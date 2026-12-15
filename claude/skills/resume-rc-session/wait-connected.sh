#!/usr/bin/env bash
# wait-connected.sh <session-id> [timeout-secs=180] [interval-secs=15]
#
# After resume-rc-session wakes a dropped session, wait until hs-claude-rc logs
# "Connected · .../<session id>". About 1 min is normal (61s observed), so the
# default timeout is 3 min. Exit 0 when it connects, 1 on timeout, 2 on bad usage.
# Accepts session_XXX or cse_XXX. Reads the journal with sudo (as dev, journalctl
# hides the system journal).
set -euo pipefail

id="${1:-}"
timeout="${2:-180}"
interval="${3:-15}"
[ -n "$id" ] || { echo "usage: $0 <session-id> [timeout] [interval]" >&2; exit 2; }
suffix="${id#session_}"; suffix="${suffix#cse_}"

since="$(date -d "${RC_SINCE:--2 min}" '+%Y-%m-%d %H:%M:%S')"  # RC_SINCE: override the look-back (e.g. "-30 min")
start=$SECONDS
while :; do
  # No grep -m1: it would SIGPIPE journalctl and fail the pipeline under pipefail.
  line="$(sudo -n journalctl -u hs-claude-rc --no-pager -q --since "$since" \
            | grep -E "Connected .*session_${suffix}" | tail -n1 || true)"
  if [ -n "$line" ]; then
    echo "connected after $((SECONDS - start))s: $line"
    exit 0
  fi
  if (( SECONDS - start >= timeout )); then
    echo "not connected after ${timeout}s; hs-claude-rc is $(systemctl is-active hs-claude-rc)" >&2
    exit 1
  fi
  sleep "$interval"
done
