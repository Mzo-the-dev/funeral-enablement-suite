# Funeral Spaces database — account and registration foundation

This folder contains the PostgreSQL schema for account registration and login. The local NestJS API now verifies passwords and issues revocable sessions, but this remains a development implementation: there is no real OTP delivery integration, refresh-token rotation, or production-ready authentication service.

For a visual relationship diagram and plain-language registration/login walkthrough, see [ERD.md](ERD.md).

## What the schema stores

The migration is under the `funeral_spaces` schema and separates data by purpose:

- `app_user` stores account lifecycle/status, not profile details or credentials.
- `user_profile` stores names and an optional PNG/JPEG/WebP avatar (maximum 512 KiB); `user_address` stores street address and locality (province is optional because the current signup form does not ask for it separately); `user_contact` stores normalized email/phone values and their verification state.
- `auth_login_identifier` stores a unique username separately from the password record. Email login resolves through the user's verified `user_contact` row, so username and email cannot be accidentally conflated.
- `auth_credential` stores only the password hash and login-security counters. It must contain a strong, encoded Argon2id (or reviewed provider-compatible) hash—never a plaintext or reversibly encrypted password.
- `space_type`, `registration_form_version`, and `registration_question` define the selected Space category and its versioned extra questions.
- `society`, `space`, and `society_onboarding_batch` represent a society, its actual Society Space, and an idempotent onboarding/import batch.
- `society.contribution_due_day` stores the Society-agreed monthly member contribution deadline. Once a Society is activated, the backend generates monthly `society_contribution` rows for eligible members, using the fee schedule effective on each due date. Due days 29–31 are clamped to the last calendar day of shorter months; arrears continue to compare each contribution row's `due_date` with the current date.
- `society.activated_at` anchors contribution generation so an activated Society is not charged for periods before activation. Existing active development Societies start generation from migration 020; onboarding Societies get their activation timestamp when activated.
- `society_registered_details` stores the Society registration number, primary contact, and optional physical/postal addresses. `society_onboarding_audit` records who created or activated a Society, why, and a minimized before/after summary, including audited assignment of official initial member numbers. Automatic activation records a distinct action with no human actor.
- `society_member`, `covered_life`, `society_office_role`, and `society_office_assignment` hold organization records. Member numbers may be null while an initial Society is in onboarding, but activation requires an official number for every initial office holder. Imported members are not platform accounts; `linked_app_user_id` is null unless a separately verified workflow or local synthetic test fixture links it.
- `society_record_change` stores actor-attributed before/after JSONB snapshots for member and covered-life create, update, and deactivation operations. Access is restricted by the API to Society member managers.
- `funeral_case.assigned_to_member_id` routes newly registered cases to the active Vice Chairperson. Members see their own case statuses; authorized officers receive their decision queue and permitted case history. Vice Chairpersons retain visibility of assigned cases after approval.
- Funeral cases store the deceased's name or ID, date of death, the matching covered-life reference, and a payout bank-detail snapshot. The API accepts a case only when the deceased is an active covered life for the reporting member on the date of death. A separate payout status tracks `not_started`, `in_progress` after approval, and `completed` after an authorized Chairperson or Treasurer confirms payout; completion records the responsible member and timestamp.
- `space_membership` grants an account active access to a specific Space. When `society_member_id` is set, a database constraint ensures the membership User is the same User linked to that Society member. It is separate from public discovery; the API requires a live session and an active membership before listing a Space as accessible.
- `platform_admin` stores explicitly granted, revocable platform-admin roles. `platform_admin_audit` records operator grants and narrowly scoped account/member link repairs with before/after snapshots and a required reason. The repair transaction does not create accounts or edit general Society-member data.
- `society_fee_schedule` stores society-specific, effective-dated amounts as fixed-precision ZAR values. A fee schedule is a policy record, not a payment or contribution ledger.
- `society_payment_account` stores a Society's receiving bank details and the legacy Stitch merchant reference. Chairpersons and Treasurers can update bank details through the API; changes record the actor and changed field names without duplicating account numbers in the audit log. Updating those details disables the existing Paystack subaccount until a platform admin confirms the replacement details and provisions a new one.
- `society_platform_subscription` and its checkout, payment, and webhook-event tables separately track the platform's recurring Paystack subscription for each Society. They never use the Society's Stitch merchant account or credit the Society contribution ledger. The first payment and a Paystack subscription-created event are both required before onboarding activation; once those and all other setup requirements are satisfied, the Society and its Space activate automatically. A failed renewal is recorded as `past_due` without automatically suspending the Society.
- `society_payment_proof` stores uploaded JPEG/PNG/WebP evidence against one member contribution and keeps it pending until a Chairperson or Treasurer reviews it. Uploading evidence alone never changes the contribution ledger.
- `society_paystack_subaccount` stores per-Society, per-test/live Paystack subaccount status and code. Provisioning is an explicit platform-admin action; an audit records the actor and outcome without copying bank account data.
- `society_payment_attempt` stores legacy Stitch attempts and Paystack one-time contribution checkouts against one contribution. Paystack transaction verification or the signed shared webhook must match the stored reference, exact amount, and ZAR currency before a confirmed payment updates the ledger; redirects and client-side status never confirm payment.
- `society_payment_webhook_event` records verified provider event IDs for idempotent handling. Payment image data is stored in PostgreSQL with a 5 MiB limit; access to proof images and review actions is restricted to Chairpersons and Treasurers by the API.
- `registration_submission` stores the selected Space type, chosen contact to verify, form version, registration state, and an optional `requested_space_id` intent. It does **not** create a Space membership.
- `push_device` stores a signed-in user's Firebase installation ID for optional push delivery. Membership requests remain in the database and approver dashboard if FCM is not configured.
- `registration_answer` stores each response as a separate row linked to its exact question and form version.
- `verification_challenge` stores a keyed hash of an OTP and delivery/expiry/attempt metadata, not the OTP itself. It supports both post-registration contact verification and password-reset verification.
- `auth_session` stores only a hash of the opaque 12-hour session token so sessions can be revoked without storing the bearer secret. The column is currently named `refresh_token_hash`; the local API does not yet implement a refresh/rotation flow.
- `auth_event` stores a limited audit trail without passwords, codes, tokens, or unnecessary personal data.

