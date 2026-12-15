#!/usr/bin/env bash
# claude-rc/install.sh -- enable the always-on Claude Code Remote Control server
# (hs-claude-rc.service) so this box can be driven from claude.ai/code or the
# Claude app while Ethan is away. Idempotent; run as root (called by ../install.sh).
#
# The unit is linked by systemd/install.sh; this only enables + starts it. Starting
# is safe even while a hand-started console rc is running: claude-rc/run.sh waits for
# that one to exit and then takes over. It is deliberately NOT restarted on re-install
# when already running -- a restart would end every live remote session (including,
# possibly, the one running this install). Restart by hand: systemctl restart hs-claude-rc
#
# No secrets: it uses dev's existing Claude login (~/.claude/.credentials.json).
set -euo pipefail

UNIT=hs-claude-rc.service
CLAUDE=/home/dev/.local/bin/claude
[ "$(id -u)" -eq 0 ] || { echo "claude-rc/install.sh: run as root"; exit 1; }

say() { printf '\n\033[1m-- %s\033[0m\n' "$*"; }

if [ ! -x "$CLAUDE" ]; then
  echo "claude-rc: $CLAUDE not found -- skipping (install Claude Code as dev first)"
  exit 0
fi
if [ ! -f "/etc/systemd/system/$UNIT" ]; then
  echo "claude-rc: $UNIT not linked yet -- run systemd/install.sh (or ../install.sh)"
  exit 0
fi
[ -f /home/dev/.claude/.credentials.json ] \
  || echo "!! claude-rc: dev has no Claude login yet -- run \`claude\` as dev and /login, or the server cannot connect"

systemctl daemon-reload
say "claude-rc: enabling $UNIT"
systemctl enable "$UNIT"
systemctl reset-failed "$UNIT" 2>/dev/null || true
if systemctl is-active --quiet "$UNIT"; then
  echo "  $UNIT already running -- left as is (restart by hand to pick up unit/CLI changes)"
else
  systemctl start "$UNIT" && echo "  started $UNIT"
fi
echo "claude-rc: install done. Status: journalctl -u $UNIT -n 20"
