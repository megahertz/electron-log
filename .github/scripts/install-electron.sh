#!/usr/bin/env bash
#
# Installs the electron binary when npm didn't do it: npm 12 blocks
# dependency install scripts, and electron@42+ has no postinstall at all.
#
# Electron's own install.js is tried first. In older versions it uses
# extract-zip, which silently exits 0 on recent Node (observed on Node 26)
# without writing node_modules/electron/path.txt. In that case the binary
# is downloaded with @electron/get, extracted with the system `unzip`, and
# path.txt is written the way install.js would have.
#
# TODO: remove the unzip fallback when CI no longer tests electron
# versions affected by the extract-zip bug (observed on electron 13 and 42).

set -euo pipefail

ELECTRON_DIR="node_modules/electron"

# Already installed by electron's postinstall
if [ -f "$ELECTRON_DIR/path.txt" ]; then
  exit 0
fi

node "$ELECTRON_DIR/install.js" || true
if [ -f "$ELECTRON_DIR/path.txt" ]; then
  exit 0
fi

RED='\033[1;31m'
NC='\033[0m'
ELECTRON_VERSION=$(node -p "require('./$ELECTRON_DIR/package.json').version")
printf "${RED}=====================================================================${NC}\n"
printf "${RED}WARNING: applying broken-electron-installer workaround for electron@${ELECTRON_VERSION}.${NC}\n"
printf "${RED}=====================================================================${NC}\n"

ZIPPATH=$(cd "$ELECTRON_DIR" && node -e "(async () => {
  const { downloadArtifact } = await import('@electron/get');
  const { version } = require('./package.json');
  const zipPath = await downloadArtifact({ version, artifactName: 'electron', platform: process.platform, arch: process.arch });
  process.stdout.write(zipPath);
})().catch(e => { console.error(e); process.exit(1); });")

echo "Downloaded $ZIPPATH, extracting via system unzip..."
mkdir -p "$ELECTRON_DIR/dist"
unzip -q -o "$ZIPPATH" -d "$ELECTRON_DIR/dist"

case "${RUNNER_OS:-$(uname -s)}" in
  Linux|Linux*)              printf electron                                > "$ELECTRON_DIR/path.txt" ;;
  macOS|Darwin*)             printf "Electron.app/Contents/MacOS/Electron"  > "$ELECTRON_DIR/path.txt" ;;
  Windows|MINGW*|MSYS*|CYG*) printf electron.exe                            > "$ELECTRON_DIR/path.txt" ;;
  *) echo "ERROR: unknown OS '${RUNNER_OS:-$(uname -s)}'"; exit 1 ;;
esac

test -f "$ELECTRON_DIR/path.txt" || { echo "ERROR: path.txt missing after workaround"; ls -la "$ELECTRON_DIR/"; exit 1; }
