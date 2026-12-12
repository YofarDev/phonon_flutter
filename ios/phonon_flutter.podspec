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
  s.source_files = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform = :ios, '18.0'

  # Phonon runtime 0.8.4 (MIT OR Apache-2.0), a static XCFramework built by
  # scripts/build_native.sh. The Dart FFI layer finds its symbols with
  # DynamicLibrary.process(); Classes/PhononKeepAlive.c keeps them alive.
  s.vendored_frameworks = 'Frameworks/PhononCore.xcframework'

  # The compiled core is built for arm64 only.
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'x86_64'
  }
  s.swift_version = '5.0'
end
