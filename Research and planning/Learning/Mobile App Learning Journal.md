# Mobile App Learning Journal

A running learning record for planning and building the Funeral Spaces mobile application. Explanations and entries will be added as we make decisions or take implementation steps.

## Learning and collaboration preferences

- Explain each planned action in clear, beginner-friendly language **before** making code changes or implementing it.
- Keep Android and iOS support in scope from the beginning; avoid treating iOS as a later port.
- Explain unfamiliar technologies and why they fit the Funeral Spaces project.
- Record important decisions, concepts learned, and implementation milestones in this journal.

## 19 October 2026 — Initial technology direction

### Product context

Funeral Spaces is a South African platform planned to begin with the Society Space and expand later to parlours, families, and suppliers. The first release is expected to cover society setup, members and covered lives, contributions, reconciliation, approvals, and funeral-claim tracking.

### Current stack recommendation

- **Flutter and Dart** for one mobile app codebase supporting Android and iOS.
- **NestJS and TypeScript** for a modular backend API, when backend implementation begins.
- **PostgreSQL** for structured records and transactional workflows.
- **SQLite** on the device for offline-friendly data capture and later synchronization, if validated as an MVP need.

These are initial recommendations, not irreversible decisions. Validate them against the pilot workflows, team capacity, costs, and operational requirements before committing to a full build.

### Concepts to learn

- **Flutter:** a framework for building apps for multiple platforms from a shared codebase.
- **Dart:** the programming language used by Flutter.
- **Cross-platform does not mean identical everywhere:** shared app logic can reduce duplicated work, while layouts, accessibility, permissions, notifications, file handling, and testing still need attention on both Android and iOS.
- **Offline-first design:** allow essential work to continue with limited connectivity, then synchronize safely when a connection returns. This requires explicit decisions about conflicts and data protection.
- **Modular monolith:** one backend application organized into clear functional modules; usually simpler to operate initially than several independent services.

### Important platform requirement

Android and iOS are both target platforms from the start. Design, implementation, and testing decisions should preserve that requirement. iOS builds and device testing require access to macOS and Apple development tools.

### Next learning step

Before implementation, agree on the first Society Space workflows and identify which must work without a reliable internet connection. Then explain the proposed app structure and development setup before making any code changes.

## 19 October 2026 — Society Space product and design proposal

### Design planning artifact

Created `Research and planning/Funeral Spaces - Society Space Product Requirements and Design.md` as a visual-first proposal, not an approved specification. It contains workflow maps, text wireframes, screen requirements, a proposed palette, controls and gesture behavior, role/permission concepts, and a plan for adding other Spaces without merging their access boundaries.

### Concepts learned

- **Information architecture:** how the app groups destinations and tasks so users can find the next action.
- **Wireframe:** a low-detail layout used to discuss screen structure and workflow before visual polish or code.
- **Role-based access:** users see and perform only the tasks their assigned role permits; hiding a button alone is not security.
- **Audit trail:** a durable history of important changes and decisions, including who acted and when; corrections should not erase history.
- **Bottom sheet vs. dialog:** a sheet suits short contextual choices; a modal dialog should be reserved for decisions that need focused confirmation.
- **Cross-platform UX:** shared product patterns should work on Android and iOS while respecting platform navigation, accessibility, and device behavior.
- **Proposed vs. validated:** colors, sign-in method, society roles, offline support, and local workflows remain open for user/pilot validation before they become build requirements.

### Current design status

No code has been implemented. The Society Space design remains a proposal for review. The next step is to confirm or revise its open decisions before turning the flows into a clickable prototype or implementation plan.

## 26 October 2026 — Login mockup review

### Design source

Reviewed `Screen designs/Screen mock up-exported.pdf`. The login screen shows EverBond branding, a warm light background, “Welcome back” heading, email/username and password fields, password visibility control, forgot-password link, dark green Log in button, Google and Facebook buttons, society-administrator contact text, and a privacy note.

### Implementation boundary

