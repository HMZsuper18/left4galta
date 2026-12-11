# أصول ليفت فور جلطة — الدليل الكامل

كل أسيت في اللعبة، مقاسه، مكانه، وإزاي يتعمل تاني. مكتوب على حالة `main` عند الكوميت `d1eb674`.

- الريبو: `/home/hamzah/develop/left4galta_flutter`
- مجلد الأصول داخل اللعبة: `assets/` — ٧٤ ملف، ٤ ميجا تقريبًا
- مصدر الرسم الكامل: `/home/hamzah/OpenBot/Shared/left4galta/art/`
- دليل الستايل: `docs/design/STYLE_CARD.md` + `docs/ASSETS.md`

> قاعدة واحدة تحكم كل حاجة: الرسم كله **top-down** والوش ناحية **+X**، واللعبة بتلف الصورة على زاوية التصويب. مفيش ظل ولا حلقة فريق ولا فلاش داخل الصورة.

---

## 1. شجرة المجلدات

```
left4galta_flutter/
├─ assets/
│  ├─ sprites/
│  │  ├─ characters/{name}/idle/001.svg+png     ← ١١ صورة ٥١٢×٥١٢
│  │  ├─ zombies/{name}/{walk|attack|death}/    ← ٧٧ فريم ٥١٢ بطبقات
│  │  ├─ weapons/{name}/idle/001.svg+png        ← ٨ أسلحة ٥١٢×٥١٢؟ لا، ٢٥٦
│  │  ├─ tiles/{name}/idle/001.svg+png          ← ٤ تايلز ٦٤×٦٤
│  │  └─ runtime/                               ← نسخة اللعبة (أتلسات وPNG)
│  ├─ ui/
│  │  ├─ avatars/       ٤ صور    ١٦٠×١٦٠
│  │  ├─ cover_*.png    ٣ أغلفة  ١٢٠٠×٥٤٠
│  │  └─ bg_menu.png    ١ صورة   ٢٠٤٨×١١٥٢ (مش مستخدمة)
│  ├─ icons/            ٤ صور    لوجو + سبليش
│  ├─ audio/            ٢٤ ملف WAV
│  ├─ data/             ٤ ملفات JSON
│  └─ fonts/            Cairo × ٣ + رخصة OFL
├─ docs/assets/         معاينات مولدة من السكريبت
└─ tools/
   ├─ gen_galta_arcade.py   يولّد الشخصيات والأسلحة
   └─ generate_app_icon.py  يولّد أيقونة التطبيق والسبليش

Shared/left4galta/art/
├─ designer/     المصدر الأصلي للستايل + gen_art.py + العينات
├─ animation/    ٧٧ فريم ٥١٢ + سكريبتات التوليد والتحقق + مجلد export
└─ ui-icons/     كيت أيقونات الواجهة (SVG + PNG + بورت Dart)
```

تينك الـ HUD مش PNG في اللعبة: الكيت متحوّل لـ `CustomPainter` في `lib/ui/widgets/galta_icons.dart`.

---

## 2. جدول الملخص

| النوع | العدد | المقاس / الصيغة | فين في اللعبة | إزاي يتعمل |
|---|---|---|---|---|
| لاعيبة | ٤ | ٥١٢×٥١٢ SVG بطبقات + PNG | `assets/sprites/characters/player_*/idle/` | `tools/export_sprites.py` |
| زومبي (ستيل) | ٧ | ٥١٢×٥١٢ SVG بطبقات + PNG | `assets/sprites/characters/zombie_*/idle/` | نفس الأمر |
| أنيميشن زومبي | ٧٧ فريم | ٥١٢×٥١٢ SVG بطبقات + PNG | `assets/sprites/zombies/zombie_*/` | `tools/art/gen_anim.py` ثم `export_sprites.py` |
| أسلحة | ٨ | ٢٥٦×٢٥٦ SVG + PNG | `assets/sprites/weapons/weapon_*/idle/` | نفس الأمر |
| تايلز | ٤ | ٦٤×٦٤ PNG + SVG غلاف | `assets/sprites/tiles/*/idle/` | مصدر خارجي غير موثّق (شوف §١٣) |
| نسخة اللعبة | ٣٠ ملف | PNG + أطلس | `assets/sprites/runtime/` | `tools/build_sprites.py` |
| أغلفة الأنماط | ٣ | ١٢٠٠×٥٤٠ PNG | `assets/ui/cover_*.png` | مصدر غير موثّق |
| أفاتارات اللوبي | ٤ | ١٦٠×١٦٠ PNG | `assets/ui/avatars/player_*.png` | مصدر غير موثّق |
| أيقونة اللعبة | ٤ | ٥١٢ و ٤٣٢ | `assets/icons/` | `tools/generate_app_icon.py` |
| أيقونات HUD | ١١ | viewBox ٦٤، SVG + PNG | كود Dart مش صور | `Shared/.../ui-icons/gen_icons.py` |
| صوت | ٢٤ | WAV، ٢٢٠٥٠ هرتز، مونو | `assets/audio/` | مفيش سكريبت توليد محفوظ (شوف §٨) |
| بيانات | ٤ | JSON | `assets/data/` | مكتوبة بالإيد / مولدة |
| خطوط | ٣ | TTF | `assets/fonts/` | Cairo، رخصة OFL |

