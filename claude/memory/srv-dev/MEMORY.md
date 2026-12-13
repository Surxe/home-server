# Memory index — home-server (project: /srv/dev)

Curated, repo-maintained memory for the home-server box. This section is installed from
`home-server/claude/memory/srv-dev/` and covers the HOST layer (Proxmox, wifi, host
backups, the todo hub). The Valheim server has its own section below, installed from the
sibling `valheim-server` repo. One line per memory; read the note you need.

- [Active box](active-box.md) — you're on the home server (Proxmox host); box-local memory = box identity
- [Memories live in this repo](memories-live-in-this-repo.md) — write/edit home-server memories in claude/memory/srv-dev/, then install.sh — never live in ~/.agents
- [Host health check](host-health.md) — run `host/hs-health.sh` for a graded (OK/WARN/CRIT, exit 0/1/2) report of load/mem/temp/thin-pool/uplink/VMs; run as root
- [Cross-box todo](todo-cross-box.md) — this box is the hub + classifier for the shared `todo` store: bare repo, `classify-drain.sh`, the 13:00 timer, and the jq/claude/git-identity deps it needs
- [WRF Discord bot](wrf-discord-bot.md) — `hs-wrf-discord-bot.service` on the host: options in the unit, token in /etc/home-server/wrf-discord-bot.env; deploy = `wrf-discord-bot/install.sh`, verify "Logged in" in the journal
- [WRF deployed data](wrf-deployed.md) — which Data commit the Site / Visualizer serve: their `/deploy.json`, or `WRFrontiersDB/apps/orchestrator/bin/wrf-deployed` vs Data main
- [WRF export](wrf-export.md) — patch-day export = WRFrontiersDB-CUE4Parse: `BATCH_EXPORT_MEMORY_MAX` cap, exit codes 1/3/137, Linux natives from `scripts/fetch-linux-natives.sh`
