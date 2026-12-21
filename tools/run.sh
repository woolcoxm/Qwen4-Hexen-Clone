#!/usr/bin/env bash
# VESPERFALL launcher.
# Keeps user:// saves and the Mesa shader cache inside the project so the game
# boots cleanly even where $HOME is read-only or sandboxed (the default
# ~/.local/share and ~/.cache paths then fail, which shows up as a slow or
# dead-feeling launch). Pass extra Godot args through after `--`-less flags.
cd "$(dirname "$0")/.." || exit 1
export XDG_DATA_HOME="${XDG_DATA_HOME:-$PWD/.godot_data}"
export MESA_SHADER_CACHE_DIR="${MESA_SHADER_CACHE_DIR:-$XDG_DATA_HOME/mesa_cache}"
mkdir -p "$MESA_SHADER_CACHE_DIR"
exec godot --path . "$@"