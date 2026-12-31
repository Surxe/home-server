#!/usr/bin/env bash
# tv-dashboard/install.sh -- enable the TV dashboard: its page (hs-tv-dashboard-web),
# its buttons and the on/off timers. Idempotent; run as root (called by ../install.sh). The units
# are linked by systemd/install.sh. adb comes from bootstrap.sh's HOST_PKGS.
#
# One manual step per rebuild: dev's adb key must be approved on the TV. As dev:
#   tv-dashboard/tv-dashboard status      (TV on, then accept "Allow debugging?")
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "tv-dashboard/install.sh: run as root"; exit 1; }

command -v adb >/dev/null || { echo "tv-dashboard: adb missing -- skipping (bootstrap.sh installs it)"; exit 0; }
UNITS=(hs-tv-dashboard-button.socket hs-tv-dashboard-web.service hs-tv-dashboard-on.timer hs-tv-dashboard-off.timer)
for u in "${UNITS[@]}"; do
  [ -e "/etc/systemd/system/$u" ] || { echo "tv-dashboard: $u not linked yet -- run systemd/install.sh"; exit 0; }
done
id hs-tv-dashboard >/dev/null 2>&1 \
  || useradd --system --user-group --no-create-home --home-dir /nonexistent --shell /usr/sbin/nologin hs-tv-dashboard
systemctl daemon-reload
systemctl enable --now "${UNITS[@]}"
systemctl restart hs-tv-dashboard-button.socket hs-tv-dashboard-web.service
echo "tv-dashboard: install done. Logs: journalctl -t tv-dashboard"
