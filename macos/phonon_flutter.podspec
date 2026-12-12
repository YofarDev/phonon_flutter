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

  # Phonon runtime 0.8.4 (MIT OR Apache-2.0), a universal dylib built by
  # scripts/build_native.sh with install name @rpath/libptts_ffi.dylib.
  # CocoaPods embeds it in the app's Frameworks folder, where the Dart FFI
  # loader finds it through the app's rpath.
  s.vendored_libraries = 'Libraries/libptts_ffi.dylib'

  s.dependency 'FlutterMacOS'
  s.platform = :osx, '15.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.swift_version = '5.0'
end
