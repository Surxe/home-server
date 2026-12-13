#!/usr/bin/env bash
# wrf-pipeline/install.sh — deploy the WRF orchestrator systemd service and set up the
# WRFrontiersDB clone it runs from (node via nvm on the service PATH, then the repo's
# own tools/setup.sh: a venv per pipeline app, the Design submodule, npm deps and the
# Site's Data symlinks).
# Invoked by ../install.sh after WRF volume setup. Idempotent. Requires root.
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "wrf-pipeline/install.sh: run as root"; exit 1; }

HERE="$(cd "$(dirname "$0")" && pwd)"
REPOS="$(cd "$HERE/../.." && pwd)"   # /srv/dev/repos (sibling clones live here)
CLONE="$REPOS/WRFrontiersDB"
DATA_DIR="$REPOS/WRFrontiersDB-Data"
say(){ printf '\n\033[1m-- %s\033[0m\n' "$*"; }

# Resolve the nvm-managed node bin dir for the dev user (used both to build the site
# now and to put node on the service's PATH via a drop-in). Empty if nvm/node absent.
node_bin_dir(){
  runuser -l dev -c 'export NVM_DIR="$HOME/.nvm"; . "$NVM_DIR/nvm.sh" >/dev/null 2>&1; command -v node' 2>/dev/null \
    | { read -r n && dirname "$n"; } || true
}

say "wrf-pipeline: deploying orchestrator service"

install -m 0644 "$HERE/wrf-orchestrator.service" /etc/systemd/system/wrf-orchestrator@.service

# Drop-in: prepend nvm's node bin to the service PATH so the SITE stage's `npm run
# build` resolves. Resolved at install time (not hardcoded) so nvm version bumps are
# picked up on the next install. If node is absent, EXPORT/PARSE still work off the
# unit's own PATH; only SITE needs node.
DROPIN_DIR=/etc/systemd/system/wrf-orchestrator@.service.d
NODE_BIN="$(node_bin_dir)"
if [ -n "$NODE_BIN" ]; then
  mkdir -p "$DROPIN_DIR"
  cat > "$DROPIN_DIR/10-node-path.conf" <<EOF
[Service]
Environment=PATH=$NODE_BIN:/usr/games:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
EOF
  echo "  node on service PATH via drop-in: $NODE_BIN"
else
  rm -f "$DROPIN_DIR/10-node-path.conf" 2>/dev/null || true
  echo "  !! nvm node not found for dev — SITE stage will not build until node is installed"
fi
systemctl daemon-reload

# Verify the secrets file exists (user must populate /etc/home-server/wrf-orchestrator.env)
mkdir -p /etc/home-server
if [ ! -f /etc/home-server/wrf-orchestrator.env ]; then
  install -m 0644 "$HERE/wrf-orchestrator.env.example" /etc/home-server/wrf-orchestrator.env.example
  echo "  !! Secrets file /etc/home-server/wrf-orchestrator.env not found."
  echo "  Template copied to /etc/home-server/wrf-orchestrator.env.example — fill in:"
  echo "    STEAM_USERNAME=<...>  STEAM_PASSWORD=<...>  GH_DATA_REPO_PAT=<...>"
  echo "  Optional run-report email: SMTP_USER=<...> SMTP_PASSWORD=<...> EMAIL_TO=<...>"
else
  echo "  ✓ secrets file exists"
fi

# --- WRFrontiersDB clone setup ---------------------------------------------------
# Every pipeline app runs from the one clone. Its tools/setup.sh (as dev, under nvm)
# builds the Exporter's, Parser's and Orchestrator's venvs, the wrf-design submodule
# and npm deps (npm ci only when the lockfile changed), and links the Site's
# WRFrontiersDB-Data and public/WRFrontiersDB-Data to the Data clone. Idempotent.
say "wrf-pipeline: setting up $CLONE"
if [ -d "$CLONE/.git" ]; then
  if [ ! -d "$DATA_DIR/.git" ]; then
    echo "  !! Data repo missing at $DATA_DIR — clone it; SITE build will fail without it"
    runuser -l dev -c "'$CLONE/tools/setup.sh' exporter parser orchestrator"
  else
    runuser -l dev -c "REPOS_DIR='$REPOS' '$CLONE/tools/setup.sh' exporter parser orchestrator site"
  fi
else
  echo "  WRFrontiersDB clone not at $CLONE — skipping (git clone https://github.com/Surxe/WRFrontiersDB.git there to enable)"
fi

say "orchestrator service ready"
cat <<'EOF'

Trigger the pipeline for a detected patch version:
  sudo systemctl start wrf-orchestrator@2026-09-15.service
Monitor:
  sudo journalctl -u 'wrf-orchestrator@*' -f
EOF
