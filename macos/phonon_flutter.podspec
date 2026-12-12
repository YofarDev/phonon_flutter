Pod::Spec.new do |s|
  s.name             = 'phonon_flutter'
  s.version          = '0.1.0'
  s.summary          = 'On-device text-to-speech with Phonon.'
  s.description      = <<-DESC
On-device text-to-speech with Phonon, through dart:ffi.
                       DESC
  s.homepage         = 'https://github.com/YofarDev/phonon_flutter'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'YofarDev' => 'email@example.com' }
  s.source           = { :path => '.' }
  # The same sources as the Swift package (phonon_flutter/Package.swift).
  s.source_files = 'phonon_flutter/Sources/**/*.{swift,c,h}'
  s.public_header_files = 'phonon_flutter/Sources/phonon_flutter_keepalive/include/*.h'

  # Phonon runtime 0.8.4 (MIT OR Apache-2.0), a dynamic framework built by
  # scripts/build_native.sh, which CocoaPods embeds in the app. The Dart FFI
  # layer finds its symbols with DynamicLibrary.process().
  s.vendored_frameworks = 'phonon_flutter/Frameworks/PhononCore.xcframework'

  s.dependency 'FlutterMacOS'
  s.platform = :osx, '15.0'
  # The pod's own framework references the runtime (PhononKeepAlive.c), and
  # CocoaPods adds the vendored framework only to the app's link.
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'OTHER_LDFLAGS' => '$(inherited) -framework PhononCore'
  }
  s.swift_version = '5.0'
end
