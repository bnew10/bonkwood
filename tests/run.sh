#!/bin/sh
# Usage: tests/run.sh <godot binary> <output dir> [parts...]   Runs every part at once, each with its own save folder.
# The bot part plays the full game: LIMIT=100 FLAGS=--headless tests/run.sh <godot> <out> bot
# Dummy audio: CoreAudio can hang when no sound device answers.
cd "$(dirname "$0")/.." || exit 1
# Set PACK=<exported binary> to test the shipped build instead of the project folder.
ROOT=$PWD; GD=$1; OUT=$2; shift 2
if [ -z "$PACK" ] && "$GD" --headless --audio-driver Dummy --path . --import 2>&1 | grep -A2 "Parse Error"; then exit 1; fi
for p in ${@:-start places menus rules fishing bosses dungeons jobs specials controls flight follow pistol land mining scope}; do
	mkdir -p "$OUT/home_$p/Library/Application Support/Godot"; rm -rf "$OUT/home_$p/Library/Application Support/Godot/app_userdata/Bonkwood"
	if [ -n "$PACK" ]; then cd "$OUT"; else cd "$ROOT"; fi
	HOME="$OUT/home_$p" perl -e 'alarm shift; exec @ARGV' "${LIMIT:-50}" "$GD" $FLAGS --audio-driver Dummy ${PACK:+--main-pack "$PACK"} --windowed --resolution 1280x800 --log-file "$OUT/$p.log" -s "$ROOT/tests/tour.gd" -- "$OUT" "$p" >/dev/null 2>&1 &
done
wait
for p in ${@:-start places menus rules fishing bosses dungeons jobs specials controls flight follow pistol land mining scope}; do echo "== $p"; grep -v -E '^Godot Engine|^OpenGL|^$' "$OUT/$p.log" | awk '!seen[$0]++' | head -60; done
