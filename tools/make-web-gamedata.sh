#!/usr/bin/env bash
# Builds horizon-gamedata-26.3.zip for Horizon Web on a Linux PC.
#
# It downloads Minecraft 26.3 from Mojang's own servers (every file is checked against the SHA-1s
# pinned in research-lock.json), downloads Mojang's Java runtime, compiles and runs Horizon's Java
# exporters, and zips the result. Nothing is uploaded anywhere: import the zip yourself on the
# Horizon Web page ("Import game data").
#
# Needs: git, curl, python3 (3.11+), a C compiler (gcc/cc), ~6 GB free disk, internet.
# Rust is installed for you (via rustup, into ~/.cargo) if it is missing.
#
#   curl -fsSL https://raw.githubusercontent.com/mypenc/Horizon-Android/web/tools/make-web-gamedata.sh | bash
#   ./make-web-gamedata.sh [--clean] [--dir DIR]
#
#   --clean   delete the ~5 GB of downloads afterwards, keep only the zip
#   --dir     working directory (default: ~/horizon-web-gamedata)
set -euo pipefail

REPO="https://github.com/mypenc/Horizon-Android.git"
BRANCH="web"
WORK="${HOME}/horizon-web-gamedata"
CLEAN=0
OUT_DIR="$(pwd)"

while [ $# -gt 0 ]; do
  case "$1" in
    --clean) CLEAN=1 ;;
    --dir) WORK="${2:?--dir needs a path}"; shift ;;
    -h|--help) sed -n '2,16p' "$0" 2>/dev/null || true; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

say()  { printf '\n\033[1;35m==>\033[0m \033[1m%s\033[0m\n' "$*"; }
fail() { printf '\n\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

say "Checking requirements"
for tool in git curl python3; do
  command -v "$tool" >/dev/null 2>&1 || fail "'$tool' is not installed (Debian/Ubuntu: sudo apt install git curl python3 build-essential)"
done
command -v cc >/dev/null 2>&1 || command -v gcc >/dev/null 2>&1 \
  || fail "no C compiler found (Debian/Ubuntu: sudo apt install build-essential)"
python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' \
  || fail "python3 3.11 or newer is required (found $(python3 -V 2>&1))"

mkdir -p "$WORK"
free_kb=$(df -Pk "$WORK" | awk 'NR==2 {print $4}')
[ -n "${HORIZON_SKIP_DISK_CHECK:-}" ] || [ "${free_kb:-0}" -ge 6000000 ] || fail "need ~6 GB free in $WORK (have $((free_kb / 1024)) MB)"

say "Getting the Horizon source"
if [ -f "$(dirname "$0")/android_prepare.py" ] 2>/dev/null; then
  SRC="$(cd "$(dirname "$0")/.." && pwd)"
elif [ -d "$WORK/Horizon-Android/.git" ]; then
  SRC="$WORK/Horizon-Android"
  git -C "$SRC" fetch --depth 1 origin "$BRANCH"
  git -C "$SRC" checkout -q FETCH_HEAD
else
  SRC="$WORK/Horizon-Android"
  git clone --depth 1 --branch "$BRANCH" "$REPO" "$SRC"
fi
echo "source: $SRC"

if ! command -v cargo >/dev/null 2>&1; then
  if [ -x "$HOME/.cargo/bin/cargo" ]; then
    export PATH="$HOME/.cargo/bin:$PATH"
  else
    say "Installing Rust (rustup, minimal profile)"
    curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain none
    export PATH="$HOME/.cargo/bin:$PATH"
  fi
fi

say "Downloading Minecraft 26.3, preparing it with Mojang's Java (this takes a while)"
cd "$SRC"
# rustup reads rust-toolchain.toml and fetches the exact pinned Rust on first use.
python3 tools/android_prepare.py

BUNDLE="$SRC/.local/android/serve/26.3.zip"
[ -f "$BUNDLE" ] || fail "preparation finished but $BUNDLE was not created"

say "Done"
cp -f "$BUNDLE" "$OUT_DIR/horizon-gamedata-26.3.zip"
echo "created: $OUT_DIR/horizon-gamedata-26.3.zip ($(du -h "$OUT_DIR/horizon-gamedata-26.3.zip" | cut -f1))"
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum "$OUT_DIR/horizon-gamedata-26.3.zip"
fi

if [ "$CLEAN" = 1 ]; then
  say "Cleaning downloads"
  rm -rf "$SRC/.local/android/minecraft" "$SRC/.local/android/jdk" "$SRC/.local/android/serve" "$SRC"/.local/android/prepare-*
fi

cat <<'EOF'

Next: open https://mypenc.github.io/Horizon-Android/ and press "Import game data (.zip)",
then choose horizon-gamedata-26.3.zip. The file is read in your browser and never uploaded.
EOF