---

## 3. الشخصيات — لاعيبة وزومبي

**المواصفات**

| حاجة | القيمة |
|---|---|
| المقاس | ٥١٢×٥١٢ RGBA |
| الاتجاه | +X، والرأس في المقدمة |
| مساحة الرسم | جوه دايرة آمنة قطرها ٤٤٠ بكسل في نص الكانفس |
| الخط الخارجي | ١٤ بكسل عند ٥١٢، والتفاصيل ٦–٨ |
| التظليل | ٣ تونات مسطحة لكل خامة، النور من أعلى الشمال في مساحة الصورة |
| ممنوع | ظل مرسوم، حلقة فريق، فلاش فوهة، تلوين وقت اللعب |

**الملفات**

| اللاعب | الفكرة من السيلويت |
|---|---|
| `player_survivor.png` | كاب + حافة + شنطة مربعة |
| `player_soldier.png` | كتف مسطح + خوذة خضراء + جاكيت رملة |
| `player_woman.png` | ديل شعر خارج الظهر + SMG قصير |
| `player_blue.png` | هود + بوم بوم |

| الزومبي | الفكرة من السيلويت |
|---|---|
| `zombie_normal.png` | دراع قدام ودراع مطوية |
| `zombie_runner.png` | الاتنين قدام + خرقة ورا |
| `zombie_armored.png` | كتف مسطح + درع |
| `zombie_brute.png` | جسم كمثرى + كتفين كورة + راس صغيرة |
| `zombie_spitter.png` | كرش قدام الراس + حمض سايل |
| `zombie_screamer.png` | شعر مفتوح + إيدين على البق |
| `zombie_boss.png` | حواف عضم على الظهر |

**إزاي تتعمل**

```bash
cd /home/hamzah/develop/left4galta_flutter
python3 tools/export_sprites.py
```

السكريبت بيرسم من أشكال أولية (PIL بـ ٤× supersampling)، ويسجّل نفس الرسم كطبقات SVG، وبيكتب:

- الشجرة الجديدة `assets/sprites/{type}/{name}/{keyframe}/`
- نسخة اللعبة في `assets/sprites/runtime/`
- ملف `assets/sprites/_contact-sheet.png` للمعاينة

بعد أي تعديل SVG: `python3 tools/build_sprites.py --from-svg`.

> ملاحظة: الـ docstring جوه السكريبت لسه بيقول `python3 gen_art.py`. الصح هو اسم الملف الحالي `gen_galta_arcade.py`.

**فين بتستخدم**

`lib/game/flame/arena_game.dart` بيحمّل صور الزومبي على ١٦٠ بكسل واللاعبين على ١٢٨، وبعدها بيقيس نسبة الجسم الظاهر عشان يحجم البيدق بحجم الجسم مش بحجم الكانفس.

**الـ ١٦ نوع زومبي بيستخدموا ٧ صور بس** عن طريق `assets/data/zombies.json`:

