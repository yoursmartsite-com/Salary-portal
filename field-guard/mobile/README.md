# FIELD GUARD Mobile

Flutter employee app for Android and iOS. It signs in with the existing 4-digit employee code and password, watches attendance records, starts a visible location session after check-in, and stops after checkout.

## Firebase setup before building
1. Install Flutter SDK and FlutterFire CLI.
2. Register native apps in Firebase project `field-guard-4cbb8`:
   - Android package: `com.fieldguard.mobile`
   - iOS bundle ID: `com.fieldguard.mobile`
3. From this directory run `flutterfire configure --project=field-guard-4cbb8` and select Android + iOS. Add the generated native config files to the corresponding platform folders.
4. Run `flutter pub get`, then `flutter run` on a real device.

The Firebase project currently has a web app config. Native Android/iOS registration and device builds are still required. Do not copy the perfume app's Firebase files into this project.

## Permissions
- Android: precise location, background location ("Allow all the time"), and notifications. A persistent notification is displayed during active tracking.
- iOS: location "Always" and Background Modes > Location updates. iOS may throttle background updates, and force-quitting the app can stop them.

## Firestore
- `worker_locations/{employeeUid}`: latest location and tracking state.
- `location_history/{employeeUid}/points/{timestamp}`: append-only location points.
- Rules must be published from `../firestore.rules` after adding the tracking collection rules.

Tracking is not hidden: it starts after check-in, displays a system indicator/notification, and stops after checkout or logout. Background operation depends on OS permissions, battery controls, network, and OS policy. Test on real devices before relying on it for attendance decisions.
