# Funeral Spaces — Project Context & Handoff

**Last updated:** 9 December 2026
**Purpose:** Portable context for continuing this project in another VS Code workspace or chat. Read this before planning, research, design, or implementation.

## Project assistant name

**Name:** Funeral Spaces Build Partner

When the user starts a new session with “Funeral Spaces Build Partner,” treat it as a request to continue this project using this handoff and the project guidelines. This phrase is a continuity cue, not a technical guarantee that chat history or memory will automatically load in every workspace/account.

## Product summary

Funeral Spaces is a proposed connected digital platform for South African funeral societies, parlours, families, and eventually suppliers. It uses secure, role-specific workspaces called **Spaces**, which may connect through a shared funeral case when needed. A connected journey must not merge distinct records or permissions.

The current concept and roadmap are recorded in:

- [Research and planning/FUNERAL SPACES.md](Research%20and%20planning/FUNERAL%20SPACES.md) — project concept and strategy in Markdown.
- [Research and planning/Funeral_Spaces_Platform_Concept_and_Strategy.docx](Research%20and%20planning/Funeral_Spaces_Platform_Concept_and_Strategy.docx) — source concept document.
- [Research and planning/Funeral Spaces - Society Space Product Requirements and Design.md](Research%20and%20planning/Funeral%20Spaces%20-%20Society%20Space%20Product%20Requirements%20and%20Design.md) — current visual-first Society Space requirements/design proposal; read the latest version before changing it.
- [Research and planning/Learning/Mobile App Learning Journal.md](Research%20and%20planning/Learning/Mobile%20App%20Learning%20Journal.md) — learning concepts and project decisions for the user.
- [database/ERD.md](database/ERD.md) — plain-language ERD for the implemented account/registration PostgreSQL tables.
- [database/README.md](database/README.md) — database setup, migration, and auth-flow notes.
- [database/migrations/001_auth_registration.sql](database/migrations/001_auth_registration.sql) — initial account/registration schema migration.
- [mobile/lib/main.dart](mobile/lib/main.dart) — initial Flutter login screen implementation.
- [mobile/test/widget_test.dart](mobile/test/widget_test.dart) — widget tests for login screen structure and interactions.
- [mobile/web/index.html](mobile/web/index.html) — Flutter web entry point added for visual browser previews.
- The Society Space requirements describe the product direction. The current implementation includes a Flutter client, NestJS API, and PostgreSQL migrations through 018; the backend and mobile READMEs describe implemented behavior and remaining setup.

## Current plan and decisions