| النوع | الصورة |
|---|---|
| normal, runner | `zombie_normal`, `zombie_runner` |
| armored | `zombie_armored` |
| brute, charger | `zombie_brute` |
| spitter, exploder, gasbag, splitter | `zombie_spitter` |
| screamer, banshee, hugger, reviver | `zombie_screamer` |
| titan, boaster | `zombie_boss` |

لو عايز نوع جديد بشكل مختلف، لازم صورة جديدة في `characters/` + سطر في `zombies.json` + أطلس في `zombies/anim/`.

---

## 4. أنيميشن الزومبي

**التقسيمة:** كل أطلس ١١٥٢×٣٨٤، شبكة ٦ أعمدة × ٢ صف، الخلية ١٩٢×١٩٢.

| الصف | الخانات |
|---|---|
| الأول | walk 0، walk 1، walk 2، walk 3، attack 0، attack 1 |
| التاني | attack 2، death 0، death 1، death 2، death 3، فاضية |

| الحالة | الفريمات | السرعة | ملاحظات |
|---|---|---|---|
| walk | ٤ | ٨ fps | إزاحة طور لكل زومبي، فالمجموعة بتمشي مش زي الجيش |
| attack | ٣ | ١٠ fps | متوصلة بـ `attackT` المتزامن، فالجيست بيشوف نفس الحركة |
| death | ٤ | ٨ fps | آخر فريم ثابت ٣ فريمات ثم يختفي |

**البيانات:** `assets/data/zombie_anim.json` — فيه `frameSize: 192`، `columns: 6`، بداية وعدد وسرعة كل حالة، و`deathHold: 3`.

**المصدر والملفات الكاملة**

```
Shared/left4galta/art/animation/
├─ frames/<texture>/<texture>_<state>_<i>.png   ٧٧ فريم ٥١٢
├─ gen_anim.py          يولّد الفريمات من نفس هندسة gen_art.py
├─ make_sheets.py       كونتاكت شيت
├─ make_preview.py      GIF معاينة
├─ verify.py            يتحقق من المقاس والشفافية والدايرة الآمنة
└─ export/              الأطلس النهائي اللي بيتشحن
```

**إعادة التوليد**

```bash
cd /home/hamzah/OpenBot/Shared/left4galta/art/animation
python3 gen_anim.py
python3 make_sheets.py
python3 make_preview.py
python3 verify.py        # لازم يطلع ALL OK
```

**تجميع الأطلس** (الأمر ده متأكد منه: الناتج مطابق للنسخة المشحونة بالبكسل)

```bash
cd /home/hamzah/develop/left4galta_flutter
python3 - <<'PY'
from PIL import Image
import os, shutil
SRC = '/home/hamzah/OpenBot/Shared/left4galta/art/animation/frames'
DST = 'assets/sprites/runtime/zombies/anim'
for name in sorted(os.listdir(SRC)):
    order = ([f'{name}_walk_{i}.png' for i in range(4)]
           + [f'{name}_attack_{i}.png' for i in range(3)]
           + [f'{name}_death_{i}.png' for i in range(4)])
    atlas = Image.new('RGBA', (1152, 384), (0, 0, 0, 0))
    for idx, frame in enumerate(order):
        im = Image.open(os.path.join(SRC, name, frame)).convert('RGBA')
        atlas.alpha_composite(im.resize((192, 192), Image.LANCZOS),
                              ((idx % 6) * 192, (idx // 6) * 192))
    atlas.save(os.path.join(DST, f'{name}.png'), optimize=True)
shutil.copy('/home/hamzah/OpenBot/Shared/left4galta/art/animation/zombie_anim.json',
            'assets/data/zombie_anim.json')
PY
```

**ليه أطلس مش ٧٧ صورة؟** ٧٧ فريم ٥١٢×٥١٢ بيفكوا في الرام لحوالي ٧٧ ميجا. الأطلس بـ ١٩٢ بيخلي الحجم ١.٣ ميجا على القرص، وعرض الصورة ١١٥٢ أقل من حد ٢٠٤٨ القديم في موبايلات كتير. الرسم بيتجمع في draw call لكل نوع زومبي.

**الفولباك:** لو أطلس ناقص، اللعبة بترجع للصورة الثابتة `zombie_*.png` ومش بتقع.

---

## 5. الأسلحة