The first implementation will reproduce the visible login UI in Flutter for Android and iOS. Login submission, password recovery, Google sign-in, and Facebook sign-in remain presentation-only until the authentication provider, account recovery policy, privacy approach, and backend are selected. The product/platform relationship between the EverBond wordmark and Funeral Spaces should be confirmed before final branding or store release.

### Concepts learned

- **Flutter SDK:** development tools needed to create, analyze, and run a Flutter project; the code can target both Android and iOS.
- **Scaffold:** the initial project structure and platform folders generated by Flutter before building the product UI.
- **UI versus authentication:** a form can look complete while still not securely signing users in; real authentication requires a backend/provider and secure session handling.
- **Design fidelity:** match the exported layout, colors, hierarchy, labels, and spacing while making the screen responsive and accessible on different devices.

### Implementation completed

- Installed Flutter and generated the Android/iOS project scaffold in `mobile/`.
- Replaced the generated counter screen with the mockup-based EverBond login screen in `mobile/lib/main.dart`.
- Added required-field validation, password visibility toggle, responsive scrolling, semantic control labels, and explicit messages that authentication actions are not connected yet.
- Added widget tests in `mobile/test/widget_test.dart` for visible content, password visibility, field validation, and the unconnected sign-in state.
- Verification on 26 October 2026: `flutter analyze` reported no issues and `flutter test` passed all tests.
- Enabled Flutter web support and built a static browser preview. The local preview is served at `http://127.0.0.1:5321` while its server process remains running; the screen was reviewed at a 440 × 956 phone-sized viewport. Web preview is for visual review and does not replace native Android/iOS testing.

### Additional concepts learned

- **Widget test:** runs the Flutter UI in a test environment and checks real visible behavior/interactions without a physical phone.
- **Static analysis:** checks Dart source for likely errors and style issues before runtime.
- **Scaffold vs. product UI:** Flutter generated platform folders and starter files; the starter counter was replaced by the product login UI while keeping Android/iOS targets.
- **Authentication boundary:** form validation checks input completeness only; secure authentication requires an agreed provider/backend, session handling, recovery rules, and security review.
- **Browser preview vs. mobile app:** Flutter shares most screen code, so web helps review layout quickly, but native permissions, system navigation, and device behavior still require Android/iOS testing.

### Open decisions

- The PDF uses the EverBond brand, while the platform concept is Funeral Spaces. Confirm whether EverBond is the product brand, a society label, or placeholder branding.
- Select authentication and password recovery approaches before connecting the login form. Google/Facebook buttons are currently visual placeholders and do not sign in.
- The screen has been tested with Flutter analyzer and widget tests; review on actual Android/iOS device sizes and against the PDF before calling visual matching complete.

## 26 October 2026 — Registration and Spaces landing decisions

### Decisions confirmed by the user

- People may register with or without a Space invitation. Creating an account does **not** automatically make someone a member of a society or reveal private Space information.
- SMS phone OTP and email OTP are the supported account-verification options.
- Every successfully signed-in or registered user lands on the Spaces screen. That screen separates active memberships, invitations, pending join requests, and discoverable Spaces.
- A pending invitation is visibly called out and must be reviewed before the user accepts or declines it.
- A person without an invitation can inspect a discoverable Space and provide its required information to request access.
- Phase 1 keeps Home → Members → Contributions → Funeral cases → More navigation and the green palette. Revisit navigation/palette in enhancement phases.
- English is the first-pilot language.

### Concepts learned

- **Account versus membership:** an account proves who is signing in; a separate Space membership grants access. An account can exist without any membership.
- **Join request versus invitation:** a join request is started by the person seeking access; an invitation is initiated by an authorized Space representative. Both require distinct status and audit history.
- **Pending approval as a safe default:** until role and approval rules are defined, submitting a join request should not grant access. An authorized approval can create membership; automatic admission is a separate policy choice.
- **Spaces landing screen:** this is the first authenticated destination, not a direct jump into one society. It helps a person handle invitations, view joined Spaces, and request a new Space.
- **Provider boundary:** the app can design for email/SMS codes now, but actual delivery and verification depend on a selected identity/OTP provider. A demo code must never be presented as real authentication.

