# Character, enemy and weapon assets

All art here is original to Left 4 Galta. The Bon Bon mini-game was used only as a layout and control reference; none of its files are included.

## Character and enemy sheets

- 512 x 512 RGBA PNG.
- Facing +X. The game rotates the sprite to the aim angle.
- True overhead construction: the head sits on the pivot, shoulders and body are centred around it, and the top of the head is hair/helmet with only a visor, cap brim or forehead at the front. No profile face.
- No baked shadow, team ring or muzzle flash.
- Content stays inside a 440 px safe circle (x 36-476).

| File | Role |
| --- | --- |
| `player_survivor.png` | brown jacket, cap, rifle |
| `player_soldier.png` | green helmet and vest, rifle |
| `player_woman.png` | red jacket, ponytail, SMG |
| `player_blue.png` | blue hoodie, beanie, rifle |
| `zombie_normal.png` | baseline undead |
| `zombie_runner.png` | lean fast enemy |
| `zombie_armored.png` | plated enemy with shield |
| `zombie_brute.png` | large heavy enemy |
| `zombie_spitter.png` | bloated acid enemy |
| `zombie_screamer.png` | pale long-haired screamer |
| `zombie_boss.png` | spiked chapter boss |

The 16 ids in `assets/data/zombies.json` map onto the seven zombie files by shape. Tints are white so the painted palette is authoritative.

## Weapon pickups

- 256 x 256 RGBA PNG.
- Horizontal, muzzle to +X.
- Drawn in a 46 x 46 logical box, preserving the square source aspect.
- One warm orange accent per weapon for pickup readability.
- `assets/data/weapon_frames.json` stores each texture's opaque source rectangle. Pickups draw at a fixed 28 px height and take their width from that frame, so a pistol does not become as long as an AK.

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

## Reproducing

```bash
python3 tools/gen_asset_pack.py
```

Preview sheets: `docs/assets/characters.png` and `docs/assets/weapons.png`.

## Rules for future assets

- Keep the +X facing convention.
- Keep the dark outline and one top-left light source.
- Keep silhouettes readable at 47 to 88 logical px.
- Do not bake ground shadows or UI rings into character files.
