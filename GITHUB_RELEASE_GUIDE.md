# دليل نشر وتحديث تطبيق Word Quest 3D عبر GitHub Releases 🚀

يتحقق التطبيق تلقائياً عند الاتصال بالإنترنت من الملف:
`https://raw.githubusercontent.com/hjstab2-oss/word-quest-3d/main/version.json`
ويعرض إشعار تحديث أنيق للأطفال/الأهل دون الحاجة لمتجر Google Play، ويعمل 100% أوفلاين عند عدم توفر إنترنت.

---

## 1) تهيئة المستودع ورفعه لأول مرة (PowerShell)

افتح PowerShell داخل مجلد المشروع `c:\Users\AbM\Documents\word_quest_3d` ونفّذ:

```powershell
git init -b main
git add .
git commit -m "Release v1.1.0 (Phase H: Traffic Racer 3D, Parent Lock, Merged G4 & OTA Updater)"
git remote add origin https://github.com/hjstab2-oss/word-quest-3d.git
git push -u origin main
```

---

## 2) نشر الإصدار `v1.1.0` وبناء الـ APK تلقائياً في 30 ثانية

بمجرد دفع الـ Tag، سيقوم GitHub Actions (`.github/workflows/release.yml`) ببناء ملفات `arm64-v8a` و `armeabi-v7a` ورفعها تلقائياً إلى صفحة Releases:

```powershell
git tag v1.1.0
git push origin v1.1.0
```

*(أو يمكنك رفع ملفات الـ APK المبنية محلياً من `build\app\outputs\flutter-apk\` مباشرة داخل صفحة Releases على GitHub تحت التاغ `v1.1.0`.)*

---

## 3) خطوات إصدار أي تحديث مستقبلي (مثلاً `v1.2.0`)

1. ارفع رقم الإصدار في `pubspec.yaml` (مثلاً `version: 1.2.0+3`).
2. حدّث `version.json` (`"version": "1.2.0"`, `"build_number": 3`, ملاحظات التحديث `release_notes_ar`, وروابط الـ APK لـ `v1.2.0`).
3. ادفع التحديث والتاغ:

```powershell
git add .
git commit -m "Release v1.2.0"
git push origin main
git tag v1.2.0
git push origin v1.2.0
```

سيصل التحديث فوراً لكل الأجهزة التي تفتح التطبيق أو تضغط **«🔄 التحقق من التحديثات»** داخل استوديو الأهل!
