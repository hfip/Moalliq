<div align="center">

<img src="Assets/icon.svg" width="140" alt="Moalliq icon">

# معلّق · Moalliq

**شاهد المباراة بصورة القناة وصوت المعلّق العربي، متزامنين.**

**Watch the match with the channel's picture and Arabic commentary audio, in sync.**

الإصدار 3.2.5 · آيفون · iOS 17.4 فأحدث

> [!WARNING]
> **هذا المشروع قيد التطوير.** المزايا والواجهة قد تتغير، وبعض الخصائص لم تُختبر بعد على جميع المزوّدين والأجهزة. استخدمه على مسؤوليتك، وشارك ملاحظاتك لتحسينه.
>
> **This project is under active development.** Features and UI may change, and some functionality has not yet been tested across all providers and devices. Use at your own risk, and feedback is welcome.

</div>

---

## العربية

### ما هو «معلّق»؟

«معلّق» مشغّل مباريات للآيفون يزامن قناة فيديو مباشرة (m3u8) مع صوت تعليق عربي منفصل. تشاهد صورة القناة، وتكتم صوتها الأصلي، وتسمع المعلّق العربي من رابط صوت مستقل، مع ضبط التأخير بالموجب والسالب حتى يتطابق التعليق مع الصورة.


**لا يحتوي التطبيق أي اشتراكات أو قنوات مدمجة.** كل المصادر والروابط يدخلها المستخدم بنفسه من مصادره الخاصة، وكلمات مرور الاشتراكات تُحفظ في Keychain فقط ولا تظهر في الواجهة أو الإعدادات المحفوظة.

### المزايا