The initial versioned form prompts mirror the current UI examples for Society, Parlour, Family, and Supplier Spaces. They are product placeholders; update the form version and prompts after confirming the actual questions. Selecting a Space type does not itself grant membership or private access.

The society-onboarding migration adds actual Space and society records, an idempotent batch record, society roster/covered-life/governance data, and effective-dated fees. Public Space discovery is separate from these private records and returns only explicitly discoverable Space profile fields.

Platform-admin Society setup generates the internal Society Code and creates the Society and its Space in `onboarding`, stores the registered details, initial fee schedule, agreed monthly contribution due day, and receiving account, and adds only the initial office-holder member records and assignments. The Society contact email is required for application-subscription billing. Initial official member numbers may be entered during setup or assigned during review before activation; the Society-agreed due day can also be confirmed or changed during review. Both changes are audited and re-check automatic activation. Officer records do not create login accounts or Space access. A Society and its Space activate automatically when an assigned Chairperson and Treasurer, all initial member numbers, a confirmed contribution due day, a fee schedule, receiving bank details, and a confirmed first Paystack subscription payment are present. Member fees begin on the schedule's effective date; that date need not be current at activation.

## Registration and authentication sequence

1. The API validates the form and normalizes email/phone values (email normalization and phone-number E.164 policy must be agreed and consistently applied).
2. In one database transaction, create the pending `app_user`, `user_profile`, address, contacts, `auth_credential`, `registration_submission`, and required `registration_answer` rows. The password is hashed in the trusted API/authentication service before insertion.
3. Commit the account and registration first. Only then request code delivery from the email/SMS provider. Create/update the `verification_challenge` delivery state only through the backend. A queued/failed delivery has no `sent_at` or `expires_at`; after the provider confirms delivery, set `delivery_status = 'sent'`, `sent_at`, and `expires_at`.
4. Verify the submitted code through the backend using a constant-time comparison of a keyed hash; enforce expiry and attempt limits. In a transaction mark the selected contact verified, the registration verified/completed, and the account active. Never accept a code based only on client-side validation.
5. Login accepts a username or verified email plus password. The NestJS API resolves the identifier, verifies the Argon2id hash, rejects accounts that are not active, applies a per-process request throttle and credential lockout, and issues a 12-hour opaque session token. Store only its SHA-256 hash in `auth_session`; Flutter currently keeps the raw token in memory and sends it only when signing out.
6. Password recovery uses a purpose-bound `password_reset` challenge tied to an already verified contact. The local API returns generic request responses, rate-limits requests, stores a keyed code hash, and enforces expiry and attempt limits. A successful reset updates the Argon2id password hash, clears login lockout state, consumes the challenge, records an audit event, and revokes all active sessions. The local development OTP sink is not real email/SMS delivery.

