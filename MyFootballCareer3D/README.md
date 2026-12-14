# My Football Career 3D

مشروع لعبة «طريقي إلى المجد» — نسخة ثلاثية الأبعاد قيد التطوير والاختبار الآلي.

## اللاعب ثلاثي الأبعاد والحركة

أصبح الكود يعطي الأولوية للاعب بشري **Rigged** يحتوي هيكلاً عظمياً ومقاطع حركة، ثم يستخدم نموذج Mint الثابت كخيار بصري احتياطي فقط.

### النموذج البشري المتحرك المقترح
- الاسم: Footballer by vinish.dev.
- الصيغة: GLB.
- التفاصيل المنشورة: 13,880 مثلثاً، ارتفاع 1.8 متر، هيكل عظمي بشري من 17 عظمة.
- الحركات المضمّنة: Idle وWalk وRun.
- الترخيص: CC BY 4.0، يتطلب إضافة نسبة العمل إلى صاحبه في اعتمادات اللعبة.

صفحة النموذج والترخيص:
https://vinish.dev/free-3d-models/athletes

**تم التحقق من وجود ملف النموذج داخل المستودع بالفعل**:
`MyFootballCareer3D/assets/characters/footballer.glb` (نحو 705 KB).
الكود يحمّل هذا الملف أولاً بوصفه اللاعب الأساسي، ويضيف رقم القميص 10، ثم يشغّل مقاطع Idle/Walk/Run عبر AnimationPlayer عند توفرها.

اعتماد مطلوب داخل اللعبة:
"Footballer" by vinish.dev (https://vinish.dev/free-3d-models/), CC BY 4.0.

اعتماد مطلوب داخل اللعبة:
"Footballer" by vinish.dev (https://vinish.dev/free-3d-models/), CC BY 4.0.

**حدود الحركة الحالية:** النموذج يوفر Idle وWalk وRun. لا يحتوي المصدر المنشور على حركة كرة قدم مخصصة للركل أو الاحتفال؛ حالياً يستخدم الكود Run عند طلب Kick وIdle عند طلب Celebrate كحل مؤقت، وليس كحركتين مخصصتين. يجب إضافة مقاطع Kick وCelebrate لاحقاً.

### نموذج Mint الاحتياطي
- صفحة: https://mint.gg/free-3d-models/footballer-character
- GLB واقعي، 19,540 مثلثاً، 3 خامات نسيجية، ترخيص CC0.
- هذا النموذج ثابت ولا يحتوي Skeleton أو Skin Weights أو Animation Clips. لذلك لا يُستخدم كخيار الحركة الأول، ولا ندّعي أنه يتحرك.

## الملعب ثلاثي الأبعاد

سير عمل GitHub Actions باسم **Import real 3D assets** يجلب ملف الملعب GLB من Innerscene وملف Mint الاحتياطي إلى:
- `assets/environment/football-stadium.glb`
- `assets/mint_footballer.glb`

صفحة الملعب:
https://www.innerscene.com/tools/library/3d-parts/football-stadium-f7b93967

لم يتم تأكيد نجاح تنزيل هذه الأصول حتى الآن. نموذج Footballer rigged من vinish.dev يحتاج تنزيله من صفحة النموذج ووضعه في المسار الموضح أعلاه.

## الموجود حالياً في المشروع

- حركة لاعب أساسية، كاميرا تتبع، تحكم لمس وسحب لتدوير الكاميرا.
- كرة فيزيائية، تسديد مشحون، تمرير ومراوغة.
- فريقان مبدئياً بتشكيلة 11 ضد 11، مع زملاء يتحركون للمساندة وخصوم يضغطون وحارسي مرمى.
- ملعب تأسيسي وخطوط ومرميان ومدرجات إجرائية ولوحات وأضواء.
- جمهور إجرائي بحركة بسيطة.
- نتيجة مباراة، شوطان مع استراحة، قائمة إيقاف واستئناف، إحصاءات أولية، تقدم لاعب وحفظ محلي للمسيرة.

## التشغيل

1. افتح Godot 4.2 أو أحدث.
2. اختر Import وحدد `project.godot`.
3. ضع ملف اللاعب rigged في المسار أعلاه.
4. افتح المشروع واضغط Run.

## ملاحظة الاختبار

يستخدم المستودع GitHub Actions لتشغيل Godot 4.2.2 headless، والتحقق من تحميل المشروع، ثم تصدير APK arm64 ورفعه كـ Artifact عند نجاح كل الخطوات. نجاح الاختبار headless لا يغني عن اختبار الرسوم والأداء والتحكم على هاتف Android حقيقي. لا تُعتبر نسخة APK جاهزة إلا بعد نجاح خطوة التصدير ورفع الـ Artifact.

## Career progression and match results

The prototype includes a timed match-end flow:
- At 00:00, player movement and match simulation stop and a result panel appears.
- Match XP is awarded for participation, goals, and the match result.
- Player rating progression is calculated from career XP (starting at 40, capped at 99).
- Career matches, goals, XP, and rating are saved locally in `user://career_save.cfg`.
- The result panel can start a fresh match and reset the ball, player, defenders, goalkeeper, clock, and score.

This is an early career-progression foundation, not yet a complete season, transfer, contract, or league system.


## ما لم يكتمل بعد

- حركات كرة قدم أصلية للركل والتمرير والاحتفال والتدخل؛ النموذج الحالي يحتوي Idle وWalk وRun فقط، وتستخدم بعض الأفعال حركات بديلة.
- تحكيم متكامل: أخطاء، تسلل، بطاقات، ركلات جزاء، ركنيات وضربات حرة.
- تبديلات وتكتيكات وتشكيلات قابلة للتغيير.
- موسم ودوري وانتقالات وعقود وأندية ومنافسات دولية.
- اختبار بصري وأداء على أجهزة Android فعلية، وضبط الواجهة حسب أحجام الشاشات ومعدل الإطارات.

لا تمثل هذه البنود ميزات منجزة حالياً؛ هي قائمة العمل المتبقي للوصول إلى لعبة مهنية أوسع.
