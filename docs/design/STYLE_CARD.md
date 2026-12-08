# GALTA ARCADE — style card v1

Top-down chibi asset language for **ليفت فور جلطة / Left 4 Galta**.
Original art. Drawn from primitives, no third-party reference traced or sampled.

Companion files in this folder:

| file | what it is |
| --- | --- |
| `STYLE_CARD.md` | this document |
| `gen_art.py` | the generator (PIL, 4x supersampled, asserts the technical contract) |
| `samples/` | three required samples + the rest of the roster, same kit |
| `sheets/style-card.png` | one-page visual card |
| `sheets/roster-colour.png` | 11 archetypes at 128 px on the real floor colour |
| `sheets/roster-silhouette.png` | the same 11 in flat ink, no colour |
| `sheets/rotation-all.png` | every archetype at 56 px at 0/90/180/270 |
| `sheets/rotation-proof.png` | hero survivor + brute at 88/56/47 px, four angles, with contact shadow |
| `sheets/weapons-sheet.png` | 8 weapons at 256 and at 34 px |
| `sheets/palette.png` | swatches with hex and role |

---

## 0. The one-line direction

> A **top-down 3/4 chibi** figure: big head at the front with two eyes on the leading rim, a wide shoulder bar, dark stubby legs trailing behind, the gun under the chin and past the head. Three flat tones, one thick warm-black outline, one silhouette idea per archetype.

---

## 1. Why the current pack fails (measured, not taste)

The six-screen review already flagged the screens. On the art itself:

| observed | evidence | consequence |
| --- | --- | --- |
| The body is a big oval with the head stuck on the top edge, one arm out sideways | `l4g-asset-audit.png`, top row | reads as a person **lying on their side**, not standing over a floor |
| All 11 silhouettes are the same blob | `sheets/roster-silhouette.png` equivalent of the old pack | at 47 px players identify by colour only, which fails colour-blind users and the 16-id roster |
| The outline is `#101418` on a `#062C1A` floor | 1.29:1 contrast | the outline disappears; only the fill separates the sprite from the floor |
| Weapons are grey placeholders reused 3x | `l4g-asset-audit.png`, bottom strip | nothing is identifiable at pickup size |
| Enemy hue is multiplied by a runtime tint | `zombies.json` + `ColorFilter.mode(tint, modulate)` | authored hue identity is overwritten (see §6) |

The fix is not "more detail". At 47 px a 512 sprite has **9.2 screen px per 100 art px**: a 7 px detail line becomes 0.65 px. Only **mass, value order and one contour idea** survive. Everything else is noise.

---

## 2. Palette

Dark theme, keyed to the game's existing `#062C1A` floor and the app's warm ink. Roles, not decoration.

### Core

| role | hex | notes |
| --- | --- | --- |
| ink (organic) | `#0D0B0A` | warm black. Internal separator, not a floor separator |
| ink (gear) | `#0B0F13` | cool black for metal, straps, grips |
| bone | `#E6D6B8` | claws, tusks, boss spikes, teeth. 10.6:1 on the floor |
| blood | `#6E1A1C` | accents only, 2 flecks max per sprite |
| skin | `#E8B486` / shade `#C28A60` / light `#F7D4B0` | warm mid-tone, the brightest thing on a survivor |
| pale skin | `#D8C8C6` / `#AA9898` | screamer |
| rot skin | `#98AC84` / `#70845E` | the "default undead" sage |

### Survivors (one hue each, all mid-value)

| id | jacket | shade | light | hat | accent |
| --- | --- | --- | --- | --- | --- |
| `player_survivor` | `#B27040` | `#7A4826` | `#D69660` | `#965632` / `#64361E` | `#F6C445` |
| `player_soldier` | `#70804E` | `#48562E` | `#92A26A` | `#485834` / `#2E3A20` | `#F6C445` |
| `player_woman` | `#C44660` | `#88263C` | `#E47086` | `#6C3828` (hair) / `#46221A` | `#FFD6E2` |
| `player_blue` | `#4074BA` | `#24487E` | `#649AD8` | `#264262` / `#182C44` | `#56D9F0` |

### Enemies (hue = family, shape = archetype)

