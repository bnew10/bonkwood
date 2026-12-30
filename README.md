# Bonkwood

Third-person, low-poly, pixel-textured adventure for the Steam Deck. You are a grounded bounty hunter with a dead jetpack. Chop, mine, fish and cook to level up (RuneScape),
tame critters that fight beside you (Pokemon), and roll, lock on and bonk your way through three Guardians to King Bonk (Zelda).

Thirteen species to tame, each with its own special move; three optional dungeons with a key, a crystal puzzle, a miniboss,
a heart and a jetpack power cell (the first lets you fly, the third never runs dry); and an Odd Jobs board in the village with endless small quests.

## Install on the Steam Deck

1. Build the game (see Working on it below). You get one program, `build/bonkwood/Bonkwood.x86_64`.
2. Copy it to the Deck (USB stick, or `scp` if you have SSH on) and switch to Desktop Mode.
3. In Steam: Games > Add a Non-Steam Game > Browse, and pick `Bonkwood.x86_64`.
4. Go back to Gaming Mode. It is in your library under Non-Steam.

It is a native Linux build: no Proton needed. If the buttons do nothing, set the controller layout to "Gamepad with Joystick Trackpad".

## Controls

| Button | Does |
|---|---|
| Left stick / right stick | Move / camera |
| A | Jump, talk, open, fish; hold in the air to fly, once you have a power cell |
| X or R2 | Bonk (three-hit combo), or fire the laser pistol (hold to keep firing) |
| Hold A beside a rock | Mine it with the pickaxe. The left stick circles the rock; let go to stop |
| Y | Swap between bonker and laser pistol (the smith upgrades both) |
| B | Roll through attacks |
| R1 | Throw a Bonk Orb |
| L1 | Lock on (also shows your chance to tame) |
| L2 | With the pistol out: aim down the scope. Better pistols zoom further |
| D-pad up | Eat cooked fish |
| D-pad left / right | Swap companion |
| D-pad down | Companion special move |
| Start | Skills, bag, companions, settings (stick sensitivity, invert camera), save and quit |

The game saves itself every 20 seconds and at every milestone, in `~/.local/share/godot/app_userdata/Bonkwood/`.

## Working on it

Godot 4.8, all GDScript. Models are described in `scripts/art.gd`; the sculpted ones are baked into `assets/`, so after
changing one run `godot --path . --windowed -s tools/bake.gd`. Shaders are in `shaders/`. Textures come from `tools/make_textures.py`,
sounds and music from `tools/make_audio.py` (the command to run each is on its first lines);
every balance number is in `scripts/data.gd`;
dungeon maps are drawn as text in `scripts/dungeon.gd`.

- Build: install the Godot 4.8 export templates, then `mkdir -p build/bonkwood && godot --headless --path . --export-release SteamDeck`
- Test: `tests/run.sh <godot> <output dir>` plays the game with gamepad input and saves screenshots
- Full bot playthrough: `LIMIT=75 FLAGS=--headless tests/run.sh <godot> <output dir> bot`

Font: Jersey 15 (OFL), licence in `fonts/`.
