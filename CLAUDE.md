# Keystorm

Neon typing shooter for phones (portrait). Godot 4.7, GDScript, Compatibility renderer.
Words fly at the ship; type them to shoot. Player-facing docs are in README.md.

## Run and test

```bash
godot --path .                     # play (desktop window is phone-shaped)
godot -e --path .                  # editor
godot --headless --path . --import # after adding PNG/WAV files or new class_name scripts
godot --headless --path . --fixed-fps 60 -s res://tests/smoke_test.gd [-- <art pack>]
```

- The smoke test plays the real scene with a bot and must end with `PASS: 0 failure(s)`.
  Run it for `blender` (default art) and `neon` after gameplay changes.
- `tests/capture.gd` runs the game in a window at uncapped speed and saves screenshots
  (`-- <out_dir> [<art pack>]`). It looks frantic; don't click it while it runs.
- Needs Godot 4.7 on PATH as `godot`. Asset tools: Blender 5.3+ (`blender`), Python 3 with Pillow.

## Layout

- `scenes/main.tscn` is minimal; nearly everything is built and drawn in code.
- `scripts/game.gd` — game loop, waves, typing/targeting, scoring, NOVA, power-ups,
  pilots (local profiles), settings, save file (`user://save.cfg`).
- `scripts/enemy.gd` — word enemies incl. MENU (start/retry targets) and POWERUP capsules.
- `scripts/menus.gd` — pilot/register/settings/pause menus and corner buttons (Godot controls).
- `scripts/hud.gd` — score bar, banners, title/game-over screens, power-up slots on the left.
- `scripts/keyboard.gd` — on-screen keyboard and NOVA key.
- `scripts/starfield.gd` — galaxy backdrop, planet, stars, the portal between waves.
- `scripts/nova_swarm.gd`, `effects.gd`, `ship.gd`, `bullet.gd` — NOVA missiles, particles/explosions, ship + shield.
- `scripts/galaxies.gd`, `words.gd`, `powers.gd` — data: galaxies + word themes, word lists, power-ups.
- `scripts/art_pack.gd` — sprite packs in `art/<pack>/`; `neon` means drawn in code.
- `scripts/game_audio.gd` — sound effects and per-galaxy music (crossfades on warp).
- `tools/make_audio.py` — synthesizes everything in `audio/` (plain Python).
- `tools/blender/build_sprites.py`, `build_scenery.py` → `art-src/renders/`;
  `tools/blender/finish_sprites.py` → `art/blender/`. Source scene: `art-src/ships.blend`.
- `art-assets/` — the owner's reference images: kept locally, not in the repo.

## Conventions

- Tabs, static typing, one `class_name` per script. Don't reuse Godot class names
  (`Skin` once broke everything).
- Logical screen is 720x1280 (`canvas_items` stretch, `expand`): keyboard at the bottom,
  play area above it (`Game._play_rect`). Ships point up; enemy sprites point down.
- Gameplay tuning lives in constants at the top of `game.gd` and `powers.gd`.
- Blender pack sprites are stored at 2x and drawn at half size, each with a `_glow.png` halo.
- Regenerate assets with the tools above rather than editing generated files by hand.

## Gotchas

- Headless runs can't resolve new `class_name`s until `--import` has run once.
- In `-s` test scripts the game's `_ready` runs after `_initialize`: set fields before
  `add_child`, read child nodes after a frame.
- Before quitting, `GameAudio.stop_all()` and wait ~150 ms, or Godot logs leaked resources.
- `Enemy.time_factor` (static) is set every frame by the game for Slow Time / Freeze.
- `nova_unlimited = true` in `game.gd` is a TESTING switch: NOVA never runs out.
  Set it to `false` before release (the smoke test already forces it off).

## Not done yet

- Android/iOS export setup and testing on a real phone.
- Attack power-ups (shockwave, chain lightning, wingman, ...), online accounts/leaderboard.
