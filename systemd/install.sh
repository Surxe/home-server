#!/usr/bin/env bash
# systemd/install.sh — install the home-server systemd units (symlink-into-repo, so
# editing a unit here IS editing the live unit), reload, and start the timers.
# Idempotent; run as root. Called by ../install.sh. Secrets are NOT installed here.
#
# Scope: the HOST units only — wifi, host backups (flash restic), the todo hub, and
# host watchdogs (hs-tmp-watch, hs-boot-report, hs-availability). The Valheim units (mod checks, Discord feeds, guest
# vzdump) moved to the valheim-server repo and are installed by
# /srv/dev/repos/valheim-server/systemd/install.sh (run by ../install.sh as a final
# step, or standalone).
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
UNIT_DIR=/etc/systemd/system
[ "$(id -u)" -eq 0 ] || { echo "systemd/install.sh: run as root"; exit 1; }

say() { printf '\n\033[1m-- %s\033[0m\n' "$*"; }

# All repo-maintained unit files (link them so the repo is the source of truth).
UNITS=(
  home-server-wifi.service
  hs-restic-flash.service   hs-restic-flash.timer
  hs-todo-b2.service            hs-todo-b2.timer    # todo-store offsite -> B2 (needs B2_TODO_* staged)
  hs-todo-classify.service      hs-todo-classify.timer
  hs-todo-sync.service          hs-todo-sync.path   # push-on-commit -> hub (see todo repo)
  hs-wrf-discount-watch.service hs-wrf-discount-watch.timer  # WRF discount announce watch (see wrf-news-research repo)
  hs-steam-price-refresh.service hs-steam-price-refresh.timer  # daily Steam price refresh (see steam-price-tracker repo)
  hs-gta6-watch.service         hs-gta6-watch.timer  # daily 02:30 GTA 6 emulation digest email (enabled by gta6-watcher/install.sh; see gta6-emulation-watcher repo)
  hs-wrf-update-probe.service   hs-wrf-update-probe.timer  # WRF patch probe (enabled by wrf-probe/install.sh; see WRFrontiersDB apps/orchestrator)
  hs-wrf-discord-bot.service    # WRF [[name]] Discord bot (enabled by wrf-discord-bot/install.sh once its token is staged)
  hs-claude-rc.service          # always-on Claude Code Remote Control server (enabled by claude-rc/install.sh)
  hs-tv-dashboard-web.service   # the TV dashboard's page (enabled by tv-dashboard/install.sh, like the timers below)
  hs-tv-dashboard-button.socket hs-tv-dashboard-button@.service  # its buttons: adb, apart from the page
  hs-tv-dashboard-on.service    hs-tv-dashboard-on.timer   # 08:00 + 17:00: show it, only if the TV is asleep
  hs-tv-dashboard-off.service   hs-tv-dashboard-off.timer  # 10:00 + 21:00: restore the TV and turn it off
  hs-tmp-watch.service          hs-tmp-watch.timer  # twice-weekly: email when /tmp (tmpfs -> RAM/swap) grows too large
  hs-boot-report.service        # every boot: email start time + whether the previous boot ended cleanly
  hs-availability.service       hs-availability.timer  # every 5 min: uplink/bot/API -> availability log
  hs-availability-report.service hs-availability-report.timer  # monthly: email last month's availability
)
# Timer(s) this installer activates. (`enable --now` on a *timer* only starts its
# schedule; it does not run the job immediately.) The backup timer's enable-state is left
# to bootstrap.sh / the operator so this installer never silently flips backup behaviour.
TIMERS=(hs-todo-classify.timer hs-tmp-watch.timer hs-availability.timer hs-availability-report.timer)

say "linking units into $UNIT_DIR"
for u in "${UNITS[@]}"; do
  if [ -f "$REPO/systemd/$u" ]; then
    ln -sfn "$REPO/systemd/$u" "$UNIT_DIR/$u"
    echo "  linked $u"
  else
    echo "  skip (missing in repo): $u"
  fi
done
chmod +x "$REPO/todo/classify-drain.sh" 2>/dev/null || true

say "reload + enable timers"
systemctl daemon-reload
for t in "${TIMERS[@]}"; do
  systemctl enable --now "$t" && echo "  enabled --now $t"
done
# Boot-time oneshot(s): plain `enable` (no --now) so the install itself sends no email;
# the first report goes out at the next boot.
for s in hs-boot-report.service; do
  systemctl enable "$s" && echo "  enabled $s (runs at next boot)"
done
# Path watcher(s): `enable --now` on a .path starts watching immediately. The store
# clone must exist for the watched .git/logs/HEAD to be present; skip cleanly if not.
for p in hs-todo-sync.path; do
  if [ -e /srv/dev/repos/todo/.git/logs/HEAD ]; then
    systemctl enable --now "$p" && echo "  enabled --now $p"
  else
    echo "  $p: skipped (todo store clone not present at /srv/dev/repos/todo yet)"
  fi
done
# WRF discount watch: enable the poll timer only if the WRFrontiersDB clone (its News-Scraper) is
# present (the .service also guards itself via ConditionPathExists). `enable --now`
# on a timer only arms the schedule; it does not run the check immediately.
if [ -f /srv/dev/repos/WRFrontiersDB/apps/news-scraper/scripts/watch_discount.py ]; then
  systemctl enable --now hs-wrf-discount-watch.timer && echo "  enabled --now hs-wrf-discount-watch.timer"
else
  echo "  hs-wrf-discount-watch.timer: skipped (WRFrontiersDB clone not present at /srv/dev/repos/WRFrontiersDB/apps/news-scraper yet)"
fi
# hs-steam-price-refresh.timer is linked above but ENABLED by steam-tracker/install.sh,
# right after it builds the tracker clone's venv (the timer's real prerequisite) — that
# avoids a first-run ordering gap, since this installer runs before the venv exists.
# hs-wrf-update-probe.timer follows the same split: linked here, ENABLED by
# wrf-probe/install.sh once it has built the Orchestrator clone's venv.
# hs-wrf-discord-bot.service too: linked here, ENABLED + restarted by
# wrf-discord-bot/install.sh after its venv build, and only once the token is staged.
# hs-claude-rc.service: linked here, ENABLED + started by claude-rc/install.sh (never
# restarted by an install, since that would end the live remote sessions).
# home-server-wifi.service is owned/enabled by bootstrap.sh; not touched here
# (restarting it would drop the host's uplink). Backup timers reported, not changed:
# their enable-state is left to the operator so this installer never silently flips
# backup behaviour. hs-todo-b2 in particular must NOT be enabled until B2_TODO_* is
# staged in /etc/home-server/backup.env, or every trigger fails on the guard.
for t in hs-restic-flash.timer hs-todo-b2.timer; do
  echo "  $t: $(systemctl is-enabled "$t" 2>/dev/null || echo 'not-enabled')  (enable with: systemctl enable --now $t)"
done
echo "systemd units installed."