- مصادر قنوات متعددة محفوظة بأسماء: اشتراك IPTV ‏(Xtream: خادم واسم مستخدم وكلمة مرور في Keychain، مع التحقق من الحساب وحالته وتاريخ انتهائه) وقوائم M3U، وعدد قنوات كل مصدر ظاهر، ويمكن أن تكون قناة الصورة من مصدر وقناة الصوت من مصدر آخر.
- **وضع الاتصال الواحد:** يقرأ التطبيق حد الاتصالات `max_connections` من حساب Xtream ويعرضه. الحقيقة بصدق: قناتان مختلفتان من الخادم نفسه = بثّان = اتصالان عند المزوّد، ولا توجد حيلة محلية تلغي ذلك. الحلول الثلاثة: (١) مسار صوت عربي داخل قناة الفيديو نفسها إن احتوت مسارات متعددة، يُختار تلقائياً إن وُجد مع منتقٍ يدوي، فيعمل باتصال واحد ومزامنة كاملة ويُغلق مشغّل الصوت الخارجي؛ (٢) تحذير قبل فتح بث ثانٍ من مصدر حدّه 1 مع خيارات المتابعة على مسؤوليتك أو صوت من مصدر آخر أو تجربة المسارات الداخلية، ووضع «اتصال واحد» مفعّل افتراضياً يمنع البث الثاني دون تأكيد صريح؛ (٣) اختيار الصوت من مصدر مختلف (قائمة صوتية أو اشتراك ثانٍ أو رابط مباشر) فلا يستهلك اتصالاً من اشتراك الصورة، وهو الاقتراح الافتراضي عند حد 1. حالة الاتصالات ظاهرة دائماً: «اتصال واحد» أو «اتصالان من المصدر نفسه» أو «مصدران مختلفان»، وعند الإيقاف أو تبديل القناة يُغلق البث السابق فوراً حتى لا يبقى اتصال معلّق.
- **مباريات اليوم:** تبويب يبني مباريات اليوم من دليل برامج اشتراك Xtream ‏(EPG/XMLTV): الجارية الآن أولاً ثم القادمة، وعند فتح مباراة تظهر القنوات الناقلة لها بجميع الأصوات مع **رقم القناة في الاشتراك** وتصنيفها وتخمين لغة تعليقها من اسمها، فتختار الصورة والصوت العربي بضغطة، مع خانة لصق رابط صوت وحفظ كقناة مدمجة باسم المباراة. التجميع التلقائي يعتمد على مطابقة عناوين الدليل وأوقاتها، وهو عند بعض المزوّدين ممتاز وعند آخرين ناقص؛ لذلك يمكنك إضافة قناة يدوياً بالبحث أو إزالة قناة رُبطت خطأ، وإظهار كل برامج اليوم لا الرياضية فقط. إن غاب الدليل من اشتراكك يخبرك التطبيق بصراحة ويبقى البحث اليدوي في القنوات.
- **تبديل الصوت بخطوتين (3.1.3):** أثناء تشغيل قناة الصورة من الاشتراك الأول، زر «تبديل الصوت» يعرض **اشتراكاتك أولاً** بأسمائها ودورها وعدد قنواتها، مع تمييز اشتراك الصورة الحالي وتنبيه إن كان حدّه بثاً واحداً دون منع اختياره. اختر الاشتراك الثاني مثلاً فتظهر قنواته لإضافة الصوت فقط، ببحث فوري بالاسم أو رقم القناة (`num`، وعند غيابه معرّف البث `stream_id` موسوماً «معرّف») وفلتر قنوات رياضية افتراضي أو «إظهار الكل»، وصفوف فيها الرقم والاسم والتصنيف وزر «صوت» واضح. اختيار قناة يبدّل الصوت فقط دون إيقاف الصورة أو تغيير اختيارها، ويغلق الصوت السابق فوراً ويعيد المزامنة؛ لا تحذير إن كان من اشتراك ثانٍ، ويعمل حارس الاتصال الواحد إن اخترت اشتراك الصورة نفسه. مسارات الصوت الداخلية ولصق رابط الصوت وقنوات صوت المباراة الحالية خيارات ثانوية في الورقة نفسها، وإن لم يوجد اشتراك ثانٍ ظهرت رسالة وزر إضافة اشتراك من الإعدادات.
- **ملفات الصوتيات (3.1.4، إصلاح 3.1.5):** من ورقة «تبديل الصوت» ارفع ملف صوتيات من جهازك (قائمة M3U/M3U8 أو ملف صوتي مفرد) أو الصق رابط ملف صوتيات، فيقرأه التطبيق ويستخرج أصواته بأسمائها من أسطر #EXTINF (الاسم وgroup-title وtvg-name) أو مسارات #EXT-X-MEDIA:TYPE=AUDIO في قوائم HLS الرئيسية (الاسم واللغة، والروابط النسبية تُحل مقابل رابط الملف)، وإن غاب الاسم سُمّي «صوت 1»، «صوت 2» بالترتيب. الأصوات قائمة قابلة للبحث بالاسم أو الرقم، واختيار واحد يبدّل التعليق فقط أثناء تشغيل الصورة على الاشتراك الأول دون إيقافها، مع إغلاق الصوت السابق وإعادة المزامنة. الملفات الصوتية المنسوخة والمكتبات المستوردة محفوظة محلياً على الجهاز وتُدار وتُحذف من قسم «ملفات الصوتيات» في الإعدادات، بحدود حجم وعدد ورسائل خطأ عربية وترميز UTF-8 وWindows-1256. وفي قسم «ملفات الصوتيات» مربع توكن يضع فيه كل مستخدم توكنه الخاص، يُحفظ في Keychain فقط مقنّعاً مع حالة «توكن محفوظ» دون عرض قيمته، ويُطبَّق على رابط ملف الصوتيات عند جلبه وعلى كل صوت مستخرج عند تشغيله كمعامل token= (قابل لتعديل الاسم) يُضاف إن لم يوجد أو تُستبدل قيمته القديمة بتوكن المستخدم مع الحفاظ على بقية المعاملات، ولا يُطبَّق على الاشتراكات أو الصورة. تنبيه خصوصية: لا تشارك توكنك أو روابطك؛ لا تُعرض كاملة في الواجهة وتُحفظ محلياً فقط. **إصلاح 3.1.5:** منتقي الملفات يُقدَّم من جذر التطبيق (إغلاق ورقة تبديل الصوت ثم إعادة فتحها بعد الاختيار) بأنواع واسعة تشمل m3u/m3u8، مع رسالة عند الإلغاء أو نوع غير مدعوم، والاستيراد متاح من الإعدادات أيضاً. ورابط الاستيراد قد يكون بث صوت مفرداً بلا امتداد مع معامل توكن: يُفحص نوع محتواه وأول جزء منه خفيفاً دون تنزيل البث كله، ويُقبل صوتاً واحداً، ويُجرَّب رابطه الأصلي الدقيق أولاً عند التشغيل دون تعديل امتداد، مع رسائل تميز التوكن المرفوض/المنتهي المحتمل.
- **إصلاح إقلاع (3.1.7):** إصلاح طارئ لكراش فوري عند فتح 3.1.6: سجل المشاكل كسول لا يُقرأ ملفه ولا يُبنى نص مشاركته عند الإقلاع، ومنتقي المستندات لا يُبنى إلا عند الطلب، وقراءة كل البيانات المحفوظة (مصادر، قنوات مدمجة، مفضلة، مكتبات صوتيات، إعدادات) بفك ترميز متسامح يتحمل القديم والتالف ويرجع لقيم افتراضية دون منع الفتح.
- **محركا تشغيل منفصلان (3.2.0، إصلاح إقلاع 3.2.4):** من إعدادات التشغيل تختار «محرك الصورة» و«محرك الصوت» مستقلين بين مشغّل آبل وVLC ‏(MobileVLCKit 3.7.3)، والافتراضي آبل للاثنين. VLC للصوت يقرأ أصوات ملفات مستوردة ببث خام بلا امتداد أو تحدي خادم يرفضها مشغّل آبل، وللصورة يقرأ قنوات بصيغ لا يدعمها. تغيير المحرك أثناء التشغيل يعيد تحميل ذلك الطرف فقط، والمزامنة اليدوية ±120 ثانية وإعادة المزامنة بعد تبديل الصوت تعمل مع تركيبات المحركات، والمزامنة التلقائية بتوقيت البث تقريبية أكثر مع VLC. صورة داخل صورة ومسارات الصوت الداخلية مع مشغّل آبل للصورة فقط، والشاشة الكاملة تعمل مع المحركين. يزيد VLC حجم التطبيق ووقت بنائه. في 3.2.4 إطار VLC مربوط مباشرة ومضمّن في الحزمة تماماً كما في Klash المجرب، فتوقّعه أداة التوقيع مع بقية الأطر، بينما بناء مشغّلات VLC كسول عند أول تشغيل فعلي فقط. وخُفض الحد الأدنى للنظام إلى iOS 17.4 كما في Klash بعد تدقيق الكود وعدم العثور على واجهات iOS 18 فقط، لمواءمة تحميل الإطار القديم على الأنظمة الأحدث. MobileVLCKit من VideoLAN برخصة LGPLv2.1 أو أحدث.
- **تحسينات 3.2.5:** اختيار قناة الصورة يشغّلها مباشرة دون زر تشغيل، وإعدادات المحركات صارت خانتين واضحتين «محرك الصورة» و«محرك الصوت» في كل منهما خيارا آبل/VLC مع إبراز المختار. وتبديل الصوت لا يوقف الصورة أثناء تحميل الصوت الجديد أو مهلته؛ ضبط الإزاحة ينتظر جاهزية الصوت، وكشف جاهزية VLC أسرع بالحالة والتقدم والوقت، ومهلته 30 ثانية مع إعادة تلقائية واحدة عند مهلة أولى بعد إغلاق طرف الصوت فقط.
- **استيراد موثوق وسجل مشاكل (3.1.6):** قسم «مصدر ملف خارجي من الجوال» في الإعدادات بأزرار «استيراد ملف M3U» و«حفظ كل صوتيات ملف» و«صوتياتي المحفوظة (N صوتاً)» بعدّاد حي وقائمة بحث واختيار. الاستيراد بمنتقي مستندات أصلي من أعلى شاشة بأنواع واسعة تشمل m3u/m3u8 وكل الملفات، ويحفظ كل صوتيات الملف تلقائياً، ويقبل ملفاً بلا امتداد صحيح إن كان محتواه #EXTINF. وبديل احتياطي «لصق محتوى الملف» من الحافظة أو مربع نص إن تعذر المنتقي. وسجل مشاكل محلي منقّح في الإعدادات (آخر الأحداث، نسخ، مشاركة، مسح، وزر نسخ سريع عند الخطأ) بلا كلمات مرور أو توكنات أو روابط كاملة؛ المضيف فقط عند الحاجة، مع إصدار التطبيق ونظام iOS وطراز الجهاز دون معرفات شخصية.
- متصفح قنوات ببحث فوري وفلتر تصنيفات، وكل قناة لها زر «صورة» وزر «صوت» مع علامة اختيار خضراء على القناتين المختارتين، ومفضلة ومؤخراً للقنوات.
- «قناة مدمجة» محفوظة باسم اختياري تجمع مصدر الفيديو ومصدر الصوت وتأخير بدء كل منهما بالملي ثانية (خطوات 100ms) وإزاحة المزامنة، مع حفظ/إلغاء عند إنشائها أو تعديلها. قنوات الاشتراك تُحفظ بمعرّفها واسمها فقط، لا برابطها الكامل.
- مزامنة تلقائية تحسب فرق التوقيت بين البثين من وسوم EXT-X-PROGRAM-DATE-TIME وتطبّقه، مع إعادة فحص اختيارية كل دقيقة لتصحيح الانحراف، وضبط يدوي يعمل فوقها للضبط الدقيق، ويظهر مصدر الإزاحة الحالية: تلقائية أم يدوية.
- مشغّلان مستقلان: قناة فيديو مباشرة وصوت تعليق عربي منفصل، لكل منهما حالة تحميل وخطأ واضحة بالعربية.
- صوت القناة الأصلي مكتوم افتراضياً، مع منزلق لرفعه إن أردت أجواء الملعب بخلفية خفيفة، ومنزلق مستقل لصوت التعليق.
- ضبط إزاحة المزامنة من ‎-120‎ إلى ‎+120‎ ثانية: أزرار ‎-10/-1/+1/+10‎ ومنزلق وعرض رقمي ووصف واضح (الصوت متأخر/متقدم) وزر تصفير، مع عدّاد ظاهر أثناء تطبيق الفرق.
- زر «مزامنة من البث المباشر» يعيد الفيديو والصوت إلى الحافة الحية ويطبّق الإزاحة من جديد.
- إدخال رابط فيديو ورابط صوت مباشرين، مع لصق من الحافظة وتشغيل بضغطة لكل منهما.
- تحميل قائمة M3U برابطها (قنوات فيديو أو قنوات صوت) مع بحث واختيار قناة تملأ الحقل المناسب وتشغّلها، وحد أقصى لحجم القائمة ومهلة ورسائل خطأ عربية.
- آخر 10 روابط محفوظة للفيديو وآخر 10 للصوت، مع حذف فردي ومسح الكل.
- حفظ «إعداد مباراة» باسم يضم رابطي الفيديو والصوت وإزاحة المزامنة، واستعادته بضغطة واحدة. كل الحفظ محلي على الجهاز فقط.
- **واجهة احترافية بدوك سفلي** من خمسة تبويبات عربية RTL داكنة بهوية ألوان الأيقونة: «المباريات» لمباريات اليوم، «القنوات» لمتصفح القنوات والبحث والتصنيفات والمفضلة والمؤخراً، «المشغّل» للفيديو والمزامنة وتبديل الصوت والروابط المباشرة، «المدمجة» للقنوات المدمجة المحفوظة، و«الإعدادات» للمصادر والاشتراكات والتشغيل والبيانات وحول التطبيق. اختيار قناة أو مباراة أو قناة مدمجة ينقلك للمشغّل، وشارة «مباشر» على تبويب المشغّل أثناء اللعب.
- **إعدادات عاملة محفوظة:** وضع الاتصال الواحد، إعادة فحص المزامنة التلقائية، إظهار كل برامج اليوم، ومستويا صوت القناة والتعليق الافتراضيان، مع مسح آخر الروابط والمفضلة والمؤخراً وحذف القنوات المدمجة بتأكيد.
- **شاشة كاملة وصورة داخل صورة PiP:** زر توسيع واضح على الفيديو وفي بطاقة التحكم يفتح الفيديو ملء الشاشة أفقياً على المشغّل نفسه دون إعادة تحميل أو قطع البث، مع زر إغلاق، وزر PiP عند دعم الجهاز والبث.
- **صوت القناة الأصلي في المشغّل:** بطاقة بارزة في صفحة المشغّل فيها زر كتم/إلغاء كتم واضح ومنزلق مستوى يطبق فوراً ويُحفظ، لا في الإعدادات فقط.
- **محاولات صيغ بديلة للقنوات:** إن لم تعمل قناة بصيغة رابطها الأولى جرّب التطبيق تلقائياً بدائل مرتبة (.m3u8 ثم بلا امتداد ثم .ts لقنوات Xtream/M3U) مع إغلاق المحاولة الفاشلة قبل البديل حتى لا يتعدد الاتصال، ومهلة 15 ثانية لكل محاولة، وترويسة User-Agent، ورسالة سبب عربية وزر إعادة محاولة عند الفشل النهائي. بصدق: مشغّل iOS يدعم HLS أساساً، وقناة MPEG-TS خام أو ترميز غير مدعوم قد تعمل في مشغّلات أخرى ولا تعمل هنا.
- **دليل مباريات مبسط:** افتراضياً الجارية والقادمة اليوم فقط دون المنتهية، ببطاقات مدمجة وبحث وفلتر (الآن/اليوم/القادمة/الكل) وعدّاد وعرض المزيد تدريجياً بدل قائمة ضخمة؛ وإظهار كل برامج اليوم يبقى من الإعدادات.
- **فلتر القنوات الرياضية:** قسم بارز في صفحة القنوات يستخرج القنوات الرياضية من أسمائها وتصنيفاتها (رياضة/سبورت وbeIN Sports وSSC وAD Sports والكأس ودبي/أبوظبي/الشارقة/عمان الرياضية وFootball وF1 وTennis وNBA وUFC وغيرها) بعدّاد، ويعمل مع البحث والتصنيفات والمفضلة والمؤخراً، بتحفظ ضد الإيجابيات الخاطئة.
- **اشتراكان صريحان — صورة + صوت (3.1.2):** في الإعدادات تعيّن «مصدر الصورة الافتراضي» و«مصدر الصوت الافتراضي» من اشتراكاتك، وثاني مصدر تضيفه يُعيَّن للصوت تلقائياً. الصورة من اشتراك والتعليق من اشتراك ثانٍ يعني اتصالاً واحداً في كل اشتراك، بلا تحذير ولا حظر، وهو حل حد البث الواحد. يظهر مصدر كل اختيار في القنوات والمباريات والمشغّل والمدمجة، وتبديل الصوت يعرض اشتراكاتك أولاً ثم قنوات الاشتراك المختار للصوت فقط، والقنوات المدمجة تستعيد كل مصدر صحيحاً.
- **إصلاح الصورة (3.1.2):** سطح فيديو بحجم صريح وإعادة ربط دائمة بالمشغّل بعد تبديل التبويب أو إغلاق الشاشة الكاملة، وقفز للحافة الحية قبل النهاية بثانية حتى لا يعلّق الفيديو بلا إطار، وكشف البث الصوتي فقط من مساراته مع تجربة صيغة بديلة أو رسالة صريحة ومؤشر تحميل فوق منطقة الفيديو بدل سواد صامت.
- **إصلاح أداء 3.1.1:** عولج تعليق صفحة القنوات وأثناء التشغيل: تصنيف القنوات الرياضية يُحسب مرة ويُخزّن، والقوائم المفلترة والعدّاد يُحسبان عند تغيّر البيانات أو البحث فقط لا عند كل إعادة رسم، والقوائم كسولة التحميل، وعدّاد المزامنة ينشر عند تغيّر الثانية فقط، وحفظ مستويات الصوت مؤجل حتى يستقر المنزلق، ومراقبو فشل البث لا يتراكمون، وفحص مسارات الصوت الداخلية عند جاهزية البث مرة واحدة، وتجميع دليل المباريات في الخلفية.
- **العودة من الخلفية والمقاطعات:** عند العودة من الخلفية أثناء التشغيل تُعاد المزامنة من البث المباشر، وبعد مقاطعة صوت (كمكالمة) يُستأنف التشغيل والمزامنة إن سمح النظام.

