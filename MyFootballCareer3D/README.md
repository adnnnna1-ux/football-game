# My Football Career 3D

مشروع لعبة «طريقي إلى المجد» — نسخة تأسيسية قيد التطوير.

## الأصول ثلاثية الأبعاد الحقيقية

تم تجهيز GitHub Actions لجلب ملفي GLB المرخصين CC0 مباشرة إلى المشروع:
- الملعب: `assets/environment/football-stadium.glb` — ملعب كامل مع عشب طبيعي ومدرجات وسقف وإنارة.
- اللاعب: `assets/mint_footballer.glb` — لاعب واقعي بخاماته المضمّنة.

صفحات المصدر:
- https://www.innerscene.com/tools/library/3d-parts/football-stadium-f7b93967
- https://mint.gg/free-3d-models/footballer-character

عند تشغيل سير العمل **Import real 3D assets** من تبويب Actions في GitHub، يتحقق من ترويسة GLB ثم يضيف الملفات إلى فرع `career-3d-rebuild`. لم يتم تأكيد تنزيل الملفات أو دمجها بعد؛ ذلك يتوقف على نجاح تشغيل GitHub Actions.

**تنبيه اللاعب:** نموذج Mint المنشور Static Mesh، لا يحتوي على Skeleton أو Skin Weights أو Animation Clips. سيظهر كنموذج ثلاثي الأبعاد ثابت؛ لا يمكن وصفه بأنه لاعب متحرك قبل عمل Rig وإضافة حركات فعلية وتصدير نسخة جديدة.

## الموجود حالياً في المشروع

- ملعب ثلاثي الأبعاد تأسيسي بخطوط ومناطق جزاء ومرميين.
- مدرجات وسقف ولوحات إعلانية وشاشة نتائج وأضواء كاشفة إجرائية.
- 360 مجسماً إجرائياً للمشجعين مع حركة دورية بسيطة.
- لاعب مؤقت قابل للتحريك، ويُستبدل بنموذج Mint عند وجود الملف. يتعرف الكود على مقاطع Idle / Walk / Run / Kick / Celebrate إذا كانت مضمّنة في النموذج.
- كرة فيزيائية، تسديد مشحون، تمرير، مراوغة اندفاعية، خصوم وحارس مرمى.
- كاميرا تتبع اللاعب، تدوير بالسحب، وأزرار لمس.
- نتيجة مباراة وتقدم أولي للاعب وحفظ محلي للمسيرة.

## التشغيل

1. افتح Godot 4.2 أو أحدث.
2. اختر Import وحدد `project.godot`.
3. افتح المشروع واضغط Run.

## ملاحظة الاختبار

لم يتم بناء APK أو التحقق من تشغيل النسخة على هاتف Android في هذه المرحلة. وجود الكود في المستودع لا يعني أن المشروع اختُبر على الجهاز.

## Career progression and match results

The prototype includes a timed match-end flow:
- At 00:00, player movement and match simulation stop and a result panel appears.
- Match XP is awarded for participation, goals, and the match result.
- Player rating progression is calculated from career XP (starting at 40, capped at 99).
- Career matches, goals, XP, and rating are saved locally in `user://career_save.cfg`.
- The result panel can start a fresh match and reset the ball, player, defenders, goalkeeper, clock, and score.

This is an early career-progression foundation, not yet a complete season, transfer, contract, or league system.
