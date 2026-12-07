# Keystorm (working title)

A neon typing shooter for phones, built with Godot 4.7 (GDScript, Compatibility renderer).
Words fly at your ship; type them to shoot them down.

## Run it

```bash
godot --path .            # play the game
godot -e --path .         # open the project in the Godot editor
godot --headless --path . --fixed-fps 60 -s res://tests/smoke_test.gd   # automated test
```

## How it plays

- Type a word's first letter to lock on, then finish the word to destroy it.
- Use the on-screen keyboard (tap or click) or a physical keyboard.
- Perfect words (no wrong keys) build a combo (up to x5 score) and charge **NOVA**.
  Press NOVA (or Space/Enter) to blast every enemy near the ship.
- 3 shields. Enemies that reach the ship break one.
- Clearing a wave opens a portal: the ship warps through it into the next
  galaxy (new colours, nebula and planet). Galaxies are listed in
  `scripts/galaxies.gd` and loop after the last one. Typing is paused mid-warp.
- Each galaxy has its own word theme (space, battle, nature, fire, ice,
  shadow), defined in `scripts/words.gd`. The smoke test checks every theme has
  at least 10 words for each word length the game uses.
- Enemy types: cyan drifters, fast pink runners, big violet carriers that split
  into two small orange minis.

## Pilots, settings and pause

- **Pilots:** on first launch the game asks who's playing. Play as a guest, or
  register a pilot name (3-12 letters, numbers or `_`). Pilots keep their best
  score; guest scores aren't saved. Up to 6 pilots per device, switchable from
  the PILOT button on the title screen. Everything is stored locally in
  `user://save.cfg`; there is no online account yet.
- **Settings** (title screen, or from the pause menu): music, sound effects,
  vibration and art style.
- **Pause:** the II button while playing, Esc on a keyboard, or the Android back
  button. The game also pauses itself when the app loses focus. The pause menu
  has Resume, Settings and Quit to title.

## Layout

| Path | What it does |
|---|---|
| `scripts/game.gd` | Game flow, waves, typing/targeting, scoring, pilots, settings |
| `scripts/menus.gd` | Pilot, register, settings and pause menus; corner buttons |
| `scripts/enemy.gd` | Word enemies: movement, shapes, word label |
| `scripts/keyboard.gd` | On-screen keyboard and NOVA key |
| `scripts/hud.gd` | Score bar, banners, title and game-over screens |
| `scripts/ship.gd`, `bullet.gd`, `effects.gd`, `starfield.gd` | Player ship, shots, particles, background and portal |
| `scripts/neon.gd`, `palette.gd` | Shared glow-drawing helpers and colours |
| `scripts/words.gd` | Themed word lists, bucketed by length |
| `scripts/galaxies.gd` | Galaxy names, colours and word themes |
| `scripts/game_audio.gd` | Sound effects and music crossfades |
| `tools/make_audio.py` | Generates all the audio files |
| `tests/` | Headless smoke test and a screenshot capture script |

## Sound and music

All audio is synthesized by `tools/make_audio.py` (plain Python, no samples)
into `audio/sfx/` and `audio/music/`: 14 effects and one looping track per
galaxy. Music crossfades when you warp to a new galaxy and gets quieter while
paused. To change a sound, edit the script and run:

```bash
python3 tools/make_audio.py
godot --headless --path . --import
```

## Art packs

The default look is the Blender pack (`art/blender/`). Choose another in
Settings > Art: blender -> neon (drawn in code) -> kenney -> pixel. Saved.

The Blender ships are modelled from code; the source scene is saved to
`art-src/ships.blend` for hand edits. To rebuild them (Blender 5.3+, Pillow):

```bash
blender -b --factory-startup -P tools/blender/build_sprites.py    # ships
blender -b --factory-startup -P tools/blender/build_scenery.py    # backdrops, planets, explosion
python3 tools/blender/finish_sprites.py
godot --headless --path . --import
```

Each pack is a folder in `art/` with PNGs named after what they replace:
`ship.png` (pointing up), `enemy_drifter.png`, `enemy_runner.png`,
`enemy_carrier.png`, `enemy_mini.png`, `enemy_menu.png` (pointing down),
`bullet.png` (pointing up) and `background.png` (tiles). Missing files fall
back to the neon drawing. To add a pack, create `art/<name>/`, add its name to
`PACKS` in `scripts/art_pack.gd`, and open the editor once so Godot imports the
images. Sources and licenses are in `CREDITS.txt`.