### طريقة الاستخدام

1. أضف مصدر قنواتك من تبويب «الإعدادات» في قسم المصادر والاشتراكات: اشتراك IPTV ‏(Xtream) أو قائمة M3U باسم اختياري، ويمكنك إضافة مصادر متعددة.
2. في تبويب «القنوات» ابحث واختر القناة الأجنبية بزر «صورة» وقناة التعليق العربي بزر «صوت»، ولو من مصدرين مختلفين. أو ضع رابطين مباشرين في بطاقتي الفيديو والصوت.
3. إن كان حد اشتراكك اتصالاً واحداً، أضف اشتراكاً ثانياً وعيّنه «مصدر الصوت الافتراضي» في الإعدادات (يُعيَّن تلقائياً عند إضافته)، فتأتي الصورة من اشتراك والتعليق من الثاني، اتصال واحد في كل اشتراك. أو جرّب مسار الصوت العربي داخل قناة الفيديو من بطاقة «الاتصال والصوت الداخلي». قناتان من الاشتراك نفسه قد تُحسبان اتصالين وسيحذّرك التطبيق قبل فتح البث الثاني.
4. قناة الصورة تشتغل مباشرة عند اختيارها؛ ثم اضغط «مزامنة تلقائية» للصوت الخارجي عند الحاجة. يبدأ الطرفان من الحافة الحية، وصوت القناة الأصلي مكتوم.
5. إن سبق التعليقُ الصورة أو تأخر عنها، اضبط يدوياً ‎+‎/‎-‎ حتى يتطابقا، وفعّل إعادة الفحص التلقائية إن أردت تصحيح الانحراف كل دقيقة.
6. أو من «مباريات اليوم» حمّل دليل اشتراكك، افتح المباراة، واختر قناة الصورة وقناة الصوت من الناقلة بأرقامها.
7. أثناء تشغيل الصورة من الاشتراك الأول اضغط «تبديل الصوت»: تظهر اشتراكاتك، اختر الاشتراك الثاني فتظهر قنواته، وابحث بالاسم أو رقم القناة ثم اضغط «صوت»؛ تُضاف القناة صوتاً فقط دون إيقاف الصورة.
8. أو من «مصدر ملف خارجي من الجوال» في الإعدادات أو ورقة «تبديل الصوت» استورد ملف M3U من جهازك فيُحفظ كل ما فيه في «صوتياتي المحفوظة»، أو الصق محتوى الملف أو رابطه، وابحث بالاسم أو الرقم واختر صوتاً للتعليق فقط. وإن واجهت خطأ انسخ «سجل المشاكل» من الإعدادات وأرسله.
9. احفظ اختيارك «قناة مدمجة» باسم اختياري مع تأخير بدء كل مصدر بالملي ثانية، لاستعادتها بضغطة قبل كل مباراة.

