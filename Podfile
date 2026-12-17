# MobileVLCKit المستقر (خط 3.7) عبر CocoaPods الرسمي من VideoLAN،
# كما في Klash المجرب تماماً: منصة 17.4 وإصدار 3.7.3.
# الإطار مربوط مباشرة بثنائي التطبيق ومضمّن في الحزمة كما في
# Klash تماماً، فتوقّعه أداة توقيع المستخدم مع بقية الأطر المرتبطة.
# بناء كائنات VLCMediaPlayer كسول عند أول تشغيل فعلي فقط.
# دعم SPM الرسمي مرتبط بخط 4.0 التجريبي.
source 'https://github.com/CocoaPods/Specs.git'

use_frameworks!

target 'Moalliq' do
  platform :ios, '17.4'
  pod 'MobileVLCKit', '3.7.3'
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '17.4'
      config.build_settings['CODE_SIGNING_ALLOWED'] = 'NO'
    end
  end
end
