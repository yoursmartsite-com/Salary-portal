# مراسلات — نسخة GitHub Pages

تطبيق المراسلات يستخدم Firebase Authentication وRealtime Database في مشروع لَمّة المشترك `play-with-friends-com`.

## الوظائف
- تسجيل الحسابات والدخول بالبريد الإلكتروني وكلمة المرور عبر Firebase Authentication.
- توليد كود مستخدم فريد تلقائيًا لكل حساب بصيغة `USR-XXXXXX`.
- إظهار الكود في القائمة الجانبية مع زر نسخ.
- البحث عن أي حساب بالكود من أي جهاز، ثم بدء محادثة فردية.
- حفظ قائمة المحادثات والرسائل النصية في Realtime Database ومزامنتها لحظيًا بين الطرفين.
- ترحيل الحساب المحلي القديم تلقائيًا إلى Firebase عند أول تسجيل دخول ناجح من نفس الجهاز إذا كانت بياناته القديمة متاحة محليًا.
- PWA قابلة للتثبيت وتحديث إجباري عبر `version.json`.

## إعداد Firebase المطلوب
1. المشروع المستخدم هو `play-with-friends-com` (نفس مشروع لَمّة).
2. في Firebase Authentication فعّل Email/Password وأضف `yoursmartsite-com.github.io` إلى Authorized domains.
3. أضيفت مسارات `messenger` إلى ملف `database.rules.json` مع الحفاظ على بقية قواعد لَمّة.
4. لنشر القواعد من GitHub Actions، أضف Secret باسم `LAMMA_FIREBASE_SERVICE_ACCOUNT` يحتوي JSON لحساب خدمة لديه صلاحية إدارة Realtime Database في مشروع `play-with-friends-com`. بعدها أعد تشغيل Workflow المسمى Deploy Lamma Realtime Database Rules.
5. لا تستخدم Secret الخاص بمشروع العطور بدل حساب خدمة لَمّة؛ كل مشروع يحتاج صلاحياته الخاصة.

## ملاحظات
- الحسابات التي كانت محفوظة محليًا فقط لا يمكن نقلها إلى السحابة من دون تسجيل دخولها أول مرة من الجهاز الذي يحتوي بياناتها المحلية.
- البحث بالكود وقائمة المحادثات والرسائل النصية تحتاج اتصالًا بالإنترنت.
- الرسائل النصية فقط متزامنة سحابيًا في هذه المرحلة؛ المرفقات والتسجيلات الصوتية والتفاعلات القديمة ما زالت بحاجة إلى ربط سحابي مستقل.

## روابط
- الموقع: https://yoursmartsite-com.github.io/Salary-portal/messenger/
- ملف الصفحة: https://github.com/yoursmartsite-com/Salary-portal/blob/main/messenger/index.html
- قواعد قاعدة البيانات: https://github.com/yoursmartsite-com/Salary-portal/blob/main/database.rules.json