### Planning document update and next build boundary

Updated the Society Space requirements to replace the previous invite-only recommendation with the confirmed self-registration + optional invitation + Space join-request flow. Added a pending join-request entity to the proposed database design. This is documentation, not a live API/database implementation.

Before real account verification can be connected, choose the identity/OTP provider, OTP-channel selection rules, account recovery/session policy, and privileged-role verification. Join-form fields and approval permissions also need pilot decisions. A safe development implementation can still build the registration and Spaces UI plus provider-neutral API contracts/schema, with membership denied until approval and delivery adapter explicitly unconfigured.

## 26 October 2026 — Phase 1 registration and database planning

### Requirements update

Expanded `Research and planning/Funeral Spaces - Society Space Product Requirements and Design.md` with proposed invitation-based registration, sign-in/session/recovery requirements, authentication acceptance checks, a PostgreSQL relationship diagram, Phase 1 entity descriptions, data integrity/privacy rules, and a migration workflow. These are planning requirements, not an implemented authentication service or database.

### Concepts learned

- **Authentication vs. authorization:** authentication establishes which account is signed in; authorization checks which Space and actions that account may access.
- **Account vs. society member:** an app login is not the same as a society’s membership record. Some members may not have accounts, and some officers may not be members.
- **Invitation-based onboarding:** an authorized person invites an account into a specific Space with a specific role; this is proposed for the pilot to avoid public access to private society records.
- **Relational database:** PostgreSQL tables use primary/foreign keys and constraints to keep linked records consistent.
- **Schema migration:** a version-controlled, repeatable change to database structure, applied across environments rather than editing production manually.
- **Tenant/Space isolation:** each backend read/write must verify the active Space and user permissions; UI hiding alone is not security.
- **Idempotency and audit:** retrying a financial request must not duplicate it; corrections preserve prior actions through reversal/amendment history.

### Open decisions

- Self-registration and password-based login are now confirmed; the remaining question is which account/contact verification and password-auth provider to use.
- **User confirmed 26 October 2026:** verification options should include SMS one-time code to a phone number or email one-time code. Whether users choose the channel or the society configures it remains open.
- Password recovery/fallback, MFA for privileged roles, session/device policy, notification channel, and final Space-specific registration questions remain unresolved.
- PostgreSQL remains the provisional server database direction. A first local schema migration now exists; deployment, backup/restore, data retention, and production migration tooling still need confirmation.

## 26 October 2026 — Password login and registration verification flow

### Decisions confirmed by the user

- Restore the original username/email + password login. The login screen has a **Sign up** link; existing users do not receive an OTP during ordinary sign-in because their contact channel was verified at registration.
- The registration form asks for name, surname, location, selected Space, Space-specific questions, email, cell phone, address, preferred name, password, and password confirmation.
- After successful account registration, send an OTP to either the email address or cell phone to verify that chosen contact. Do not send that code before account registration succeeds.

### Implementation and learning notes

- The login form and registration form are separate screens connected by a navigation link. Conditional form fields change when a user selects a Space type; current Space-specific questions are examples and require product confirmation.
- The OTP screen is only a UI preview. Form validation does not create an account, and no code is sent or verified because there is no identity backend/provider yet.
- Password login requires secure backend authentication, password hashing by a vetted service, account recovery, rate limiting, and protected session storage before it can be production-ready.

## 27 October 2026 — Normalized account and registration database

### Implemented database foundation

