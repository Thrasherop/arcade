#!/bin/sh
# Exports room/ to room/build. GODOT must be a Godot 4.7.2 binary with web templates installed.
set -e
cd "$(dirname "$0")/.."; [ ! -f node_modules/roomkit/roomkit.mjs ] || node node_modules/roomkit/roomkit.mjs; [ -s room/kit/VERSION ] || { echo "The room kit isn't here yet: run npm ci" >&2; exit 1; }
cd room; mkdir -p build; rm -f build/*.pck build/index.html      # so that a failed export can't pass for a finished one
"${GODOT:-godot}" --headless --path . --import
"${GODOT:-godot}" --headless --path . --export-release Web build/index.html
"${GODOT:-godot}" --headless --path . --export-pack Zone build/arcade.pck      # only res://arcade/, for the mall
test -s build/index.pck -a -s build/arcade.pck
