# FIELD GUARD Mobile

Flutter employee app source for Android and iOS. It signs in with the existing 4-digit employee code and password, takes a fresh camera photo for check-in/check-out, validates the venue distance, starts visible location tracking after check-in, and stops after checkout.

## Required build setup
This folder contains the app source and the platform permission settings; Flutter's generated Gradle/Xcode project files still need to be created on a machine with Flutter installed.

1. Install Flutter SDK and FlutterFire CLI.
2. From this folder run:
   `flutter create --platforms=android,ios --org com.fieldguard --project-name field_guard_mobile .`
3. Restore the checked-in `pubspec.yaml` and `lib/main.dart` if the create command replaces them. Re-apply the checked-in AndroidManifest.xml and iOS Runner/Info.plist permission entries.
4. In Firebase project `field-guard-4cbb8`, register:
   - Android package: `com.fieldguard.mobile`
   - iOS bundle ID: `com.fieldguard.mobile`
5. Run `flutterfire configure --project=field-guard-4cbb8` and select both platforms. This generates `lib/firebase_options.dart` imported by the app.
6. Set Android `namespace` and `applicationId`, and the iOS bundle identifier, to `com.fieldguard.mobile`.
7. Run `flutter pub get` and test on a real device.

Do not reuse the perfume app's Android/iOS Firebase files or package identifiers.

## Permissions
- Android: precise location, background location ("Allow all the time"), and notifications. A persistent notification is displayed during active tracking. Camera permission is also required for attendance photos.
- iOS: camera permission, location "Always" and Background Modes > Location updates. iOS may throttle background updates, and force-quitting the app can stop them.

## Firestore
- `worker_locations/{employeeUid}`: latest location and tracking state.
- `location_history/{employeeUid}/points/{timestamp}`: append-only location points.
- Publish the updated rules from `../firestore.rules` before testing.

Tracking is not hidden: it starts after check-in, displays a system indicator/notification, and stops after checkout or logout. Background operation depends on OS permissions, battery controls, network, and OS policy. Test on real devices before relying on it for attendance decisions.

## Build status
Source and Firestore integration have been added to the repository. An installable APK/IPA has not been built or device-tested yet; native Firebase registration and a Flutter build environment are still required.
