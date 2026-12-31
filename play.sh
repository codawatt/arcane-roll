#!/usr/bin/env bash
# Starts Arcane Roll in a window on this computer. Without phone sensors the gestures are
# not offered; use the buttons. The first start imports the assets.
set -eu
project="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
godot="${GODOT:-$project/../../toolchain/godot/4.8.stable/godot}"
"$godot" --headless --path "$project" --import >/dev/null 2>&1 || true
exec "$godot" --path "$project" "$@"
