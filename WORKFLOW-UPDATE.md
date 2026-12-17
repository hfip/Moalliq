# تحديث workflow البناء ليشمل Apple TV

موصل GitHub لا يكتب ملفات `.github/workflows/`، لذا يلصق
المستخدم النص الكامل التالي في `.github/workflows/build.yml`
عبر واجهة GitHub (أو يعدّله المتصفح)، ثم يُدفع بقية المشروع.

التغيير الوحيد عن الحالي: خطوة رفع ثانية لملف
`build/MoalliqTV.ipa` كأثر مستقل `Moalliq-tvOS`، لأن سكربت
البناء صار يبني آيفون وApple TV معاً وينتج ملفين.

```yaml
name: Build Moalliq

on:
  workflow_dispatch:
  push:
    branches:
      - main

jobs:
  build:
    runs-on: macos-latest
    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Install XcodeGen
        run: brew install xcodegen

      - name: Build unsigned IPAs
        run: bash scripts/build_ipa.sh

      - name: Upload iPhone IPA
        uses: actions/upload-artifact@v4
        with:
          name: Moalliq-iOS
          path: build/Moalliq.ipa
          if-no-files-found: error

      - name: Upload Apple TV IPA
        uses: actions/upload-artifact@v4
        with:
          name: Moalliq-tvOS
          path: build/MoalliqTV.ipa
          if-no-files-found: error
```
