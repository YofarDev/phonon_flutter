package fr.yofardev.phonon_flutter

import android.content.Context
import io.flutter.embedding.engine.plugins.FlutterPlugin

/** Registration only: the Dart side calls the Phonon runtime through `dart:ffi`. */
class PhononFlutterPlugin : FlutterPlugin {
    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) = Unit

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) = Unit
}