| id | skin | shade | cloth | contrast on floor |
| --- | --- | --- | --- | --- |
| `zombie_normal` | `#98AE82` | `#70865E` | `#54664E` | 6.3:1 |
| `zombie_runner` | `#C8B47C` | `#9C8856` | `#C6543A` | 7.4:1 |
| `zombie_armored` | `#96A6A0` | `#6E7E7A` | `#505E6A` | 6.0:1 |
| `zombie_brute` | `#B2825C` | `#845A3A` | `#6A4A34` | 4.5:1 |
| `zombie_spitter` | `#9ABE50` | `#6E9032` | `#4E6636` | 7.1:1 |
| `zombie_screamer` | `#D8C8C6` | `#AC9A9C` | `#704E5E` | 9.4:1 |
| `zombie_boss` | `#A24036` | `#702622` | `#602824` | **2.4:1** — see below |

**Boss caveat.** `#A24036` is the only fill under 3:1 on the floor. That is deliberate: the boss should be a dark heavy mass, and it reads through **size + bone spikes** (10.6:1), not through fill. If a brighter boss is wanted, `#B24A3C` (3.0:1) is the ceiling before it stops reading as "boss".

### Gear

`#6E7A86` metal · `#46505C` metal shade · `#ACB8C4` metal light · `#242931` grip · `#AC6E3C` wood · `#7C4A26` wood shade.

### Do not

- No pure black `#000` and no pure white `#FFF` in a sprite.
- No second accent hue on the same sprite. One accent per character, max.
- No colour-only differentiation between archetypes. The silhouette test must pass in flat ink.

---

## 3. Line and shade recipe

Designed at **512**, then scaled by the engine. Numbers are art pixels on the 512 canvas.

| element | size | on screen at 47 / 56 / 88 px |
| --- | --- | --- |
| outer outline | **14** | 1.3 / 1.5 / 2.4 |
| inner detail line | **6–8** | 0.55–0.73 / 0.66–0.88 / 1.03–1.38 |
| no line | below **6** | vanishes below 1 px: use a shape, not a line |

Rules:

1. **One outline per shape, never per joint.** A capsule limb is one ink stroke widened by `2×ow`, then the fill stroke. Drawing an outline at every joint produces the "spring" pattern visible in the old pack.
2. **Three flat tones per material.** Base → shade → highlight, all flat:
   - base ellipse at the shape;
   - shade ellipse offset **+15, +15**, same radius;
   - base ellipse again at **−9, −9**, 92% radius;
   - highlight disc at **−30, −30**, 30% radius.
   That leaves a shade crescent on the lower-right and a highlight on the upper-left, with no gradient.
3. **Light is top-left in sprite space.** It rotates with the body, which is correct for a 360° sprite. Never light from "screen up": after a 180° rotation it becomes a light from the feet and the figure turns inside out.
4. **Value order carries the facing at 47 px**: head lightest → torso mid → legs darkest. When the hue is lost at small size, this order is what tells you which end is the front.
5. **No baked shadow, no baked ring.** The game draws an oval `2.1r × 1.1r` at `+0.55r` in screen space. Keep the sprite's bottom edge clean so that oval is not fighting a painted one.
6. **Fringe**: transparent at the canvas edge, no opaque halo. LANCZOS from 4× leaves ~1.6–2.3% semi-transparent pixels, all inside the silhouette's anti-aliased edge. That is correct.

---

## 4. Silhouette codes

One contour idea per archetype. The test is `sheets/roster-silhouette.png`: if two archetypes are confusable in flat ink, the archetype fails regardless of colour.

### Survivors

All four share the body; they differ by **headgear mass, back mass and weapon length**, in that order of importance.

| id | contour idea (survives at 47 px) | front cue (+X) | back mass (−X) | extra |
| --- | --- | --- | --- | --- |
| `player_survivor` | cap + brim tab + boxy backpack | brim tab projecting past the head | rectangular pack | yellow shoulder patch |
| `player_soldier` | wide flat shoulder bar + helmet | helmet lip, no brim tab | square pack | shoulder pads extend the bar 12 px above and below |
| `player_woman` | ponytail breaking the back contour | hair fringe wedge | tail tip past the jacket | shoulder bar 28 px shallower (176 vs 204) |
| `player_blue` | hood roll + beanie pompom | beanie cuff | round hood bunched behind the head | cyan pompom dot |

### Enemies

