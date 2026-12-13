#!/usr/bin/env bash
# One-shot setup for https://github.com/nobuildersnotools/horizon-web in a GitHub Codespace
# (or any Debian/Ubuntu box). Run it from the root of that repository's checkout:
#
#   curl -fsSL https://raw.githubusercontent.com/mypenc/Horizon-Android/web/tools/setup-horizon-web.sh | bash
#   ... | bash -s -- --release      # LTO + wasm-opt build (slow, smaller); default is the quick build
#
# What it does:
#   1. installs the build tools (binaryen, ALSA/udev headers) and the Rust pieces horizon-web pins:
#      the wasm32 target, the pinned nightly with rust-src, and the wasm-bindgen CLI at the exact
#      version in Cargo.lock
#   2. downloads Minecraft 26.3 from Mojang's own servers (checked against research-lock.json),
#      downloads Mojang's Java runtime, and prepares the resources with horizon-web's own
#      `horizon-prepare` into .local/horizon-client/26.3 (never commit or share that folder)
#   3. builds the game for the browser into web/dist
#
# Then start it with:  python3 web/serve.py   and open the forwarded port 8080.
set -euo pipefail

MODE=fast
for arg in "$@"; do
  case "$arg" in
    --release) MODE=release ;;
    --fast) MODE=fast ;;
    -h|--help) sed -n '2,19p' "$0" 2>/dev/null || true; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

say()  { printf '\n\033[1;35m==>\033[0m \033[1m%s\033[0m\n' "$*"; }
fail() { printf '\n\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || fail "run this inside the horizon-web checkout"
cd "$ROOT"
[ -f web/build.sh ] && [ -f Cargo.lock ] && [ -f research-lock.json ] \
  || fail "this does not look like nobuildersnotools/horizon-web (web/build.sh is missing)"

NIGHTLY="$(sed -n 's/^nightly=\(nightly-[0-9-]*\).*/\1/p' web/build.sh | head -n1)"
[ -n "$NIGHTLY" ] || fail "could not read the pinned nightly from web/build.sh"
BINDGEN="$(grep -A1 '^name = "wasm-bindgen"$' Cargo.lock | sed -n 's/^version = "\(.*\)"/\1/p' | head -n1)"
[ -n "$BINDGEN" ] || fail "could not read the wasm-bindgen version from Cargo.lock"
echo "pinned nightly: $NIGHTLY   wasm-bindgen: $BINDGEN   build: $MODE"

# Incremental caches are the biggest avoidable space cost of the quick build.
export CARGO_INCREMENTAL=0

free_kb=$(df -Pk "$ROOT" | awk 'NR==2 {print $4}')
[ "${free_kb:-0}" -ge 8000000 ] || fail "need ~8 GB free (have $((free_kb / 1024)) MB). Free some space (sudo apt-get clean; docker system prune -af) or use a larger Codespace"
[ "${free_kb:-0}" -ge 12000000 ] || echo "warning: only $((free_kb / 1024)) MB free; the build should still fit (downloads are removed after preparing)"

say "Installing build tools"
SUDO=""; [ "$(id -u)" -eq 0 ] || SUDO="sudo"
$SUDO apt-get update -qq
$SUDO apt-get install -y -qq binaryen libasound2-dev libudev-dev pkg-config unzip python3 curl

say "Rust toolchains"
command -v rustup >/dev/null 2>&1 || {
  curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal
  export PATH="$HOME/.cargo/bin:$PATH"
}
rustup update stable --no-self-update >/dev/null 2>&1 || true
rustup target add wasm32-unknown-unknown
rustup toolchain install "$NIGHTLY" --profile minimal --component rust-src --target wasm32-unknown-unknown

if ! command -v wasm-bindgen >/dev/null 2>&1 || [ "$(wasm-bindgen --version | awk '{print $2}')" != "$BINDGEN" ]; then
  say "Installing wasm-bindgen-cli $BINDGEN (a few minutes)"
  cargo install wasm-bindgen-cli --version "$BINDGEN" --locked --force
fi

RES=".local/horizon-client/26.3"
if [ -f "$RES/horizon-resources.json" ]; then
  say "Resources already prepared: $RES"
else
  say "Downloading Minecraft 26.3 and preparing its resources (this takes a while)"
  # horizon-web has no downloader: use the one from the mypenc fork (same pins, same checks).
  curl -fsSL https://raw.githubusercontent.com/mypenc/Horizon-Android/web/tools/android_prepare.py -o tools/android_prepare.py
  python3 tools/android_prepare.py --no-bundle
  [ -f "$RES/horizon-resources.json" ] || fail "preparation finished but $RES/horizon-resources.json is missing"
  say "Removing the downloaded game files (the prepared resources are kept)"
  rm -rf .local/android/minecraft .local/android/jdk .local/android/prepare-* .local/android/serve
fi

say "Building Horizon for the browser ($MODE)"
if [ "$MODE" = fast ]; then
  PROFILE=fast web/build.sh
else
  web/build.sh
fi

cat <<'EOF'

Built. Start it with:

    python3 web/serve.py

then open the forwarded port 8080 (Codespaces shows a "Open in Browser" prompt; keep the port Private).
The resources inside web/dist come from your own copy of Minecraft: do not publish web/dist.
EOF
