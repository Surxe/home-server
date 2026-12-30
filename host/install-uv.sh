#!/usr/bin/env bash
# host/install-uv.sh — install uv (Python package manager) at a pinned version into
# /usr/local/bin. WRFrontiersDB's tools/setup.sh builds its apps' venvs with it, from the
# repo's uv.lock. Idempotent; run as root (called by ../install.sh before the WRF steps).
#
# To move to a new version: change VERSION and SHA256 (published beside the archive as
# <archive>.sha256). Keep VERSION the same as in WRFrontiersDB's .github/workflows/ci.yaml.
set -euo pipefail

VERSION=0.13.0
SHA256=1468ebd5a5541121837c5a2817b9972ba6090fa6caa3d142620850a47fb75154
ARCHIVE=uv-x86_64-unknown-linux-gnu
BIN=/usr/local/bin

[ "$(id -u)" -eq 0 ] || { echo "host/install-uv.sh: run as root"; exit 1; }

if [ "$("$BIN/uv" --version 2>/dev/null | cut -d' ' -f2)" = "$VERSION" ]; then
  echo "  ok: uv $VERSION"
  exit 0
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
curl -fsSL --retry 3 -o "$tmp/uv.tar.gz" \
  "https://github.com/astral-sh/uv/releases/download/$VERSION/$ARCHIVE.tar.gz"
echo "$SHA256  $tmp/uv.tar.gz" | sha256sum -c --quiet
tar -xzf "$tmp/uv.tar.gz" -C "$tmp" --no-same-owner
install -m 0755 "$tmp/$ARCHIVE/uv" "$tmp/$ARCHIVE/uvx" "$BIN/"
echo "  installed: $("$BIN/uv" --version)"