- Added `database/migrations/001_auth_registration.sql` for PostgreSQL. Account status, profile, address, email/phone contact, username, password credential, Space-specific form version/questions, registration submission/answers, verification challenge, sessions, and authentication events are separate tables.
- Login identifiers are separate from password credentials. The credential table stores only an encoded password hash and security counters; email sign-in resolves using the verified email contact. No plaintext password, OTP, or refresh token is stored.
- A registration selects an exact version of a Space-type form, and each answer points to a question from that form version. This is normalization: repeated form/question data is stored once and linked by keys, while answer records do not copy the question wording.
- OTP challenge metadata models a queued/sent/failed delivery and can only be used for registration-contact verification or password reset. The API must commit a pending registration before asking a delivery provider to send a code. The schema itself does not send or validate a code.
- Applied the migration to a fresh local PostgreSQL 14 development database and ran a synthetic registration insert through related tables in a transaction that was rolled back. The migration and relation inserts succeeded.

### Still not implemented

- No HTTP API, password hashing/verification implementation, rate limiting, email/SMS delivery provider, OTP verification service, or token issuance exists yet.
- The database does not grant Space membership from registration. Space directory, membership, invitations, join requests, and Society Space business tables remain future migrations.
- SQL constraints help maintain data integrity but do not replace server-side authorization or security controls. Use synthetic data locally and have password/OTP/session handling reviewed before production.

## 29 October 2026 — First local registration API slice

### Implemented

- Added a NestJS/TypeScript development API in `backend/` and a PostgreSQL connection pool. The backend—not Flutter—owns the database connection.
- Added health, account-registration, and contact-verification endpoints. Registration validates the selected database form version and writes the pending user, profile, South African address, email/phone contacts, username, Argon2id password hash, form answers, OTP challenge hash, and audit event in one transaction.
- Added single-use, ten-minute verification codes with a five-attempt limit and a timing-safe keyed-hash comparison. Account/contact activation happens only after successful verification.
- Added a local-only OTP test sink that returns a visibly labeled development code; this does not send an email or SMS. It is disabled in production and registration is rejected unless a real delivery service or the explicit local test sink is configured.
- Connected the Flutter registration and code-entry screens to the API client, added the username required by the existing database schema, and added a test fake so widget tests do not need a running server.
- Documented local setup and mobile-emulator API addresses in `backend/README.md`.

### Concepts learned and important boundaries

- **API:** a controlled HTTP interface that accepts app requests, validates them, applies business rules, and talks to the database. Database credentials stay on the server.
- **Transaction:** all registration records commit together, or none of them do, preventing partial accounts when a write fails.
- **Password hash:** Argon2id turns a password into a one-way verification value; the original password is never written to PostgreSQL.
- **OTP test sink:** a local development substitute for delivery that makes end-to-end testing possible without pretending that real email/SMS was sent. Never expose this in a public or production environment.
- This milestone does **not** implement password login/session issuing, real email/SMS delivery, distributed rate limiting, production secrets/deployment, account recovery, or Spaces memberships. It is suitable for local development/testing only and needs security/operational review before real users.

### Verification

- Backend TypeScript build and typecheck pass; runtime dependency audit reports no vulnerabilities (development-tool advisories remain to review).
- Flutter analyzer and widget tests pass, including registration and the API-backed verification screen using a fake server.
- Local HTTP/database smoke test succeeded with synthetic data: health returned connected, registration persisted, and verification changed the account to active and contact to verified. The backend was stopped after this check.

## 30 November 2026 — Password reset added to Phase 1

- The user confirmed that forgotten-password reset must be an actionable Phase 1 feature.
- The planned flow uses an already-verified contact and a time-limited, single-use verification code before allowing a new password. Generic responses, rate limits, secure password hashing, audit events, and an approved session-revocation policy are part of the security work.
- Password reset is not implemented yet. The local OTP sink is for development only; production recovery needs a configured delivery provider and security review.

### Concepts learned

- **Reset versus retrieve:** a secure system cannot reveal a user's original password because it stores a one-way password hash. Account recovery verifies control of an approved contact, then lets the user choose a new password.

## Password login and Space-category landing

### Implemented

