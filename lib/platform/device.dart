import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// What kind of device the app runs on, and which native features it has.
class Device {
  static const _channel = MethodChannel('red_panda/app_group');

  /// An iPad (or an Android tablet): no Action Button, more room. Not the
  /// window size (Split View can make an iPad window phone-narrow), so read
  /// once from native.
  static bool isPad = false;

  /// Running on Android. From dart:io, not defaultTargetPlatform: widget tests
  /// pretend to be Android but should keep testing the iOS app. Tests may set it.
  static bool isAndroid = !kIsWeb && Platform.isAndroid;

  // Native parts the Android port doesn't have yet (issue #21, ANDROID.md).
  // Each turns true when its phase lands.

  /// iCloud sync: never on Android.
  static bool get cloudSync => !isAndroid;

  /// Nagging notifications and quiet hours (phase 3).
  static bool get reminders => !isAndroid;

  /// Voice notes: recording and transcription (phase 5).
  static bool get voiceNotes => !isAndroid;

  /// Leave basket reminder by place or Wi-Fi (phase 6). The basket itself
  /// (drag items in, show only its items) works everywhere.
  static bool get leaveReminder => !isAndroid;

  static Future<void> load() async {
    try {
      isPad = await _channel.invokeMethod<bool>('isPad') ?? false;
    } catch (_) {
      // Tests and other platforms: a phone.
    }
  }
}
