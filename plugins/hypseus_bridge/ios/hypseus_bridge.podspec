#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint hypseus_bridge.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'hypseus_bridge'
  s.version          = '0.0.1'
  s.summary          = 'Hypseus Singe emulator bridge for Retro-Bluth.'
  s.description      = <<-DESC
Hypseus Singe emulator bridge for Retro-Bluth.
                       DESC
  s.homepage         = 'https://github.com/CrownParkComputing/Hypseus-Singe-Android'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Crown Park Computing' => 'jon@crownparkcomputing.com' }
  s.source           = { :path => '.' }
  s.source_files = 'hypseus_bridge/Sources/hypseus_bridge/**/*'
  s.vendored_frameworks = 'hypseus_bridge/hypseus.xcframework'
  s.dependency 'Flutter'
  s.platform = :ios, '13.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'

  # If your plugin requires a privacy manifest, for example if it uses any
  # required reason APIs, update the PrivacyInfo.xcprivacy file to describe your
  # plugin's privacy impact, and then uncomment this line. For more information,
  # see https://developer.apple.com/documentation/bundleresources/privacy_manifest_files
  s.resource_bundles = {'hypseus_bridge_privacy' => ['hypseus_bridge/Sources/hypseus_bridge/PrivacyInfo.xcprivacy']}
end