- Added `POST /api/sessions` for username or verified-email plus password login. It checks active account status, uses the stored Argon2id hash, records login events, applies a five-failure/15-minute credential lock, and creates a 12-hour opaque session token.
- The database stores only the token's SHA-256 hash. Flutter keeps the returned token in memory, revokes it on sign-out, and does not persist it across app restarts.
- Added `GET /api/spaces/types` and a signed-in Spaces hub with Spaces, Invitations, and Help tabs. The hub separates active membership from offerings and currently shows an honest empty-membership state because there are no membership records yet.
- Category cards and the Shared Funeral Case offering follow the reviewed Spaces-and-offerings mockup. Access-request actions explain that join requests are not connected; they do not create membership or grant private access.
- Added widget coverage for login navigation, category loading/selection, and sign-out. Backend build and Flutter widget tests pass.

### Concepts learned and remaining boundaries

- **Session token:** a random bearer secret used to associate app activity with a signed-in account. Store only a cryptographic hash on the server and keep the raw token out of the database and logs.
- **Credential lockout:** failed-password counters and a temporary lock make repeated guessing harder; the current in-memory API throttle and per-account lock are development safeguards, not production abuse protection.
- **Category versus Space:** a category describes a kind of organization. A real Space, its members, invitations, and join requests need separate records and authorization rules.
- The current landing is a category chooser, not the previously planned directory. It does not browse real Spaces, submit join requests, or grant access. The current session is memory-only and has no refresh/rotation flow; password recovery and real OTP delivery also remain unimplemented.

## 30 November 2026 — Optional Society access request and push alerts

### Implemented

- Signup can optionally select an active, discoverable Society Space. The selection is stored as a request target, not as a membership; users can still complete signup without selecting a target.
- After OTP verification, the app preserves the sign-in step. On the next sign-in it asks for the Society member number and submits the pending access request. The Explore Societies screen now uses the same member-number request form.
- The API keeps requests pending for Chairperson approval, exposes them in the approver dashboard, and sends a generic FCM notification to registered Chairperson devices when push is configured.
- The local development database applied migration 016. Flutter analysis/widget tests and the backend typecheck/build pass.

### Concepts learned and remaining setup

- **Intent versus authorization:** selecting a Society while registering records the user's intent. It does not create a membership or expose private data; the existing member-number request and Chairperson approval remain separate steps.
- **Firebase Installation ID (FID):** the current Flutter Messaging API registers an app installation and emits its FID. The backend associates that identifier with the signed-in account; sign-out removes it. No applicant identity or member number is included in push content.
- **Push versus in-app source of truth:** push delivery is a convenience alert. The pending request remains in PostgreSQL and appears in the authorized dashboard, so an unavailable push service does not lose the request.
- Actual delivery still needs Firebase app configuration for Android/iOS, backend Application Default Credentials, and APNs setup for iOS. FCM delivery was not testable without those project credentials.

## 9 December 2026 — Local password-reset workflow

### Implemented

- Connected the login screen's “Forgot password?” link to a reset screen.
- Added API endpoints to request a reset code and submit the code with a new password. Requests use a generic response; only an active account with an already verified contact receives a development code.
- The reset challenge is purpose-bound, stored as a keyed hash, expires after 10 minutes, and allows five verification attempts. Requests are throttled per API client and limited per account.
- A successful reset stores an Argon2id hash, clears login lockout state, consumes the challenge, records a password-change audit event, and revokes all active sessions.
- Validation uses the existing development OTP sink only. No real email/SMS provider was added, and the feature is not enabled for production.

### Concepts learned

- **Account enumeration:** a recovery endpoint must not reveal whether a username or email is registered. The request response stays generic; the local-only development code is an explicit test exception.
- **One-time challenge:** a reset code is bound to the account and purpose, stored as a keyed hash, expires, has limited attempts, and can be consumed only once.
- **Session revocation:** after a password reset, existing sessions are invalidated so a person who may have had access to the old password cannot continue using an old session.
- **Development sink vs. delivery provider:** returning a code in a local API response is useful for testing, but it does not send an email/SMS and must not be used in production.

## 9 December 2026 — Society payment and proof workflow

### Implemented

