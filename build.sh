#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEV_PLUGINS_DIR="/c/ProgramData/Jagex/RuneScape-BETA/dev_plugins"
PLUGIN_DIR="ipc"
BUILD_DIR="$DEV_PLUGINS_DIR/$PLUGIN_DIR"

mkdir -p "$BUILD_DIR"
cp "$ROOT/main.lua" "$BUILD_DIR/main.lua"
cp "$ROOT/plugin.json" "$BUILD_DIR/plugin.json"
if [[ -d "$ROOT/modules" ]]; then
    mkdir -p "$BUILD_DIR/modules"
    cp -R "$ROOT/modules/." "$BUILD_DIR/modules/"
fi
if [[ -d "$ROOT/resources" ]]; then
    mkdir -p "$BUILD_DIR/resources"
    cp -R "$ROOT/resources/." "$BUILD_DIR/resources/"
fi

echo "build complete: $BUILD_DIR"
