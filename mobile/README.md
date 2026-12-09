# Funeral Spaces mobile app

This Flutter app calls the NestJS API; it must not connect directly to PostgreSQL.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

## Local API

From `mobile/`, launch the iOS simulator using the local Firebase iOS SDK mirror:

```sh
./scripts/run_ios_local.sh -d ios
```

The script runs `flutter pub get`, reapplies the SwiftPM mirror to Flutter's generated package, and starts the app with the command-scoped Git safety setting needed by SwiftPM. This keeps the setup working after `flutter clean`; use this script instead of calling `flutter run` directly.

By default, the script expects the Firebase iOS SDK 13.2.0 checkout at `~/Library/Caches/firebase-ios-sdk-13.2.0`. Set `FIREBASE_IOS_SDK_PATH` to use another local checkout, or set `API_BASE_URL` to override the local API URL (default `http://localhost:3000/api`). Pass any additional Flutter run options to the script, such as a simulator ID. See [the API setup guide](../backend/README.md) for the local server and Android emulator URL.

## Push notifications

Push delivery is optional during development. For Firebase-enabled builds:

1. Add the Firebase app configuration for the matching bundle/application IDs: `GoogleService-Info.plist` under `ios/Runner/` and `google-services.json` under `android/app/`. Do not commit credentials or environment-specific config files.
2. In Firebase, enable Cloud Messaging. For iOS, upload an APNs authentication key and enable Push Notifications (and Background Modes / Remote notifications where required) for the Runner target.
3. Run `flutter pub get`, rebuild the app, and allow notification permission when prompted.
4. Configure the backend with the same Firebase project ID and Application Default Credentials as described in [the API guide](../backend/README.md).

If Firebase is not configured, account signup and membership requests still work. Requests remain available in the approver dashboard, and the app reports when push setup or permission is unavailable.

## Society contributions and payment proof

The Contributions tab's **Record a Payment** button opens two paths:

- **Pay Society Account** shows the Society's stored bank details and the signed-in member's next outstanding contribution. If Stitch is configured for that Society, **Pay** opens Stitch's hosted Pay By Bank flow; after returning to the app, use **Check payment status**. Only the API's verified Stitch webhook can confirm a payment.
- **Upload Receipt/Proof of payment** lets the member take a photo or choose a JPEG, PNG, or WebP image and submit an amount against the displayed contribution period. The proof stays pending until the Society Chairperson or Treasurer approves it. A submitted image is never treated as proof that funds were received.

Chairpersons and Treasurers can set or edit the Society receiving bank details under **More → Manage receiving bank details**, and can review pending proofs in Contributions. The API enforces these permissions even if a client is modified. On iOS, camera and photo-library permission prompts explain that images are used to submit payment receipts. Keep Stitch credentials on the backend; the mobile app receives only a hosted payment URL and a non-authoritative status.

## Platform-admin Society setup

An active platform admin can open **Spaces → Set up a Society**. The operator form records Society identity and registered details, the Society Space profile, the initial fees and receiving account, and the first office-holder member records/roles. The Society and Space stay in onboarding until the operator explicitly activates them with a reason; the server requires a Chairperson and Treasurer before activation. These initial officer records do not create login accounts or grant Space membership. The separate operator-only account grant/revoke commands are documented in the [backend README](../backend/README.md).