- Initial product focus: **Phase 1 Society Space**, for self-managed funeral societies.
- Initial workflow focus: society profile/rules, members and covered lives, contributions and receipts, statement import/reconciliation, roles/approvals, funeral notification/checklists/status, reports, and audit history.
- Later roadmap: **Phase 2 Parlour Space**, **Phase 3 Family Space and cross-Space workflow**, **Phase 4 supplier marketplace and advanced automation**.
- Android and iOS are both first-class target platforms from the start. Do not plan iOS as a later port.
- Current provisional mobile recommendation: Flutter/Dart. Provisional backend direction: NestJS/TypeScript modular monolith and PostgreSQL. SQLite is a possible on-device option only if offline needs are validated. These are recommendations, not final commitments.
- Strong mobile UX is essential: clear workflows, low friction, accessible controls, visible next steps, calm language, and trust/traceability.
- The Society Space design is evolving with user decisions. Confirmed for Phase 1: keep the green palette and Home → Members → Contributions → Funeral cases → More navigation; English is the first-pilot language. Roles/approval rules, offline behavior, member-visible records, and local workflows still need validation.
- The Flutter app in `mobile/` supports Android, iOS, and web. It has registration/OTP verification, password login, a signed-in Spaces hub, Society browsing, member-number join requests, Society operations screens, and platform-admin Society setup.
- A local NestJS API supports registration, contact verification using the development-only OTP sink, password login/recovery, opaque sessions, membership requests/approvals, role-checked Society operations, and transactional, audited platform-admin Society onboarding. The local auth flow is not production-ready; real email/SMS delivery remains unimplemented.
- Society payment workflow: the user selected Stitch as the first provider, with PayShap/Pay By Bank in the initial release and Scan to Pay deferred. Members can view Society bank details, initiate a Stitch-hosted payment when merchant setup is ready, or submit receipt images for officer review. Chairpersons/Treasurers manage receiving details and review proof; only verified provider confirmation or officer approval updates the contribution ledger. Stitch test credentials and per-Society merchant onboarding are still not available/confirmed.
- Society onboarding decision (9 December 2026): use the existing active username `admin` as the operator account, backed by the revocable `platform_admin` role (the database user ID remains a UUID). Platform admins capture Society identity/registered details, the Space profile, starting fees and receiving account, and initial officer member records/roles. Societies remain in onboarding until explicit, audited activation; a Chairperson and Treasurer are required. Initial officer records do not create app accounts or grant Space membership.
- The mockup brands the screen “EverBond” while the platform concept is “Funeral Spaces”; confirm their intended relationship before final brand decisions or release.
- Registration/authentication decisions: existing users sign in with username/email + password; do not send OTP during ordinary login. Registration collects the agreed profile, contact, Space-selection, and password fields. The local Flutter app is connected to the development API for registration and OTP verification; its returned development code is not real email/SMS delivery. Account-versus-Space-membership separation remains mandatory.
- Access-request decision (30 November 2026): Society signup may optionally select a discoverable Society Space. After OTP verification and the normal sign-in step, the app asks for the member number and submits a pending join request; signup still works without a target. Explore also supports the same request flow. Approval never happens automatically. The API and mobile app support generic FCM alerts plus the approver dashboard, but Firebase/APNs project setup is still required for actual delivery.
- Other user-confirmed Phase 1 decisions (26 October 2026): retain the green palette and Home → Members → Contributions → Funeral cases → More navigation; English is the first-pilot language. Society roles/approval boundaries, offline behavior, and member visibility of own contributions/covered lives remain unresolved.
- Phase 1 decision (30 November 2026): include a secure forgotten-password reset flow using an already-verified contact, generic responses, expiring single-use codes, rate limits, secure password hashing, and audit events. Implemented locally on 9 December 2026 using the development-only OTP sink; a successful reset clears login lockout and revokes all active sessions. Real email/SMS delivery and production hardening remain outstanding. Never store plaintext passwords or treat the development OTP sink as production delivery.
- Database foundation: migrations 001–018 cover registration/authentication, Society operations, membership requests, optional push-device registrations, Society payments, and operator onboarding. Migration 018 is applied to the local development database. Apply it in any other database before starting the updated API; provider credentials, webhook subscriptions, and merchant references are configured separately.
- The user is new to the suggested stack and wants to learn. Before any code change or implementation, explain what will be done, why, and relevant unfamiliar concepts in beginner-friendly terms. Update the learning journal with meaningful milestones.
- The user expects thorough South African-context research, no unsupported assumptions, clear fact/assumption distinctions, and explicit uncertainty. When unsure, state that alternative approaches are being considered/requested and present options with trade-offs.
- The user earlier requested approval before research points are added to the research document. Present findings and ask whether they are worth noting; do not silently treat new findings as approved.

## Product and safety boundaries

- Treat POPIA/privacy, access control, consent, retention, incident response, and sensitive family/member information as foundational. This is product planning, not legal advice; refer legal/regulatory questions to qualified South African professionals.
- Initially keep society funds in their existing society bank accounts; do not imply the platform will hold/pool funds or initiate transfers.
- Do not arrange insurance or make binding benefit/claim decisions without legal/regulatory review. A software eligibility flag is informational and must show its rule basis; exceptions go to authorized people.
- Do not silently auto-confirm uncertain payment matches. Preserve audit history for changes, approvals, reversals, and corrections.
- Each Space must follow least-privilege access. Shared funeral-case data must be explicitly scoped to person, purpose, and duration; a family or supplier must not get society committee/financial records by default.

## Work completed so far

