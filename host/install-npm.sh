#!/usr/bin/env bash
# host/install-npm.sh — install npm at a pinned version into /usr/local, beside Debian's
# (9.2.0, too old for the WRFrontiersDB Site's packages) and ahead of it on the PATH. It
# runs on Debian's node. The WRF pipeline service is not affected: nvm's node and npm come
# first on its PATH. Idempotent; run as root (called by ../install.sh before the WRF steps).
#
# To move to a new version: change VERSION and SHA256 (of the archive, after checking it
# against `npm view npm@<version> dist.integrity`). To go back to Debian's, remove
# /usr/local/bin/{npm,npx} and /usr/local/lib/node_modules/npm.
set -euo pipefail

VERSION=10.9.9
SHA256=c80bd097147cce32e31010b791bab8c71a26a5e10668210ec9d2e7f4c7cea2a1
MODULES=/usr/local/lib/node_modules
BIN=/usr/local/bin

[ "$(id -u)" -eq 0 ] || { echo "host/install-npm.sh: run as root"; exit 1; }

if [ "$("$BIN/npm" --version 2>/dev/null)" = "$VERSION" ]; then
  echo "  ok: npm $VERSION"
  exit 0
fi
command -v node >/dev/null || { echo "  !! no node: apt install nodejs"; exit 1; }

mkdir -p "$MODULES"
tmp="$(mktemp -d)"
new="$(mktemp -d "$MODULES/.npm-XXXXXX")"   # on the same filesystem, so the swap is a rename
trap 'rm -rf "$tmp" "$new"' EXIT
curl -fsSL --retry 3 -o "$tmp/npm.tgz" "https://registry.npmjs.org/npm/-/npm-$VERSION.tgz"
echo "$SHA256  $tmp/npm.tgz" | sha256sum -c --quiet
tar -xzf "$tmp/npm.tgz" -C "$new" --strip-components=1 --no-same-owner
chmod 0755 "$new"
# Global installs go to /usr/local, as with Debian's npm; by itself npm would use node's /usr.
echo "prefix=/usr/local" > "$new/npmrc"
rm -rf "$MODULES/npm"
mv "$new" "$MODULES/npm"
ln -sfn ../lib/node_modules/npm/bin/npm-cli.js "$BIN/npm"
ln -sfn ../lib/node_modules/npm/bin/npx-cli.js "$BIN/npx"
echo "  installed: npm $("$BIN/npm" --version)"