### حدود المزامنة في البث الحي — بصدق

- البث المباشر لا يقبل القفز الزمني الموثوق، لذا تتم المزامنة بإيقاف أحد الطرفين مؤقتاً مدة الفرق: تأخير الصوت يوقف الصوت بينما تستمر الصورة، وتقديمه يوقف الصورة بينما يستمر الصوت. سترى عدّاد الانتظار أثناء ذلك.
- الإيقاف المؤقت للمباراة يفسد الإزاحة، لأن البث الحي يستمر؛ عند التشغيل من جديد يزامن التطبيق من الحافة الحية ويطبّق إزاحتك المحفوظة.
- المزامنة التلقائية تعتمد على وسم التوقيت EXT-X-PROGRAM-DATE-TIME في قائمتي البث؛ إن غاب من أي مصدر لا يمكن حسابها، ويخبرك التطبيق بذلك صراحة ويبقى الضبط اليدوي هو الحل. وحتى عند توفره، اختلاف التخزين المؤقت بين المشغّلين قد يترك فرقاً صغيراً يُصحَّح يدوياً.
- قد تنحرف المزامنة ببطء مع طول المباراة بسبب اختلاف تأخير كل بث عن الآخر؛ صحّحها بضغطة ‎+1‎ أو ‎-1‎ عند الحاجة.
- حد الاتصالات عند المزوّد لا يمكن تجاوزه محلياً: صورة وصوت من قناتين مختلفتين في الاشتراك نفسه بثّان منفصلان. المسار الصوتي الداخلي وحده يعمل باتصال واحد فعلاً، وإن لم تحتوِ القناة مساراً عربياً فالصوت من مصدر آخر هو الحل الأسلم لاشتراك الاتصال الواحد.
- جودة الصورة والصوت وثباتهما يعتمدان على مصدرَي البث اللذين تدخلهما، وعلى اتصالك. الروابط التي تحتاج تسجيل دخول أو كوكيز غالباً لا تعمل.
- الصيغ المدعومة هي ما يدعمه مشغّل iOS الأصلي، وفي مقدمتها HLS ‏(m3u8).