1. User provided the full **Funeral Spaces: Concept, Product Strategy & Validation Plan** context, with South African setting and a phased Spaces roadmap.
2. Discussed cross-platform support. User confirmed Android and iOS are both intended; future design and build should preserve both.
3. Created the Mobile App Learning Journal and established that explanations should precede implementation.
4. Created persistent project guidelines for research, learning, UX, platform parity, and privacy boundaries.
5. Drafted the Society Space product requirements and design proposal with workflows, screen sketches, proposed color direction, sign-in considerations, navigation, buttons, gesture/sheet/dialog patterns, requirements, and cross-Space architecture. It remains a proposal for review.
6. User moved/created the current workspace at `~/Developer/Funeral Enablement Suite/`. The former Documents path no longer resolved on 26 October 2026. Continue from the current workspace and never overwrite the older location without checking.
7. Reviewed the exported login screen at `Screen designs/Screen mock up-exported.pdf` and created a Flutter Android/iOS scaffold in `mobile/`. The first Flutter screen approximates the export; required-field validation and password visibility work. Authentication entry points are explicit placeholders. `flutter analyze` and `flutter test` passed.
8. Added Flutter web support for quick visual preview. Static build passed and was served at `http://127.0.0.1:5321`; screenshot reviewed at a 440 × 956 viewport. The preview server is a temporary local process and can stop when its terminal closes.
9. Added Phase 1 login/registration requirements and a provisional PostgreSQL schema/migration design to the Society Space requirements. These require user approval and workflow/security validation; no auth provider or database service is wired up.
10. This handoff was created to preserve portable project context; the ChatGPT/Copilot chat transcript itself is managed by VS Code, not embedded here.
11. Recorded the user's 26 October registration decisions: self-registration with or without invitation, no automatic Space membership, Spaces landing after login, invitation notification/review, Space join requests, SMS/email OTP support, English pilot language, and existing navigation/green palette retained. Updated requirements and journal; no API or database code has yet been implemented.
12. On 27 October 2026, created and validated the initial PostgreSQL account/registration migration. It separates account, profile, contact, address, login identifier, and password-hash credential data; stores per-version Space questions and answers; supports delayed email/SMS verification challenge metadata and revocable hashed sessions. Applied successfully to a fresh local PostgreSQL 14 database and smoke-tested the registration relational inserts in a rolled-back transaction. Backend/auth provider and actual delivery remain unimplemented.
13. On 9 December 2026, added the Society contribution-payment workflow: bank receiving details are editable only by Chairpersons/Treasurers; members can start a Stitch-hosted Pay By Bank request or submit a JPEG/PNG/WebP payment proof; pending proofs require officer review; a signed Svix webhook is the only provider confirmation that can credit a contribution. Migration 017 adds the related records. Run mobile/backend checks and apply the migration before exercising the workflow. Live/test payment initiation remains gated on Stitch credentials, allowlisted HTTPS return URL, webhook subscription/secret, and an onboarded Stitch merchant reference for each Society.
14. On 9 December 2026, added the platform-admin Society setup flow. Migration 018 stores registered Society contact/address details and audited creation/activation events. An existing active `admin` login with a separately granted platform-admin role can capture Society/Space details, initial fees and receiving account, and first officer member records/roles; Society and Space stay in onboarding until explicit activation. Full-roster import, authority verification, and app-account linking remain separate.

## Immediate next step

Migration 018 is applied to the local development database. Next, exercise the Society setup flow using synthetic details and confirm it remains invisible until explicit activation; do not enter real bank or contact details in development. The local `admin` account was verified active with an active platform-admin role; use its existing credentials and never create or share a default password. Apply/verify migrations in any other database before starting that API. Then validate payment-proof review and Stitch test payments; contact Stitch through secure onboarding channels to confirm the multi-Society merchant/settlement model, obtain test-client credentials, register each Society merchant beneficiary, allowlist an HTTPS return URL, and subscribe the HTTPS webhook endpoint. Keep secrets out of chat and source control. Scan to Pay remains a separate future integration. Also configure a Firebase project and APNs credentials before expecting real push delivery, and complete production security/privacy review before launch. The local password-reset flow still needs a real, monitored email/SMS provider before it can operate outside development. Continue validating Society workflows and confirm the EverBond vs. Funeral Spaces brand relationship before final branding.

## How to continue in another workspace/chat

1. Open `~/Developer/Funeral Enablement Suite/` as the VS Code workspace.
2. Start a new Copilot Chat and say: **“Funeral Spaces Build Partner — read PROJECT_CONTEXT_AND_HANDOFF.md and the project guidelines, then continue from the current open decisions.”**
3. If project/repository memory is available, also ask to use the Funeral Enablement Suite guidelines. Keep this handoff file in the project so the context remains portable even if memory is unavailable.
4. To find earlier chat sessions, open the VS Code Chat view and use its history/sessions list (often shown with a clock/history control or in the Chat view menu). Select the prior session to resume if it is still retained. UI labels can differ by VS Code version/settings. VS Code persists chat sessions according to its chat-history/workspace-storage behavior; this Markdown file is a practical project summary, not a full transcript export.