٨ صور، ٢٥٦×٢٥٦ RGBA، الفوهة ناحية +X، وجزيرة ألفا واحدة لكل سلاح.

| الملف | السلاح | المخزن | الطلقات |
|---|---|---|---|
| `weapon_pistol.png` | مسدس | ١٢ | فردي |
| `weapon_ak47.png` | AK-47 | ٣٠ | أوتوماتيك |
| `weapon_mp5.png` | MP5 | ٣٠ | أوتوماتيك |
| `weapon_mp40.png` | MP40 | ٣٢ | أوتوماتيك |
| `weapon_shotgun.png` | شوزن | ٦ | فردي |
| `weapon_awm.png` | AWM | ٥ | فردي |
| `weapon_rpg7.png` | RPG-7 | ١ | فردي |
| `weapon_minigun.png` | مينيغان | ١٠٠ | أوتوماتيك |

- `assets/data/weapon_frames.json` بيخزن مستطيل البكسل الظاهر لكل سلاح بصيغة `[x, y, w, h]`، عشان اللعبة تقص الفراغ الشفاف.
- وقت اللعب البيكاب بيترسم بارتفاع ١٩ بكسل ثابت، والعرض من نسبة المستطيل، فالمسدس يفضل قصير والشوزن طويل.
- ممنوع تلوين وقت اللعب. الاستثناء الوحيد الموجود حاليًا: المولوتوف، وده شوف الملاحظة تحت.

> **نقص حقيقي:** المولوتوف ملوش صورة. الكود بياخد صورة المسدس ويلوّنها برتقالي (`arena_game.dart` — `_weaponSprites[pickup.weaponId] ?? pistol`). محتاج صورة زجاجة ٢٥٦×٢٥٦ وسطر في `weapon_frames.json`.

---

## 6. التايلز والأرضية

٤ تايلز ٦٤×٦٤ في `assets/sprites/tiles/*/idle/`:

| الملف | مستخدم؟ | ملاحظة |
|---|---|---|
| `floor_grass/idle/001.png` | آه | أرضية الساحة |
| `wall_dark/idle/001.png` | آه | حواجز الساحة |
| `bench/idle/001.png` | لأ | مش مستخدم في الكود |
| `crate.png` | لأ | مش مستخدم في الكود |

الأرضية مش بتترسم تايل تايل كل فريم: `arena_game.dart` بيخبز الساحة كلها (١٩٢٠×١١٥٢) في صورة واحدة مرة واحدة، وبعدها بيرسم الجزء الظاهر بس.

> **نقص حقيقي:** كل الفصول الخمسة (الغابة، المستنقع، المدينة، المصنع، الطريق) بتستخدم نفس العشب والحيطة. محتاج سِت تايلز لكل بيوم، ٦٤×٦٤ قابلة للتكرار بدون خطوط، + بروبس (شجرة، صخرة، برميل، عربية).

---

## 7. الواجهة والأيقونات

**الأغلفة والأفاتارات**

| الملف | المقاس | الاستخدام |
|---|---|---|
| `cover_story.png` | ١٢٠٠×٥٤٠ | كارت نمط القصة |
| `cover_1v1.png` | ١٢٠٠×٥٤٠ | كارت ١ ضد ١ |
| `cover_2v2.png` | ١٢٠٠×٥٤٠ | كارت ٢ ضد ٢ |
| `avatars/player_0..3.png` | ١٦٠×١٦٠ | مقاعد اللوبي |
| `bg_menu.png` | ٢٠٤٨×١١٥٢ | **مش مستخدم** في أي شاشة |

**كيت أيقونات HUD**

١١ أيقونة (reload, interact, pause, fire, knife, throw, revive, settings, back, close, back_ltr). المصدر في:

```
/home/hamzah/OpenBot/Shared/left4galta/art/ui-icons/
├─ gen_icons.py       مصدر الحقيقة
├─ icons.svg          كل الأيقونات في شبكة ٥×٣
├─ svg/               أيقونة لكل ملف، viewBox ٦٤
├─ png/24|32|48|64/   تصدير شفاف
├─ icon_paths.json    الأشكال والألوان وسُمك الخط
├─ galta_icons.dart   بورت CustomPainter
└─ SPEC.md            المواصفات الكاملة
```