- Added two contribution paths: a Stitch-hosted Pay By Bank request (PayShap when enabled by the provider) and an image upload for manual bank-transfer proof.
- Society receiving details are stored separately from funeral-case payout details. Chairpersons and Treasurers can edit them, and changes record the actor and changed field names.
- Proofs are linked to a specific member contribution and remain pending until an authorized officer reviews them. Approval updates the contribution ledger; rejection does not.
- Payment initiation amount and member/contribution association are selected by the backend. A Stitch `PaymentReceived` confirmation is verified with the Svix webhook signature before the ledger is updated; app redirects are not authoritative.
- Scan to Pay remains a separate provider integration and is deferred. Stitch test credentials, the allowlisted HTTPS return URL, a reachable webhook, and per-Society merchant onboarding still need to be configured before real test payments can run.

### Concepts learned

- **Merchant versus Society account:** each Society's provider merchant configuration must route settlement to that Society's registered beneficiary account. The app should not pool Society money in a platform account.
- **Webhook verification:** a provider sends a signed server-to-server notification. The API verifies the signature over the exact raw request body and processes event IDs idempotently; returning to the app is not evidence that funds arrived.
- **Proof versus payment:** an uploaded receipt is a claim requiring officer review. It does not update the contribution ledger by itself.
- **Idempotency and double-credit prevention:** provider events can be retried, so the database records unique event IDs and contribution updates run transactionally.
- **Image permissions and size limits:** camera/photo access is requested only for receipt capture, accepted image formats are checked by the API, and stored proof images have a size limit and role-restricted access.

## 9 December 2026 — Platform-admin Society onboarding

### Implemented

- Added a platform-admin-only mobile workflow to create a Society and its Space in onboarding, capture registered/contact/address information and the initial fee schedule/receiving account, and add initial officer member records with Society office roles.
- Added transactional backend endpoints to load office roles, list pending Societies, create the initial setup, and explicitly activate a Society. Migration 018 stores registered details and audited create/activation events.
- Activation is a separate, reasoned action. The API requires a Chairperson, Treasurer, current fee schedule, and receiving account before it activates the Society and Space.
- Confirmed that setup officer records are not app accounts and do not grant private Space membership. Full-roster import, authority-document verification, and verified account linking remain separate workflows.

### Concepts learned

- **Authentication versus authorization:** `admin` is the login username for an existing account, while `platform_admin` is a separately granted and revocable permission. The database account ID is a UUID; usernames are not hardcoded IDs or passwords.
- **Onboarding versus activation:** onboarding records are intentionally unavailable as active Society Spaces. A separate operator decision activates them only after required setup records are present.
- **Transaction boundary:** Society, Space, starting fees, receiving account, officer member records/roles, and audit event are committed together so a partial setup is not left behind if one write fails.
- **Governance records versus login access:** an officer title is a Society role, not an app identity or permission to sign in. Account linking and Space membership require their own authorized workflows.

### Verification and next step

- Backend type-check/build, Flutter analysis, and the focused onboarding/activation widget test passed. Migration 018 was applied to the local development database.
- Full Flutter suite and an authenticated end-to-end create → onboarding visibility → activation test remain to be run with synthetic Society/member data. Do not use real bank or contact details in development.

## 9 December 2026 — Society bank selector

- Replaced the free-text receiving-bank field in Society onboarding with a required dropdown. It lists 29 institutions from the South African Reserve Bank's registered-banks register, including mutual banks and locally registered branches of foreign banks.
- Put the five major banks (Standard Bank, FNB/FirstRand, Absa, Nedbank, and Capitec) first; sorted the remaining options alphabetically. The API continues to receive the selected bank name as a string.
- This is a fixed client-side list based on the current register, so it should be refreshed when the Prudential Authority updates its register.

## 9 December 2026 — Simplifying Society identifiers

