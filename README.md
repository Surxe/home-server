# home-server

Config-as-code + restore entry point for the headless Proxmox home server (an old
laptop). The box is **disposable**: a wrecked box is a scripted rebuild, not a weekend.
See `docs/` (mirrored handoff runbook `00`–`07`) for the full design.

## Layout
- `host/` — `/etc/network/interfaces`, wifi bring-up script, logind lid drop-in, host alert
  scripts (`hs-tmp-watch.sh`, `hs-boot-report.sh`, `hs-availability.py`) and their SMTP env template.
- `systemd/` — `home-server-wifi.service` (wifi persistence), the host backup pair
  `hs-restic-flash.{service,timer}`,
  `hs-todo-classify.{service,timer}` (daily 13:00 CT todo classify + hub sync),
  `hs-todo-sync.{service,path}` (push this box's todo commits to the hub on each
  commit — event-driven, the home-server twin of the workstation's todo-sync.path),
  `hs-wrf-discount-watch.{service,timer}` (poll the WRF news feed several times a day
  via the WRFrontiersDB Orchestrator's discount run: scrape the latest posts, and on a
  new weekly discount dispatch the discount-visualizer, wait for its Actions run, and
  email the run report with that run's result, using
  the patch-day run's SMTP creds in `/etc/home-server/wrf-orchestrator.env` — see the
  Orchestrator and News-Scraper in the WRFrontiersDB repo; enabled only when that clone is present),
  `hs-steam-price-refresh.{service,timer}` (daily Steam price refresh + at/below-threshold
  email alerts — see the `steam-tracker/` area and the steam-price-tracker repo; enabled
  when that clone's venv is built), `hs-wrf-discord-bot.service` (the long-running
  WRFrontiersDB Discord bot — see the `wrf-discord-bot/` area), `hs-claude-rc.service`
  (always-on Claude Code Remote Control server — see the `claude-rc/` area), `hs-tmp-watch.{service,timer}`
  (Mon + Thu: email when the `/tmp` tmpfs passes 50% — it is RAM/swap-backed, so it
  competes with the VM; runs `host/hs-tmp-watch.sh`, SMTP creds in `/etc/home-server/host-alerts.env`
  from `host/host-alerts.env.example`), `hs-boot-report.service` (every boot: one email
  with the start time, whether the previous boot ended cleanly or by power loss/crash,
  its start/end/uptime, how long the host was down, AC + battery state and the uplink;
  waits for wifi and retries the send; runs `host/hs-boot-report.sh`, same
  `host-alerts.env` creds), `hs-availability.{service,timer}` (every 5 min: one line in
  `/var/lib/home-server/availability.log` — uplink, the WRF bot via its heartbeat file,
  later the API; a gap in the log means the host was off) and
  `hs-availability-report.{service,timer}` (1st of the month: email last month's hours
  down, availability and longest outage per check, against WRFrontiersDB G-0006-9's
  threshold; runs `host/hs-availability.py`, same `host-alerts.env` creds), and `install.sh`
  (unit installer).
- `steam-tracker/` — the Steam price-tracker subsystem's box-local config: the
  config-as-code tracked-app list (`tracked_apps.json`, edited via the `add-steam-app`
  skill), the SMTP secret template (`steam-tracker.env.example` → live
  `/etc/home-server/steam-tracker.env`, root 600), and `install.sh` (builds the generic
  `steam-price-tracker` clone's venv + arms the daily timer). The tracker *code* is the
  generic sibling clone `/srv/dev/repos/steam-price-tracker`.
- `wrf-discord-bot/` — the WRFrontiersDB Discord bot's box-local config: the token
  template (`wrf-discord-bot.env.example` → live `/etc/home-server/wrf-discord-bot.env`,
  root 600) and `install.sh` (builds the bot's venv with the clone's `tools/setup.sh`; enables + restarts the bot once
  the token is staged). The bot's options (`DATA_DIR`, `GUILD_IDS`, ...) are in its unit;
  it reads the pipeline's `WRFrontiersDB-Data` clone. The bot *code* is the generic
  `apps/bot` in the sibling clone `/srv/dev/repos/WRFrontiersDB`.
- `tv-dashboard/` — a page this box serves (`hs-tv-dashboard-web.service`, port 8787, LAN
  only) and shows on the TV over ADB at 08:00-10:00 and 17:00-21:00 Central
  (`hs-tv-dashboard-{on,off}.timer`). `on` acts only when the TV is asleep; `off` restores
  the TV's settings and turns it off only if the dashboard is still showing. See its README.
- `claude-rc/` — always-on Claude Code **Remote Control**, so the box can be driven from
  claude.ai/code or the Claude app while away. `hs-claude-rc.service` runs
  `run.sh` as dev (dev's own Claude login; no secrets here), serving `/srv/dev` as
  `home-server` with the flags in the unit, and restarts forever on exit/crash/wifi
  drop. Only one remote-control may run per device, so `run.sh` waits while a
  hand-started console rc (e.g. on tty1) is running and takes over within ~30s of it
  exiting. `install.sh` enables + starts it but never restarts a running one (that
  would end live sessions): `systemctl restart hs-claude-rc` by hand to pick up a unit
  change or a CLI auto-update. Logs: `journalctl -u hs-claude-rc`. Sessions spawned by
  an rc die with it (console rc closed, service restarted): they show as disconnected
  in the app and are not re-served on their own. Bring one back from the phone with the
  `resume-rc-session` skill (run in any live session): it messages the dropped session,
  which makes the running server serve it again with its history.
- `todo/` — this box is the hub + classifier for the shared cross-box `todo` store
  (bare repo `/srv/dev/repos/todo.git` + working clone). `classify-drain.sh` runs the
  classify job (pull hub, classify, push meta). Push-back to the workstation is not
  needed: the workstation pulls from the hub when it reads (`list`/`show`), since it
  always reaches this box but not vice-versa. See the `todo-cross-box` memory note and
  the todo repo's README (Cross-box) for the full sync design.
- `backups/` — host flash restic (`restic-flash.sh`) + retention + `backup.env.example`.
  (The Valheim guest vzdump + offsite B2 world backup moved to the valheim-server repo.)
- `guests/` — generic `create-vm.sh` (parameterized Proxmox VM creator) + `set-vm-dev-password.sh`.
  The Valheim server itself — Docker/mod config, its VM wrapper, mod tooling, the systemd
  feeds that watch it — lives in the sibling **valheim-server** repo
  (`/srv/dev/repos/valheim-server`).
- `install.sh` — top-level installer; calls the per-area installers (systemd, todo, agent
  context, shared dev-env) and the sibling valheim-server installer when that clone is present.
- `host/install-uv.sh` — uv at a pinned version, for the WRFrontiersDB venvs (`tools/setup.sh`
  there builds them from its `uv.lock`).
- `host/install-npm.sh` — npm at a pinned version in `/usr/local`, ahead of Debian's old one, for
  the Site's packages in the same clone.
- `bootstrap.sh` — idempotent first-boot host apply: symlinks live paths into this repo, masks
  sleep, enables wifi, prints the manual follow-ups it cannot do.

## Deploy model
Symlink-into-repo: live paths symlink back to files here (same inode), so editing a repo
file *is* editing live config. `bootstrap.sh` establishes the links + the non-symlinkable
bits (fstab). Secrets never live here — only their *locations* (`/etc/home-server/backup.env`,
`/etc/valheim/valheim.env`).

## Rebuild (short form — see docs/05)
`git clone` → `bootstrap.sh` → mount backup stick → restore vzdump/world → supply secrets.

## Networking note
No physical ethernet: the host uplink is **wifi**, owned by `home-server-wifi.service`
(Proxmox's ifupdown2 wifi handling is unreliable, so wifi is kept out of it). `vmbr0` is
an internal NAT bridge (no uplink) for guest VMs; masquerade is out `wlp1s0`.
