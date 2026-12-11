# Character, enemy and weapon assets

The game uses the **Galta Arcade** kit: a top-down chibi language with the head at the leading end, two eyes on the front rim, a wide shoulder yoke and short trailing legs. It is original art, drawn from primitives. No Bon Bon or Left 4 Dead files are included.

Full style card: [docs/design/STYLE_CARD.md](design/STYLE_CARD.md). Visual one-pager: `docs/assets/style-card.png`.

## Character and enemy sheets

- 512 x 512 RGBA PNG.
- Facing +X. The whole sprite rotates to the aim angle.
- Head at the leading end, shoulder yoke behind it, legs/boots trailing at the back.
- Two eyes and a mouth on the leading rim, so 90/180/270 still read as a face looking that way.
- No baked shadow, team ring or muzzle flash.
- Art stays inside a 440 px circle in the middle of the canvas.

| File | Contour idea |
| --- | --- |
| `player_survivor.png` | cap, brim tab, boxy backpack |
| `player_soldier.png` | flat shoulder bar, green helmet, tan jacket |
| `player_woman.png` | ponytail breaking the back contour, short SMG |
| `player_blue.png` | hood roll, beanie pompom |
| `zombie_normal.png` | one arm thrown forward, one folded |
| `zombie_runner.png` | both arms forward, rag tail, narrow body |
| `zombie_armored.png` | flat shoulder bar, slab shield |
| `zombie_brute.png` | pear body, two shoulder balls, tiny head |
| `zombie_spitter.png` | belly pushed ahead of the head, acid drips |
| `zombie_screamer.png` | hair fan, hands at the mouth |
| `zombie_boss.png` | bone spike ridge around the back |

The 16 ids in `assets/data/zombies.json` map onto the seven zombie files by shape. Tints are white so the painted palette is authoritative.

## Enemy animation atlases

`assets/sprites/runtime/zombies/anim/` holds one 1152 x 384 RGBA atlas per archetype (same seven names as the still sprites), packed as a 6 x 2 grid of 192 px frames:

| Slot | State | Frames | Rate |
| --- | --- | --- | --- |
| 0-3 | walk | 4 | 8 fps |
| 4-6 | attack | 3 | 10 fps |
| 7-10 | death | 4 | 8 fps, last frame held 3 frames |

`assets/data/zombie_anim.json` carries the frame counts, fps and grid width. Walk advances with time and a per-zombie phase offset; attack is driven by the synced `attackT`; death plays after the zombie leaves the simulation and fades out. The still `zombie_*.png` files remain as the fallback if an atlas is missing.

The 512 px source frames and the generator live in `Shared/left4galta/art/animation/`; only the downscaled atlases are shipped. A 6-column grid keeps the texture width at 1152 px, under the 2048 limit of older mobile GPUs.

## Weapon pickups

- 256 x 256 RGBA PNG, muzzle to +X.
- One alpha island each. The AWM scope mounts to the receiver; the rifle front sight mounts to the barrel.
- `assets/data/weapon_frames.json` stores each texture's opaque source rectangle.
- The game draws pickups at a fixed 30 px height and takes the width from that frame, so a pistol stays short and a shotgun stays long.
- No runtime cream tint. Only the molotov pickup is tinted orange.

| File | Weapon |
| --- | --- |
| `weapon_pistol.png` | pistol |
| `weapon_ak47.png` | AK-47 |
| `weapon_awm.png` | AWM |
| `weapon_minigun.png` | minigun |
| `weapon_mp40.png` | MP40 |
| `weapon_mp5.png` | MP5 |
| `weapon_rpg7.png` | RPG-7 |
| `weapon_shotgun.png` | shotgun |

## Palette and line rules

The full palette, three-tone cel recipe, silhouette codes and tint policy are in the style card. Core rules:

- Ink `#0D0B0A` organic, `#0B0F13` gear.
- Outer outline 14 px at 512, detail 6 to 8 px.
- Three flat tones per material: base, shade at +15/+15, highlight at -30/-30.
- Light is top-left in sprite space, so it rotates with the body.
- Value order: head lightest, torso mid, legs darkest.
- One accent hue per character.

## Reproduce

```bash
python3 tools/gen_galta_arcade.py
```

The generator writes characters and weapons into the game asset folders, regenerates `assets/data/weapon_frames.json`, and writes the preview sheets into `docs/assets/`.
