# HandGesture AI — Flutter Android starter

This is the first implementation milestone: Flutter app shell, model download,
camera preview, MediaPipe Hand Landmarker, and a 21-point-per-hand overlay.

It does **not** yet translate ASL. Static fingerspelling and dynamic sign
classifiers are separate trained models and will be added after landmark
capture is verified.

## 1. Create the Flutter Android project

Install Flutter 3.44+ and Android Studio. In PowerShell:

```powershell
flutter create --platforms=android hand_gesture_ai
cd hand_gesture_ai
```

Extract/copy the contents of this starter archive into that project, allowing
`pubspec.yaml` and `lib/` to be replaced.

## 2. Install packages

```powershell
flutter pub get
```

MediaPipe's build hook downloads and verifies its native Android vision
runtime during the first build. Internet access is needed for that build.

## 3. Android configuration

In `android/app/src/main/AndroidManifest.xml`, add these permissions directly
under the `<manifest>` element and before `<application>`:

```xml
<uses-permission android:name="android.permission.CAMERA" />
<uses-permission android:name="android.permission.INTERNET" />
```

In `android/app/build.gradle.kts`, set the Android minimum SDK to 28:

```kotlin
defaultConfig {
    minSdk = 28
}
```

If your generated project uses Groovy (`build.gradle`), use `minSdkVersion 28`
inside `defaultConfig`.

## 4. Run on a physical Android phone

Enable Developer options and USB debugging, connect the phone, then:

```powershell
flutter doctor
flutter devices
flutter run
```

Grant camera permission when Android asks. Keep internet enabled for the first
model download. After the hand model is cached, test recognition with internet
disabled.

## 5. What to verify

1. Open Live hand tracking.
2. Tap Download hand model and wait for success.
3. Tap Start camera and grant permission.
4. Show one hand clearly in front of the camera.
5. Confirm the overlay displays 21 points and connecting lines.
6. Try two hands.

## Notes / known prototype limitations

- The YUV420-to-RGBA conversion is a simple CPU implementation. It is
  intentionally easy to understand; optimize it before production.
- Camera rotation/mirroring alignment may need device-specific adjustment.
- Camera frame conversion and inference should be profiled on the target phone.
- The hand model is downloaded by MediaPipe's model store. The native runtime
  is fetched at build time.
- ASL uses two-handed signs, motion, location, orientation, and non-manual
  facial/body markers. Hand landmarks alone are not a complete ASL translator.
- The next milestone should capture labelled landmark sequences and train a
  static alphabet classifier plus a dynamic sequence classifier.

## References

- MediaPipe Flutter package: https://pub.dev/packages/mediapipe_vision
- MediaPipe live camera guide: https://github.com/google/flutter-mediapipe
- LiteRT Flutter: https://pub.dev/packages/flutter_litert
