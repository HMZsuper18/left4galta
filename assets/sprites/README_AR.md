# أصول اللعبة — اقرأ ده قبل ما تعدّل

- **عدّل هنا:** `{type}/{name}/{keyframe}/001.svg`، وكل جزء جوه الملف طبقة باسمه.
- **متعملش تعديل في:** `runtime/`، دي نسخة اللعبة وتتولّد تلقائي.
- **بعد أي تعديل:**

```bash
python3 tools/build_sprites.py --from-svg
```

- **الدليل الكامل:** [docs/VECTORCRAFT_AR.md](../../docs/VECTORCRAFT_AR.md)
- **إعادة التوليد من الكود:** `python3 tools/export_sprites.py` (بيحمي تعديلاتك، و`--force` بيكتب فوقها).
- **الصيغ:** SVG 1.1 بطبقات، كانفس ٤× المقاس (٢٠٤٨ للشخصية، ١٠٢٤ للسلاح)، اتجاه +X. الـ PNG للمعاينة ونسخة اللعبة.
- **الطبقات:** `legs`, `body`, `head`, `arms`, `hands`, `hair`, `details`، وللسلاح `barrel`, `magazine`, `grip`, `stock`, `sight`، وللتايلز `artwork`.