### البناء والتوقيع

لا يوجد Xcode في بيئة التطوير الحالية، فالتحقق يتم عبر GitHub Actions:

```bash
bash scripts/build_ipa.sh
```

ينتج ملف IPA غير موقّع في `build/Moalliq.ipa`، توقّعه بشهادتك الخاصة ثم تثبّته. معرّف الحزمة `com.moalliq.app`. يتطلب iOS 17.4 فأحدث. الاعتماد الخارجي الوحيد MobileVLCKit عبر CocoaPods.

---

## English

### What is Moalliq?

Moalliq is an iPhone match player that syncs a live video channel (m3u8) with a separate Arabic commentary audio stream. You watch the channel's picture, mute its original sound, and hear the Arabic commentator from an independent audio link, adjusting the delay in either direction until commentary and picture line up.


**The app contains no bundled subscriptions or channels.** Every source and link is entered by the user from their own sources, and subscription passwords live only in the Keychain — never shown in the interface or saved setups.

### Features

- Multiple named channel sources: IPTV subscriptions (Xtream: host, username, password in Keychain, with account status and expiry check) and M3U playlists, each showing its channel count; the picture channel and audio channel can come from different sources.
- **Single-connection mode:** the app reads `max_connections` from the Xtream account and shows it. Honestly: two different channels from the same server are two streams and count as two connections with the provider; no local trick changes that. The three real solutions: (1) an Arabic audio track inside the video channel itself when it carries multiple audio renditions, auto-selected when present with a manual picker, running on one connection in perfect sync while the external audio player is closed; (2) a warning before opening a second stream from a source limited to 1, offering continue-at-your-own-risk, audio from another source, or trying internal tracks, with single-connection mode on by default blocking the second stream without explicit confirmation; (3) audio from a different source (audio playlist, second subscription, or direct link), which uses no connection from the picture subscription and is the default suggestion at limit 1. Connection state is always shown ("one connection", "two connections from the same source", or "two different sources"), and stopping or switching channels closes the previous stream immediately so no connection stays hanging.
- **Today's matches:** a tab built from your Xtream subscription's programme guide (EPG/XMLTV): live matches first, then upcoming. Opening a match lists its carrying channels in every commentary language with each **channel's number in your subscription**, its category, and a language guess from its name, so you pick picture and Arabic audio in one tap, with a paste-audio-link box and save-as-merged-channel under the match name. Automatic grouping matches guide titles and times; it is excellent with some providers and incomplete with others, so you can add a channel manually by search, remove a wrongly linked one, or show all of today's programmes instead of sports only. If your subscription has no guide, the app says so plainly and manual channel search remains.
- **Two-step audio switch (3.1.3):** while the picture channel plays from the first subscription, the "تبديل الصوت" (Switch audio) button first shows **your subscriptions** with their names, roles, and channel counts, marking the current picture subscription and warning — without blocking selection — if its limit is one stream. Pick the second subscription, for example, and its channels appear for adding audio only, with instant search by name or channel number (`num`, or the stream ID clearly labelled when no number exists), a sports-channels filter by default or Show All, and rows showing number, name, category, and a clear Audio button. Picking a channel switches audio only without stopping or changing the picture, closes the previous audio immediately, and reapplies sync; there is no warning from a second subscription, while the single-connection guard still applies if you pick the picture subscription itself. Internal audio tracks, paste-a-link, and the current match's audio channels remain secondary options in the same sheet, and if no second subscription exists the sheet says so and offers adding one from Settings.
- **Audio files (3.1.4, fixed in 3.1.5):** from the Switch Audio sheet, upload an audio file from your device (an M3U/M3U8 playlist or a single audio file) or paste an audio-file link; the app reads it and extracts its voices by name from #EXTINF lines (name, group-title, tvg-name) or #EXT-X-MEDIA:TYPE=AUDIO renditions in HLS master playlists (name and language, relative URLs resolved against the file URL), naming unnamed voices "صوت 1", "صوت 2" (Voice 1, Voice 2) in order. Voices are searchable by name or number, and picking one switches commentary only while the picture keeps playing from the first subscription, closing the previous audio and reapplying sync. Copied audio files and imported libraries are stored locally on the device and managed/deleted from the Audio Files section in Settings, with size/count limits, Arabic error messages, and UTF-8/Windows-1256 decoding. The Audio Files section also has a token box where each user enters their own token, stored only in the Keychain, masked, with a "token saved" state and never displayed; it is applied to the audio-file link when fetched and to every extracted voice when played as a token= query parameter (name editable), added when absent or replacing the existing value while preserving other parameters, and never applied to subscriptions or the picture. Privacy note: do not share your token or links; they are never shown in full in the interface and are stored only locally. **3.1.5 fix:** the file picker is presented from the app root (the Switch Audio sheet closes, then reopens after picking) with broad content types including m3u/m3u8, with a message on cancel or unsupported type, and import is also available from Settings. An import link may be a single extensionless audio stream with a token query parameter: its content type and first chunk are probed lightly without downloading the whole stream, it is accepted as one voice, and its exact original URL is tried first at playback with no extension rewriting, with messages distinguishing a possibly rejected/expired token.
- **Launch fix (3.1.7):** emergency fix for an instant crash opening 3.1.6: the problem log is lazy (its file is not read and share text is not built at launch), the document picker is built only on request, and all saved data (sources, merged channels, favorites, audio libraries, settings) decodes tolerantly, surviving old or corrupt data with safe defaults instead of blocking launch.
- **Separate playback engines (3.2.0, launch fix 3.2.4):** Settings lets you pick the picture engine and the audio engine independently between Apple AVPlayer and VLC (MobileVLCKit 3.7.3), defaulting to Apple for both. VLC audio plays imported-file voices served as raw extensionless streams or behind a server challenge that AVPlayer rejects; VLC picture plays channels in formats AVPlayer cannot. Changing an engine while playing reloads only that side; manual ±120s sync and resync after audio switching work across engine combinations, while program-date-time auto-sync is more approximate with VLC. Picture in Picture and internal audio tracks require the Apple picture engine; fullscreen works with both. VLC increases app size and build time. In 3.2.4 the VLC framework is directly linked and embedded exactly as in the proven Klash setup, so signing tools sign it with the other linked frameworks, while VLC player objects are still created lazily at first actual playback. The minimum system was also lowered to iOS 17.4, matching Klash, after auditing the code and finding no iOS-18-only APIs, to align old-framework loading on newer systems. In 3.2.4 the five tabs and heavy cards were split into independent view structures with type-erasure boundaries after a device crash report showed a stack overflow while resolving deeply nested SwiftUI view type metadata at first layout. MobileVLCKit by VideoLAN is LGPLv2.1 or later.
- **3.2.5 improvements:** selecting a picture channel plays it immediately without a play button, and engine settings are now two clear boxes, Picture engine and Audio engine, each with Apple/VLC options and the selected one highlighted. Audio switching no longer stops the picture while the new audio loads or times out; offset adjustment waits for audio readiness, VLC readiness is detected faster from state, progress and time, and its timeout is 30 seconds with one automatic retry after a first timeout, closing only the audio side.
- **Reliable import and problem log (3.1.6):** an "External file source from the phone" section in Settings with Import M3U File, Save All File Voices, and Saved Voices (N voices) with a live count, search, and selection. Import uses a native document picker presented from the top screen with very broad types including m3u/m3u8 and all files, saves every voice in the file automatically, and accepts a file without a correct extension when its content is #EXTINF. A paste-the-file-content fallback from the clipboard or a text box covers picker failures. A redacted local problem log in Settings (recent events, copy, share, clear, and a quick copy button on errors) contains no passwords, tokens, or full URLs — host only when needed — plus app version, iOS version, and device model with no personal identifiers.
- Channel browser with instant search and category filter; every channel has "صورة" (picture) and "صوت" (audio) buttons with a green check on the two selected channels, plus channel favorites and recents.
- Saved "merged channel" with an optional name combining the video source, audio source, each source's start delay in milliseconds (100 ms steps), and the sync offset, with save/cancel when creating or editing. Subscription channels are stored by ID and name only, never by full URL.
- Automatic sync that measures the timing difference between the two streams from EXT-X-PROGRAM-DATE-TIME tags and applies it, with optional per-minute drift recheck, manual fine-tuning on top, and a label showing whether the current offset is automatic or manual.
- Two independent players — live video channel and Arabic commentary audio — each with clear Arabic loading/error states.
- Original channel sound muted by default, with a slider to raise it for stadium ambience, plus an independent commentary volume slider.
- Sync offset from -120 to +120 seconds: -10/-1/+1/+10 buttons, a slider, a numeric readout with a plain-language description (audio behind/ahead), a reset button, and a visible countdown while the offset is applied.
- "Sync from live" returns both streams to the live edge and reapplies the offset.
- Direct video and audio link entry, each with paste-from-clipboard and play in one tap.
- Load an M3U playlist by URL (video or audio channels) with search; picking a channel fills the matching field and plays it. Playlist size cap, timeout, and Arabic error messages included.
- Last 10 video links and last 10 audio links saved, with per-item delete and clear-all.
- Save a named "match setup" holding both links and the sync offset, restored in one tap. All storage is local to the device.
- **Professional bottom-dock interface** with five dark Arabic RTL tabs in the icon's colors: Matches (today's matches), Channels (browser, search, categories, favorites, recents), Player (video, sync, quick audio switch, direct links), Merged (saved merged channels), and Settings (sources/subscriptions, playback, data, about). Picking a channel, match, or merged channel takes you to the Player, which shows a live badge while playing.
- **Working saved settings:** single-connection mode, automatic sync recheck, show-all-programmes, and default original/commentary volume levels, plus confirmed clearing of recent links, favorites/recents, and merged channels.
- **Full screen and Picture in Picture:** a clear expand button on the video and in the controls opens the video full-screen landscape on the same player without reloading or cutting the stream, with a close button, plus a PiP button when device and stream support it.
- **Original channel sound in the Player:** a prominent card on the Player page with a clear mute/unmute button and level slider that applies immediately and is saved, not only in Settings.
- **Alternative stream-format attempts:** if a channel fails in its first URL format, the app automatically tries ordered alternatives (.m3u8, then no extension, then .ts for Xtream/M3U channels), closing the failed attempt before the next so connections never multiply, with a 15-second timeout per attempt, a User-Agent header, an Arabic reason message, and a retry button on final failure. Honestly: the iOS player chiefly supports HLS, and a raw MPEG-TS channel or unsupported codec may work in other players and not here.
- **Simplified matches guide:** by default only live and upcoming matches today, finished ones hidden, with compact cards, search, a Now/Today/Upcoming/All filter, a counter, and progressive Show More instead of a huge list; show-all-programmes remains in Settings.
- **Sports channels filter:** a prominent section on the Channels page extracting sports channels from names and categories (Arabic sports words, beIN Sports, SSC, AD Sports, Alkass, Dubai/Abu Dhabi/Sharjah/Oman Sports, Football, F1, Tennis, NBA, UFC, and more) with a counter, working with search, categories, favorites, and recents, conservatively avoiding false positives.
- **Two explicit subscriptions — picture + audio (3.1.2):** in Settings you assign a default picture source and a default audio source; the second source you add is assigned to audio automatically. Picture from one subscription and commentary from a second means one connection on each subscription, with no warning or block — the fix for a single-stream limit. Each selection shows its source across Channels, Matches, Player, and Merged; audio switch shows your subscriptions first, then the chosen subscription's channels for audio only, and merged channels restore each source correctly.
- **Picture fix (3.1.2):** an explicitly sized video surface that always rebinds to the player after tab switches or closing full screen, live-edge seeks that stop a second before the end so video cannot stall frameless, and audio-only stream detection from its tracks with an alternative-format attempt or a plain message plus a loading indicator over the video area instead of silent black.
- **Background return and interruptions:** returning from the background while playing resyncs from the live edge, and after an audio interruption (such as a call) playback and sync resume when the system allows.

