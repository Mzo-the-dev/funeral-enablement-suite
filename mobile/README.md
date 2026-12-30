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

- **Pay Society Account** shows the Society's stored bank details and the signed-in member's next outstanding contribution. If the Society has an active Paystack subaccount, **Pay** opens Paystack-hosted checkout; **Refresh payment status** calls the API to verify the transaction before the contribution ledger is updated.
- **Upload Receipt/Proof of payment** lets the member take a photo or choose a JPEG, PNG, or WebP image and submit an amount against the displayed contribution period. The proof stays pending until the Society Chairperson or Treasurer approves it. A submitted image is never treated as proof that funds were received.

Chairpersons and Treasurers can set or edit the Society receiving bank details under **More → Manage receiving bank details**, and can review pending proofs in Contributions. The API enforces these permissions even if a client is modified. On iOS, camera and photo-library permission prompts explain that images are used to submit payment receipts. Keep Paystack credentials on the backend; the mobile app receives only a hosted payment URL and a non-authoritative status.

## Platform-admin Society setup

An active platform admin can open **Spaces → Set up a Society**. The operator form records Society identity and registered details, the Society Space profile, initial member fees, the agreed monthly contribution due day, receiving account, and the first office-holder member records/roles. The Society representative's contact email is required for application subscription billing. The app generates the internal Society Code; an official member number can be added later during review, but each initial officer must have one before activation. The pending list lets the operator confirm or change the due day with an audit reason, select a flat R399/month or R4,788/year platform subscription, and use **Subscribe** to open Paystack-hosted checkout. The backend verifies the stored checkout reference with Paystack on callback or status refresh; activation then occurs automatically once payment, subscription setup, and the Chairperson, Treasurer, confirmed due day, officer member numbers, fee schedule, and receiving account are confirmed. A future fee-effective date does not block activation; the fee amount begins on that date. Assigning member numbers and confirming the due day are audited, and this setup does not create login accounts or grant Space membership.

Platform admins can open **Space Management** below **Platform data repair** to see the Society, Parlor, and Suppliers management categories. In the Society list, **Paystack setup** opens the saved bank details and requires explicit confirmation before sending them to Paystack to create a subaccount. Parlor and Suppliers management are not implemented yet.

The API automatically creates monthly contribution rows after activation using the configured Society due day and applicable fee schedule. A selected due day from 29 to 31 is moved to the final day in shorter months. Existing arrears checks continue to use each row's `due_date`. Failed later Paystack renewals mark the subscription past due but do not automatically suspend the Society. Automatic email delivery is not implemented. Setup details and required provider configuration are documented in the [backend README](../backend/README.md).

The receiving-bank selector lists the 29 banks and mutual banks on the [SARB registered-banks register](https://www.resbank.co.za/en/home/what-we-do/Prudentialregulation/sa-registered-banks-and-representative-offices), with the five major banks first and the remaining options alphabetically. This includes foreign-bank branches registered locally, even though many primarily serve corporate customers.