Database constraints enforce relationships and uniqueness; they do not replace API authorization, password verification, OTP checks, or transaction rules. Application DB credentials should be least-privilege and secrets must stay outside the repository. The Flutter client must never connect directly to PostgreSQL.

## Apply locally

Requires PostgreSQL 13+ (for built-in `gen_random_uuid()`), and a local development database. Migrations are one-time and transactional; check the migration history before applying them again:

```sh
createdb funeral_spaces_dev
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/001_auth_registration.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/002_society_onboarding.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/003_space_membership.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/004_society_transparency.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/005_user_profile_avatar.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/006_society_member_management.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/007_funeral_case_routing.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/008_funeral_registration_details.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/009_funeral_case_payout_constraint.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/010_funeral_case_covered_life_link.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/011_society_covered_life_limit.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/012_society_membership_account_link.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/013_funeral_case_payout_lifecycle.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/014_platform_admin_repair_workflow.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/015_platform_admin_revocation_audit.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/016_space_access_requests_and_push_devices.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/017_society_payments.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/018_platform_admin_society_onboarding.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/019_optional_onboarding_member_numbers.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/020_society_due_day_and_subscriptions.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/021_paystack_subscription_event_fields.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/022_confirm_society_contribution_due_day.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/023_audit_society_contact_email_updates.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/024_automatic_society_activation.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/025_society_subscription_pricing.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/migrations/026_paystack_society_contributions.sql
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/seeds/001_stronger_together_society.sql
# Optional: requires an existing active testperson / test@email.com account; does not create or reset its password.
psql "postgresql://localhost/funeral_spaces_dev" -v ON_ERROR_STOP=1 -f database/seeds/002_testperson_active_society.sql
psql "postgresql://localhost/funeral_spaces_dev" -c 'SELECT version, description, applied_at FROM funeral_spaces.schema_migration ORDER BY version;'
```

Run these commands from the repository root in order. Check `funeral_spaces.schema_migration` before applying an already-applied migration. The main demo seed is idempotent and creates Stronger Together Society with 25 active members, 10 deactivated members, 250 active covered lives, six active office assignments, a discoverable Society Space, and a society-specific R250.00 monthly / R1,000.00 joining fee schedule. The separate development-only `002_testperson_active_society.sql` seed links the existing active `testperson` / `test@email.com` account to member `STS-036`, grants it an active Society Space membership, and adds one synthetic covered-life record for funeral workflow testing. It does not create or reset an app account or password. Both seeds refuse to run unless the current database is named `funeral_spaces_dev`; use synthetic data only in development and tests. Replace the local connection URL for your own PostgreSQL user/database. Do not put production credentials in shell history or project files.

Platform-admin grant and revocation are operator-only: from `backend/`, run `npm run admin:grant -- <username-or-verified-email> <reason>` against an existing active account, or `npm run admin:revoke -- <username-or-verified-email> <reason>` to disable an active role. Both commands record before/after state in `platform_admin_audit`; neither can create an account. Do not grant or revoke a role without authorization.

The Society setup screen is visible only to an active platform admin, and the API checks the role on every onboarding request. The operator login `admin` is a username for an existing active app account; `user_id` is still a UUID. No default admin account or password is created. Bootstrap or revoke that account only through the audited operator commands above.

## Not implemented yet

- Session refresh/rotation.
- Production-grade distributed rate limiting, monitoring, and authentication/security review.
- Real email/SMS provider, OTP delivery, retry policy, and delivery-failure handling. Local registration and password-reset codes are available only through the development OTP sink.
- Full-roster CSV upload/review, authority-document verification, production identity verification and hardened operator controls for platform-admin grants/revocations, and production invitation/role administration. The current operator setup captures initial office holders only; the full Society roster can be imported in a separately reviewed workflow. The platform-admin repair tool only links existing records and refuses pending Society membership requests. The test account membership is a local synthetic fixture only.
- Automated bank-statement import/reconciliation. Payment-proof decisions and verified Stitch receipts update the Society contribution ledger. Platform subscriptions use a separate Paystack ledger; provider credentials, configured plans, public webhook delivery, and production rollout still need operational setup.
- Automated migration runner, test database setup, production deployment, backups, retention, and privacy/legal review.
