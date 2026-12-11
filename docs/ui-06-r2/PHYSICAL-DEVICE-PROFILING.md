# Physical-device profiling

## Availability

The preflight found the Mac and iOS simulators in Xcode's device inventory. Android's `adb devices -l` showed no attached device and `flutter devices --device-timeout 3` listed only the Mac during the resumed check. There was no authorized mobile device for profile mode or physical refresh-rate measurement. No owner device setting was changed.

The fallback uses the existing disposable iPhone 17 simulator on iOS 26.5 with Xcode 26.5, Flutter 3.44.6 and Dart 3.12.2. FrameTiming reports an app display refresh rate of 60 Hz, corresponding to 16.67 ms. All benchmark comparisons on that simulator are debug observations. Authenticated Android verification uses the disposable API 36 Google APIs arm64 emulator and is recorded separately.

## Pending on hardware

Capture UI and raster p50, p95, p99, frame count, the number of frames with a phase over budget, RSS and the distribution of repeated runs in profile mode on an authorized Android handset. Record model, Android version, reported refresh rate and any available thermal state. The applicable budget is 1000 divided by reported refresh rate in milliseconds. A 60 Hz repeat requires the device owner's approval to change that setting.

Verify spoken TalkBack for question text, options, selected state, next and review steps, submission and results. Confirm privacy-cover behavior and focus restoration around an actual background/resume. R1 recorded native emulator focus movement. R2 exercises widget semantics and the OS background/resume flow as separate checks. Physical iOS VoiceOver also remains pending.

[Flutter FrameTiming reference](https://api.flutter.dev/flutter/dart-ui/FrameTiming-class.html)