| id (Arabic) | contour idea | three shape traits | read at 47 px |
| --- | --- | --- | --- |
| `normal` (عادي) | **asymmetric L**: one arm thrown forward, one folded back | round head, torn shirt triangle, uneven arms | the only enemy with a folded arm |
| `runner` (عدّاء) | **Y fork**: both arms straight forward, narrow body | lean torso, rag tail at the waist | the fork is wider than the head |
| `armored` (مدرّع) | **rectangle**: flat shoulder bar + slab shield | box torso, helmet visor, shield on the leading side | reads as a hard-edged block among round shapes |
| `brute` (ضخم) | **pear**: two shoulder balls wider than the torso, tiny head | head r 46 vs body 118, thick limbs | widest body, smallest head |
| `spitter` (بصّاق) | **circle in front**: belly pushed ahead of the head | belly r 104, head r 54, dark mouth | a green ball with a small head stuck on |
| `screamer` (صرّاخ) | **comet**: hair fan trailing back, hands at the mouth | 7 hair strands, open mouth ring, pale skin | the only one with a feathered back |
| `boss` (تيتان) | **saw**: five bone spikes around the back | spikes + horns, huge torso, bone tips | spikes read at any angle and any distance |

### Rotation: 0 / 90 / 180 / 270

The sprite is rotated by the aim angle, so **no cue may live in screen space**. Each archetype keeps three invariant cues:

1. **Head mass at the leading end**, with two eyes on the leading rim and a jaw/bill that protrudes past it.
2. **Trailing mass at the back**: legs, backpack, ponytail, hair fan, spikes. Always the darkest or most broken-up end.
3. **A left/right asymmetry** that survives 180°: the gun on one side, a shield on one side, one arm up, the rag tail on one hip.

