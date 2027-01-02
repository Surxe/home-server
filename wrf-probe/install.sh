#!/usr/bin/env bash
# wrf-probe/install.sh — build/refresh the Orchestrator's venv in the WRFrontiersDB
# clone on this box so the hs-wrf-update-probe unit can run the probe, then arm
# its poll timer. Idempotent; run as root (called by ../install.sh). Guarded on the
# sibling clone being present.
#
# WRFrontiersDB (github.com/Surxe/WRFrontiersDB, apps/orchestrator) owns the probe
# itself (wrfdb_orchestrator.probe + its data/ state file; it runs the Exporter's
# DepotDownloader for the manifest check). This box supplies only the schedule + calling:
#   systemd/hs-wrf-update-probe.{service,timer}
# and the one box-local build step the generic repo can't: the venv.
#
# Secrets: the probe reads the Steam and SMTP ones from /etc/home-server/wrf-orchestrator.env
# (the patch-day run's env file, set up per ../wrf-pipeline/README.md). It logs in with
# DepotDownloader's saved login, or with the password when that is gone or expired.
set -euo pipefail

CLONE=/srv/dev/repos/WRFrontiersDB
[ "$(id -u)" -eq 0 ] || { echo "wrf-probe/install.sh: run as root"; exit 1; }

say() { printf '\n\033[1m-- %s\033[0m\n' "$*"; }

if [ ! -d "$CLONE/.git" ]; then
  echo "wrf-probe: clone not found at $CLONE — skipping (git clone https://github.com/Surxe/WRFrontiersDB.git there to enable)"
  exit 0
fi

# Build/refresh the Orchestrator's venv AS dev (dev owns the clone) with the repo's
# own tools/setup.sh. Idempotent. Needs uv (../host/install-uv.sh).
say "wrf-probe: building/refreshing the Orchestrator venv (as dev)"
runuser -l dev -c "'$CLONE/tools/setup.sh' orchestrator"

# Arm the poll timer now that its prerequisite (the venv) exists. systemd/install.sh
# links the unit files (and runs first); a daemon-reload here is belt-and-suspenders
# for the standalone case. `enable --now` on a timer only arms the schedule; it does
# NOT run a probe immediately. Idempotent.
say "wrf-probe: enabling poll timer"
systemctl daemon-reload || true
if [ -f /etc/systemd/system/hs-wrf-update-probe.timer ]; then
  systemctl enable --now hs-wrf-update-probe.timer && echo "  enabled --now hs-wrf-update-probe.timer"
else
  echo "  hs-wrf-update-probe.timer not linked yet — run systemd/install.sh (or ../install.sh)"
fi
echo "wrf-probe: install done."