إعادة التوليد:

```bash
cd /home/hamzah/OpenBot/Shared/left4galta/art/ui-icons
python3 gen_icons.py && python3 make_sheets.py && python3 make_dart.py && python3 verify.py
```

بعدها انقل `galta_icons.dart` لـ `lib/ui/widgets/`، **واحتفظ بإصلاح سطر واحد**: النسخة المولدة فيها `fill..color = fillColor;` والنسخة اللي في اللعبة `fill.color = fillColor;` (تعديل analyzer). أي إعادة توليد بتمسحه.

القواعد اللي مينفعش تتكسر:

1. خط الحبر الأول، وبعدها تعبئة اللون، لكل شكل.
2. الكانفس ٦٤، والتكبير `size / 64`، والحبر ١.٣١ / ١.٧٥ / ٢.٦٣ بكسل عند ٢٤ / ٣٢ / ٤٨.
3. الأيقونات المركبة: كل الحبر الأول وبعدها كل الكريم.
4. كريم `#E6D6B8` وحبر `#0D0B0A` ثابتين، أكسنت واحد، ممنوع تلوينهم بلون اللعب.
5. كل حاجة بتتجه +X، و`back` بيشاور يمين للعربي، ويتعكس بس في الإنجليزي.

**أيقونة التطبيق والسبليش**

```bash
cd /home/hamzah/develop/left4galta_flutter
python3 tools/generate_app_icon.py
dart run flutter_launcher_icons
dart run flutter_native_splash
```

السكريبت بيرسم ٥١٢ للوجو و٤٣٢ للطبقات (خلفية، مقدمة، مونوكروم). إعدادات السبليش في `pubspec.yaml`: لون `#061a21` وصورة `icon_foreground.png`.

---

## 8. الصوت

٢٤ ملف WAV، كلهم **PCM 16-bit، ٢٢٠٥٠ هرتز، مونو**. المجموع ٤٢٨ كيلو.

| المجموعة | الملفات والمدة |
|---|---|
| طلقات (٨) | `shot_pistol` ٠.١٦ — `shot_ak` ٠.١٤ — `shot_mp5` ٠.١١ — `shot_mp40` ٠.١٢ — `shot_shotgun` ٠.٣٢ — `shot_awm` ٠.٤٠ — `shot_rpg` ٠.٥٠ — `shot_minigun` ٠.٠٩ |
| زومبي (٣) | `zombie_hit` ٠.١٢ — `zombie_attack` ٠.٥٠ — `zombie_death` ٠.٨٠ |
| اللاعب (٧) | `reload` ٠.٥٠ — `empty` ٠.٠٤ — `knife` ٠.٢٢ — `throw` ٠.٢٥ — `molotov` ٠.٥٠ — `downed` ٠.٥٠ — `revive` ٠.٤٥ |
| عالم وواجهة (٥) | `explosion` ١.٠٠ — `pickup` ٠.١٨ — `join` ٠.١٦ — `match_end` ٠.٧٠ — `ui_click` ٠.٠٧ |
| مش مستخدم | `fire_loop` ١.٠٠ (متسجل في القائمة بس مفيش حدث بيشغله) |

**إزاي بتشتغل:** `lib/services/audio_service.dart` بيستخدم SoundPool على أندرويد، مش مشغل لكل صوت. الأصوات بتتجمّع في pools من أول استخدام، وفيه سقف ١٢ صوت قتالي في الثانية، وبلاي واحد لنفس الملف كل ٥٥ مللي للقتال و٤٠ مللي لغير القتال. السقف ده مهم: قبل كده كل طلقة كانت بتعمل AudioTrack وده كان بيخنق الـ main thread.

**إزاي تعمل صوت جديد:** مفيش سكريبت توليد محفوظ للملفات الحالية، فدي الطريقة الموصى بها مش خط أنابيب موجود:

1. سجّل أو صمّم المقطع.
2. صدّره WAV، ٢٢٠٥٠ هرتز، مونو، ١٦-bit.
3. اقصّ الصمت من الأول والآخر، وخلي الذروة عند −٣ dBFS أو أقل.
4. خلي صوت القتال تحت ١ ثانية، واللوب تحت ٢ ثانية بلا فجوة.
5. حطه في `assets/audio/`، وأضف الاسم في `Sfx` و`_all` جوه `audio_service.dart`.