Verified in `sheets/rotation-all.png` (56 px, all 11) and `sheets/rotation-proof.png` (88/56/47 px with the game's contact shadow). At 90° and 270° the figure reads as facing sideways because the head stays a full disc with the eyes on the front rim; at 180° the legs and backpack carry the back. What still gets ambiguous at 47 px is the **soldier vs blue** pair, which is why their headgear masses differ (flat bar vs hood roll) and not only their hues.

---

## 5. Weapons

256 × 256, muzzle +X, art fills 230–240 px of the canvas. Authored to be identified at **34–41 px** (the game draws the pickup in a 46 px square).

| id | contour idea | identification at 34 px | accent |
| --- | --- | --- | --- |
| `pistol` | short slide + big grip, overall L | shortest of the eight, grip dominates | none |
| `ak47` | long receiver + **curved** magazine + wood | warm wood blocks at both ends | wood |
| `awm` | longest thin barrel + big scope box on top | scope silhouette, unmistakable | green stock |
| `minigun` | fat barrel cluster + round drum | widest body, striped barrels | none |
| `mp40` | tube receiver + **straight** long magazine + wire stock | straight mag, wire loop at the back | none |
| `mp5` | short body + **short curved** magazine + rail stock | compact, curved mag, no wood | none |
| `rpg7` | fat tube + cone warhead | the cone is the read | rust cone |
| `shotgun` | two stacked barrels + wood pump | double tube, thick | wood |

MP40 and MP5 are the closest pair. Their difference must stay **magazine shape** (straight vs curved) and stock (wire loop vs rails); do not rely on colour, which the runtime tint flattens.

---

## 6. Technical contract (the brief missed these)

### 6.1 The runtime multiplies every sprite by a tint

`arena_game.dart` draws enemies and weapons with `ColorFilter.mode(tint, BlendMode.modulate)`. Tint is a per-id value in `zombies.json` / `weapons.json`. Modulate multiplies channels, so authored hue survives only if the tint is white.

Worked example, AK47 with tint `[230,166,102]`:

```
wood  #AC6E3C × 230/166/102 = #9B4818   (darker, redder)
metal #6E7A86 × 230/166/102 = #634F36   (becomes brown)
```

The whole weapon turns brown; "metal, dark grip, one warm accent" is lost.

Current tints that change authored identity: `charger` `[255,186,174]`, `exploder` `[255,208,158]`, `gasbag` `[218,255,174]`, `splitter` `[190,220,255]`, `reviver` `[218,192,255]`, plus `screamer` `[255,216,250]` and six weapon tints.

**Recommendation:** white tint for the base archetypes (note `screamer` itself is tinted `[255,216,250]` today, so either whiten it or bake that pink) and all 8 weapons; keep tint only for variant ids that share a texture (`charger`, `exploder`, `gasbag`, `splitter`, `reviver`, `hugger`, `leaper`, `screamer`, `boaster`), and keep those variants within ±15% of white per channel so the base silhouette still reads.

### 6.2 On-screen size

- Player: `56 × 56` rect for the whole 512 canvas. The art bbox is 406 px wide (79%), so the character reads at **~44 px**, not 56.
- Enemy: `side = radius × 2.6`. Normal `r 22` → 57 px canvas → **~42 px** visible. Brute `r 34` → 88 → **~66 px**. Titan `r 60` → 156 → **~123 px**.
- Weapon pickup: 46 px canvas, art bbox ~240/256 → **~43 px**.

If the brief's 47 / 56 / 88 px are meant as *visible character* sizes, either scale by `radius × 3.3` or let the art fill the safe circle more (max 86% by the 440 rule). State which number is the canvas and which is the character; the current code and brief disagree by ~25%.

### 6.3 Filtering

`filterQuality: low` downscaling 512 → 47 is the main source of "muddy" sprites at runtime. Use `medium`/`high`, or ship a 128 px mip for small enemies. Test on the device: Impeller and Skia differ here.

### 6.4 Pivot and attachment

`Anchor.center` on a square 512 canvas. Characters face +X and are symmetric about the horizontal axis through the pivot, so the pivot sits on the body's centre line. Do not trim the canvas to the art bbox: rotation would make the sprite jump.

Weapons are ground pickups only; the survivor's gun is **baked into the character art**. If weapons should ever appear in hand, the survivors must ship with empty hands and the weapon drawn separately at a mount point.

---

## 7. Changes I would make to the brief

1. **Add a tint policy.** Today the brief asks for hue identity while the engine multiplies hue away (§6.1). White tint for base archetypes and weapons; tint only for variants.
2. **Separate "canvas size" from "character size".** The brief says 47/56/88 px; the code draws the canvas at those sizes and the character comes out 25% smaller. Pick one contract.
3. **Define the rotation-invariant rule explicitly.** "Reads when rotated" is not enough: forbid drool, drips, cast shadows and highlights anchored to screen up.
4. **Replace "colour is functional" with "shape first, then one hue".** 16 ids on 7 textures means variants will always share a hue family; the silhouette must carry them.
5. **Add the pickup contract**: 46 px draw box, muzzle within the last 6 px, grip toward −X, no text, no baked glow.
6. **Decide whether survivors hold weapons.** Currently the gun is baked in, so a shotgun pickup never appears in hand. Either commit to that (and say so) or ship empty hands plus mount points.
7. **Spell out the safe circle's purpose.** 440/512 is 86% of the canvas; combined with `radius × 2.6` it wastes a quarter of the draw size. Either shrink the padding to 480 or scale up in code.
8. **Give the boss an exception clause.** A 2.4:1 fill on the floor is intentional; the read must come from bone spikes and size, and the UI must not put the boss over a dark red surface.
9. **Clarify the fringe rule.** "No more than 2 px transparent fringe" should read "alpha 0 at the canvas edge, no opaque halo outside the silhouette".
10. **Add portraits to the main deliverable, not "optional".** The lobby and the 16-id roster need identifiable heads; 256 px circular crops of the same kit cost little now and are expensive to retrofit.

---

## 8. Status and what I could not verify

Produced: the three samples (`player_survivor.png` 512, `zombie_brute.png` 512, `weapon_ak47.png` 256) plus the full roster from the same kit, all passing an automated check for size, alpha, edge and safe circle in `gen_art.py`.

These are **coded reference samples**, not hand-finished production art. They are original and usable as placeholders, and the geometry in `gen_art.py` is the exact spec a vector artist should redraw (same proportions, same silhouette codes, same 14 px outline).

Not verified:

- On-device appearance at 47 px with the real tint, filtering and contact shadow. The sheet uses my shadow approximation.
- Colour-blind simulation (deuteranopia/protanopia) on the final hues. The silhouette test passes in ink, which is the stronger requirement, but the hues were not simulated.
- Animation: every archetype is a single static PNG by design. No walk cycle, no attack frame.
- Arabic in-game labels over the sprites (the HUD chip sits at the top centre; the boss at 120 px can reach it).
- Frame cost of 18 × 512 RGBA textures (≈ 1 MB each decoded). Consider an atlas or 256 px for the small enemies.