### How to use

1. Add your channel source in the Settings tab under sources and subscriptions: an IPTV (Xtream) subscription or an M3U playlist with an optional name. You can add multiple sources.
2. In the Channels tab, search and pick the foreign channel with the "صورة" (picture) button and the Arabic commentary channel with the "صوت" (audio) button — even from two different sources. Or enter two direct links in the video/audio cards.
3. If your subscription allows only one connection, add a second subscription and assign it as the default audio source in Settings (assigned automatically when added), so picture comes from one subscription and commentary from the second — one connection on each. Or try the Arabic audio track inside the video channel from the connection card. Two channels from the same subscription may count as two connections, and the app warns before opening the second stream.
4. Tap "تشغيل المباراة" (Play match), then "مزامنة تلقائية" (Automatic sync) for external audio. Both streams start at the live edge with the original sound muted.
5. If commentary is ahead of or behind the picture, fine-tune manually with +/-, and enable the automatic recheck to correct drift every minute.
6. Or load your subscription guide in "مباريات اليوم" (Today's matches), open the match, and pick picture and audio from its carrying channels by number.
7. While the picture plays from the first subscription, tap Switch Audio: your subscriptions appear, pick the second subscription to see its channels, search by name or channel number, then tap Audio; the channel is added as audio only without stopping the picture.
8. Or from the Switch Audio sheet, upload an audio file from your device or paste an audio-file link; its voices appear by name — search by name or number and pick one for commentary only.
9. Save your choice as a "merged channel" with an optional name and each source's start delay in milliseconds, to restore it in one tap before every match.

### Live-sync limits — honestly

- Live streams do not support reliable seeking, so sync is achieved by pausing one side for the difference: delaying audio pauses the audio while the picture continues; advancing it pauses the picture while the audio continues. A countdown shows while this happens.
- Pausing the match breaks the offset because the live broadcast moves on; on play, the app resyncs from the live edge and reapplies your saved offset.
- Automatic sync depends on the EXT-X-PROGRAM-DATE-TIME tag in both stream playlists; if either source lacks it, the app says so plainly and manual adjustment is the way. Even when present, differing player buffering can leave a small residual difference to correct manually.
- Sync may drift slowly over a long match because each stream has its own latency; correct it with a +1 or -1 tap when needed.
- The provider's connection limit cannot be bypassed locally: picture and audio from two different channels in the same subscription are two separate streams. Only an internal audio track truly runs on one connection; if the channel has no Arabic track, audio from another source is the safest option for a single-connection subscription.
- Picture/audio quality and stability depend on the two stream sources you enter and on your connection. Links requiring login or cookies usually will not work.
- Supported formats are those of the native iOS player, chiefly HLS (m3u8).

### Build and signing

There is no Xcode in the current development environment, so verification runs through GitHub Actions:

```bash
bash scripts/build_ipa.sh
```

This produces an unsigned IPA at `build/Moalliq.ipa`; sign it with your own certificate and install it. The bundle ID is `com.moalliq.app`. Requires iOS 17.4 or later. The only external dependency is MobileVLCKit via CocoaPods.