**ناقص:** مفيش موسيقى ولا أمبيانس، ولا أصوات مختلفة لكل نوع زومبي، و`fire_loop` مستني حدث (نار المولوتوف أرضًا).

---

## 9. البيانات والخطوط

| الملف | المحتوى |
|---|---|
| `weapons.json` | ٨ أسلحة: ضرر، معدل نيران، انتشار، مدى، إعادة تذخير، مخزن، أوتوماتيك، صورة، تينت |
| `zombies.json` | ١٦ نوع: صحة، سرعة، ضرر، مدى هجوم، نصف قطر، مقياس، صورة، سلوك |
| `zombie_anim.json` | مقاس الخلية، الأعمدة، حالات الأنيميشن، سرعاتها، مدة ثبات الموت |
| `weapon_frames.json` | مستطيل البكسل الظاهر لكل سلاح |

`GameData` في `lib/services/game_data.dart` بيقرأ الأربعة مرة واحدة عند الإقلاع.

**الخط:** Cairo Regular / Bold 700 / Black 900 من `assets/fonts/`، والرخصة كاملة في `OFL.txt` ومعلنة في `pubspec.yaml` عشان تتحزم في الـ APK.

---

## 10. خط الأنابيب كامل

```mermaid
flowchart LR
  A[gen_art.py<br/>هندسة أساسية] --> B[gen_galta_arcade.py<br/>١١ شخصية + ٨ أسلحة]
  A --> C[gen_anim.py<br/>٧٧ فريم أنيميشن]
  C --> D[تجميع أطلس<br/>١٩٢ خلية]
  B --> E[assets/sprites/]
  D --> E
  F[gen_icons.py<br/>كيت HUD] --> G[galta_icons.dart]
  G --> H[lib/ui/widgets/]
  I[generate_app_icon.py] --> J[assets/icons/]
  E --> K[flutter build apk]
  H --> K
  J --> K
```

أوامر كاملة من الصفر:

```bash
# ١ الشخصيات والأسلحة
cd /home/hamzah/develop/left4galta_flutter
python3 tools/gen_galta_arcade.py

# ٢ أنيميشن الزومبي
cd /home/hamzah/OpenBot/Shared/left4galta/art/animation
python3 gen_anim.py && python3 make_sheets.py && python3 make_preview.py && python3 verify.py

# ٣ تجميع الأطلس (السكريبت في §٤)

# ٤ أيقونات الواجهة
cd /home/hamzah/OpenBot/Shared/left4galta/art/ui-icons
python3 gen_icons.py && python3 make_sheets.py && python3 make_dart.py && python3 verify.py

# ٥ أيقونة التطبيق والسبليش
cd /home/hamzah/develop/left4galta_flutter
python3 tools/generate_app_icon.py
dart run flutter_launcher_icons && dart run flutter_native_splash

# ٦ التحقق
flutter analyze && flutter test
flutter build apk --release --target-platform android-arm64
```

---

## 11. اللي ناقص فعلًا (مرتب بالأولوية)

| # | الناقص | ليه مهم | المقاس المقترح | فين يتحط |
|---|---|---|---|---|
| ١ | أنيميشن اللاعبين | اللاعبين ستيل وبيلفوا بس؛ الزومبي متحركين، فالفارق واضح | ٤ فريم مشي + ٣ هجوم/تصويب لكل لاعب، أطلس ٦×٢ | `assets/sprites/characters/<name>/<state>/` |
| ٢ | صورة المولوتوف | حاليًا صورة مسدس برتقالي | ٢٥٦×٢٥٦ زجاجة + قماشة | `weapons/` + `weapon_frames.json` |
| ٣ | تايلز للفصول | ٥ فصول بنفس العشب والحيطة | ٦ تايلز ٦٤×٦٤ لكل بيوم + بروبس | `assets/sprites/tiles/<biome>_<slot>/idle/` |
| ٤ | موسيقى وأمبيانس | الساحة صامتة غير المؤثرات | لوب ٣٠–٦٠ ثانية، OGG أو WAV خفيف | `assets/audio/music/` |
| ٥ | أصوات زومبي متنوعة | كل الأنواع بصوت واحد | ٢–٣ تنويعات للهجوم والموت | `assets/audio/zombie/` |
| ٦ | أيقونات شاشات النتائج والإيقاف | لسه فيها أيقونات Material | من نفس كيت HUD | `lib/ui/widgets/` |
| ٧ | أغلفة الفصول | الأغلفة للأنماط بس | ١٢٠٠×٥٤٠ لكل فصل | `assets/ui/chapters/` |
| ٨ | تنضيف غير المستخدم | `bg_menu`, `bench`, `crate`, `fire_loop` مش مستخدمين | — | يشيل أو يوصّل |

