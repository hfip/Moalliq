# MobileVLCKit المستقر (خط 3.7) عبر CocoaPods الرسمي من VideoLAN،
# كما في Klash المجرب. دعم SPM الرسمي مرتبط بخط 4.0 التجريبي.
source 'https://github.com/CocoaPods/Specs.git'

use_frameworks!

target 'Moalliq' do
  platform :ios, '18.0'
  pod 'MobileVLCKit', '3.7.3'
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '18.0'
      config.build_settings['CODE_SIGNING_ALLOWED'] = 'NO'
    end
  end
end
