#!/usr/bin/env bash
# Runs every test suite. Requires the `luau` CLI on PATH (or LUAU=/path/to/luau).
set -e
cd "$(dirname "$0")/.."
LUAU="${LUAU:-luau}"
python3 tests/bundle.py
echo "== unit tests";     "$LUAU" tests/run.luau
echo "== world tests";    "$LUAU" tests/world.spec.luau
echo "== service tests";  "$LUAU" tests/services.spec.luau
echo "== client tests";   "$LUAU" tests/client.spec.luau
echo "== system tests";   "$LUAU" tests/systems.spec.luau