**ملاحظة على الأفاتارات:** الأربعة صور قديمة من أول كوميت، مش متولدة من كيت Galta Arcade الحالي. لو اللاعيبة اتغيروا، الافاتار لازم يتولد من نفس الصورة.

---

## 12. قواعد لازم تتطبق على أي أسيت جديد

- [ ] الاتجاه +X، والرأس في المقدمة، والعينين على الحرف الأمامي.
- [ ] مفيش ظل ولا حلقة ولا فلاش جوه الصورة؛ اللعبة بترسمهم.
- [ ] الخط الخارجي ١٤ بكسل عند ٥١٢، والتفاصيل مش أقل من ٦.
- [ ] الرسم جوه دايرة ٤٤٠، والحرف شفاف.
- [ ] ٣ تونات مسطحة، والنور من أعلى الشمال في مساحة الصورة.
- [ ] لون أكسنت واحد لكل شخصية.
- [ ] اختبر السيلويت بالأسود فقط: لازم يتعرف من الشكل مش من اللون.
- [ ] اختبر عند ٤٧ و٥٦ و٨٨ بكسل، مش عند ٥١٢ بس.
- [ ] الأطلس عرضه ≤ ٢٠٤٨، والخلية قوة ٢ (١٩٢ أو ٢٥٦).
- [ ] أي صورة جديدة تتضاف في `pubspec.yaml` تحت `assets:` وإلا مش هتتشحن.

---

## 13. الترخيص والحالة الحقيقية

`THIRD_PARTY_NOTICES.md` فيه تحذير قديم إن الشخصيات والأسلحة خروج Flash/Animate، وده **مش صحيح على الشجرة الحالية**: الشخصيات والأسلحة الحالية متولدة بـ `tools/gen_galta_arcade.py` من أشكال أولية، يعني شغل خاص بالمشروع.

اللي لسه غير موثّق ويحتاج قرار قبل أي نشر عام:

| المجموعة | الحالة |
|---|---|
| `assets/sprites/tiles/*/idle/` | ميتاداتا Photoshop/ImageReady، غالبًا تايلز خارجية |
| `assets/ui/` | مفيش ميتاداتا ولا إسناد |
| `assets/audio/` | مفيش ميتاداتا ولا إسناد |
| `assets/icons/` | متولدة في الريبو، شغل خاص |
| الشخصيات والأسلحة والأنيميشن | متولدة في الريبو، شغل خاص |
| خط Cairo | OFL 1.1، آمن مع حفظ النص |

عشان كده الريبو مش قابل لإعادة التوزيع كامل لحد ما الثلاث مجموعات تتوثق أو تتبدل بشغل خاص. أنسب حل: إعادة رسم التايلز والأغلفة والأصوات بنفس كيت Galta Arcade، وبعدها يتحدّث `THIRD_PARTY_NOTICES.md` ويبقى كله شغل المشروع.

---

## 14. مراجع سريعة

| حاجة | المسار |
|---|---|
| دليل الأصول الإنجليزي | `docs/ASSETS.md` |
| كارت الستايل الكامل | `docs/design/STYLE_CARD.md` |
| معاينات الشخصيات والأسلحة | `docs/assets/` |
| كيت الأنيميشن | `Shared/left4galta/art/animation/` |
| كيت أيقونات HUD | `Shared/left4galta/art/ui-icons/` |
| مواصفات الأيقونات | `Shared/left4galta/art/ui-icons/SPEC.md` |
| إشعارات الطرف الثالث | `THIRD_PARTY_NOTICES.md` |
