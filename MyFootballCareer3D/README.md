# My Football Career 3D

مشروع لعبة «طريقي إلى المجد» — نسخة تأسيسية قيد التطوير.

## اللاعب المختار: Mint Footballer Character

تم اختيار نموذج اللاعب الواقعي رقم 2 من Mint، بملف GLB وخاماته المضمّنة. مواصفاته المنشورة: 19,540 مثلثاً، 3 خامات نسيجية، أبعاد تقريبية 1.04 × 1.9 × 1.09 متر، وترخيص CC0.

صفحة التنزيل: https://mint.gg/free-3d-models/footballer-character

### إضافة ملف اللاعب إلى المشروع

1. نزّل ملف GLB من صفحة Mint أعلاه.
2. أنشئ مجلداً `assets` داخل `MyFootballCareer3D`.
3. سمّ الملف `mint_footballer.glb`.
4. ضعه في `MyFootballCareer3D/assets/mint_footballer.glb`.
5. افتح المشروع في Godot وانتظر استيراد الملف.

الكود أصبح يحمّل هذا المسار تلقائياً ويستبدل به مجسم اللاعب المؤقت عند وجود الملف.

**تنبيه فني مهم:** ملف Mint المنشور هو مجسم ثابت (Static Mesh)، وليس Rigged: لا يحتوي على Skeleton أو Skin Weights أو Animation Clips. لذلك تحميله يعرض شكله الواقعي، لكنه لا يجعل الأطراف تمشي أو تركض. نظام اللعبة صار يبحث عن مقاطع الحركة الشائعة ويشغلها إن كانت موجودة في GLB مستقبلاً، لكنه لا ينشئ الهيكل العظمي أو الحركات تلقائياً. يلزم تجهيز Rig وربط الأوزان في Blender، ثم إضافة حركات بشرية مناسبة وتصدير GLB جديد. لا ندّعي أن هذه الحركات أُنجزت بعد.

## الموجود حالياً في المشروع

- ملعب ثلاثي الأبعاد مع خطوط ومناطق جزاء ومرميين وشباك.
- مدرجات وسقف ودعامات ولوحات إعلانية وشاشة نتائج وأضواء كاشفة.
- 360 مجسماً للمشجعين موزعة على المدرجات، مع حركة دورية للأذرع والأجسام لإعطاء المدرجات إحساساً بالتشجيع؛ هذه حركة إجرائية بسيطة وليست محاكاة جمهور متقدمة.
- لاعب مؤقت قابل للتحريك، ويُستبدل بنموذج Mint عند إضافة الملف. أضيف التعرف على أسماء حركات Idle / Walk / Run / Kick / Celebrate إذا كانت موجودة داخل ملف اللاعب.
- كرة فيزيائية، تسديد مشحون، تمرير، مراوغة اندفاعية، خصوم وحارس مرمى.
- كاميرا تتبع اللاعب، تدوير بالسحب، وأزرار لمس.

## التشغيل

1. افتح Godot 4.2 أو أحدث.
2. اختر Import وحدد `project.godot`.
3. افتح المشروع واضغط Run.

## ملاحظة الاختبار

لم يتم بناء APK أو التحقق من تشغيل النسخة على هاتف Android في هذه المرحلة. وجود الكود في المستودع لا يعني أن المشروع اختُبر على الجهاز.


## Career progression and match results

The playable prototype now includes a timed match-end flow:
- At 00:00, player movement and match simulation stop and a result panel appears.
- Match XP is awarded for participation, goals, and the match result.
- A simple player rating progression is calculated from career XP (starting at 40, capped at 99).
- Career matches, goals, XP, and rating are saved locally in `user://career_save.cfg`.
- The result panel can start a fresh match and reset the ball, player, defenders, goalkeeper, clock, and score.

This is an early career-progression foundation, not yet a complete season, transfer, contract, or league system.