- Removed the manually entered internal Society Code from initial setup; the API now generates a unique code from the Society name and a random suffix.
- Made initial officer member numbers optional at creation, since the administration office may not have official identifiers ready. Added a pending-review action to assign or correct them with an audit reason.
- Activation now stays disabled in the app and is rejected by the backend until every initial office holder has an official member number. This protects later member matching and account-linking flows from placeholder or invented identifiers.
- Added migration 019 to permit null member numbers during onboarding and include member-number assignments in the onboarding audit; migration 018 remains unchanged.
- Applied migration 019 to the local development database. Backend type-check/build, Flutter analysis, and the focused onboarding workflow widget test all pass.
- An authenticated end-to-end Society creation → pending review → member-number assignment → activation test remains outstanding; use synthetic data only.

## 10 December 2026 — Society activation confirmation

- Added explicit success and failure dialogs after activation requests so the operator sees whether the server confirmed the status change and receives any server error message.
- The pending review card now reports when its fee schedule is not current. Activation still requires a current schedule; a future-dated schedule remains staged until its effective date.
- Checked the local database for the Society shown in the app (`STRONGER-TOGETHER-SOCIETY-3FBD297E0282`). The Society and Space records exist, but both remain `onboarding`; there is no activation audit event. The fee schedule starts on 25 December 2026, so activation is not currently eligible.
- Backend type-check/build, Flutter analysis, and the focused workflow test covering both failure and success confirmations pass. The iPhone 17 Pro simulator was hot-restarted and reported no runtime errors.

## 10 December 2026 — Member contribution deadlines and Society subscription

### Implemented

- Added a required Society-agreed day of month for member contribution deadlines. The backend generates recurring contribution rows for active Societies, applies the fee schedule effective on each due date, and safely catches up missed periods without duplicate rows. Due days 29–31 use the final day of shorter months.
- Added a separate platform-subscription model with R100/month and R1,200/year Paystack plans. The Society representative's contact email is used to initialize hosted checkout; the platform admin shares the payment link. The Society cannot activate until signed webhook events confirm both the first charge and the recurring subscription.
- A future member-fee effective date no longer blocks activation. Failed later subscription renewals mark billing past due but do not automatically suspend Society access.
- Added migrations 020–022 and applied them to the local development database. The later migrations distinguish verified subscription creation from the first charge and require audit-backed confirmation of a due day for older onboarding records.

### Concepts learned

- **A recurring due day versus an effective date:** the due day is each member's monthly deadline; `fees_effective_from` determines when the Society's monthly amount becomes applicable. These are stored and enforced separately.
- **Generating a ledger versus detecting arrears:** the arrears query can only compare contribution rows that exist. A daily, idempotent backend task creates those rows first; a database uniqueness rule makes reruns safe.
- **Hosted checkout and webhooks:** the Society representative pays on Paystack's page. The app return is not proof of payment; the backend verifies the raw-body signature and amount before activation can proceed.
- **Separate money flows:** member payments go to the Society's bank account; the application subscription is platform revenue tracked in separate tables and must not credit the Society contribution ledger.

### Verification and next step

- Migrations 020–022 applied successfully to `funeral_spaces_dev`; existing monthly contribution dates set the legacy Society due day to 25, but pending Societies must confirm that day before activation.
- Backend type-check/build, Flutter analysis, and the focused onboarding widget test passed.
- Paystack credentials and plan codes are now configured for development; public webhook delivery still needs end-to-end confirmation.

## 29 December 2026 — Subscription price update and payment verification

- Updated the fixed application subscription options to R399/month and R4,788/year.
- Paystack confirmed the configured plans use those exact ZAR prices. The existing Stronger Together checkout reference verified as successful for R399, while the local checkout still held its earlier R100 amount.
- Updated server-side payment verification to reconcile that stale local amount only when Paystack confirms success, currency, and the currently configured plan price. The payment ledger continues to use the provider-verified amount rather than a manually entered value.
- Added migration 025 to remove the obsolete hard-coded database price constraint. The migration is applied to the local development database.
- Ran the callback verification successfully: the checkout and payment ledger now record R399. The Society remains in onboarding because its agreed contribution due day has not yet been confirmed; the other checked activation prerequisites are satisfied.
