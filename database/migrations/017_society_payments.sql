BEGIN;

CREATE TYPE funeral_spaces.society_payment_proof_status AS ENUM (
    'pending_review',
    'approved',
    'rejected'
);

CREATE TYPE funeral_spaces.society_payment_status AS ENUM (
    'initiating',
    'pending',
    'received',
    'received_unapplied',
    'failed',
    'cancelled',
    'expired',
    'unsettled'
);

ALTER TABLE funeral_spaces.society_contribution
    ADD CONSTRAINT society_contribution_payment_identity
    UNIQUE (contribution_id, society_id, member_id);

CREATE TABLE funeral_spaces.society_payment_account (
    society_id uuid PRIMARY KEY
        REFERENCES funeral_spaces.society(society_id) ON DELETE RESTRICT,
    bank_name text NOT NULL,
    account_name text NOT NULL,
    account_number text NOT NULL,
    branch_code text,
    stitch_merchant_id text,
    updated_by_user_id uuid NOT NULL
        REFERENCES funeral_spaces.app_user(user_id) ON DELETE RESTRICT,
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT society_payment_account_bank_name CHECK (
        length(trim(bank_name)) BETWEEN 1 AND 120
    ),
    CONSTRAINT society_payment_account_name CHECK (
        length(trim(account_name)) BETWEEN 1 AND 160
    ),
    CONSTRAINT society_payment_account_number CHECK (
        length(trim(account_number)) BETWEEN 4 AND 34
    ),
    CONSTRAINT society_payment_account_branch_code CHECK (
        branch_code IS NULL OR length(trim(branch_code)) BETWEEN 3 AND 12
    ),
    CONSTRAINT society_payment_account_stitch_merchant_id CHECK (
        stitch_merchant_id IS NULL
        OR length(trim(stitch_merchant_id)) BETWEEN 1 AND 160
    )
);

CREATE TABLE funeral_spaces.society_payment_account_audit (
    payment_account_audit_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    society_id uuid NOT NULL
        REFERENCES funeral_spaces.society(society_id) ON DELETE RESTRICT,
    changed_by_user_id uuid NOT NULL
        REFERENCES funeral_spaces.app_user(user_id) ON DELETE RESTRICT,
    changed_fields text[] NOT NULL,
    changed_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT society_payment_account_audit_fields CHECK (
        cardinality(changed_fields) > 0
        AND changed_fields <@ ARRAY['bank_name', 'account_name', 'account_number', 'branch_code']::text[]
    )
);

CREATE TABLE funeral_spaces.society_payment_proof (
    payment_proof_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    society_id uuid NOT NULL,
    member_id uuid NOT NULL,
    contribution_id uuid NOT NULL,
    amount numeric(12, 2) NOT NULL CHECK (amount > 0),
    image_data bytea NOT NULL,
    image_mime_type text NOT NULL CHECK (
        image_mime_type IN ('image/jpeg', 'image/png', 'image/webp')
    ),
    status funeral_spaces.society_payment_proof_status NOT NULL DEFAULT 'pending_review',
    submitted_at timestamptz NOT NULL DEFAULT now(),
    decided_at timestamptz,
    decided_by_user_id uuid REFERENCES funeral_spaces.app_user(user_id) ON DELETE SET NULL,
    decision_note text,
    FOREIGN KEY (contribution_id, society_id, member_id)
        REFERENCES funeral_spaces.society_contribution(contribution_id, society_id, member_id)
        ON DELETE RESTRICT,
    CONSTRAINT society_payment_proof_image_size CHECK (
        octet_length(image_data) BETWEEN 1 AND 5242880
    ),
    CONSTRAINT society_payment_proof_decision CHECK (
        (status = 'pending_review'
            AND decided_at IS NULL
            AND decided_by_user_id IS NULL)
        OR (status IN ('approved', 'rejected')
            AND decided_at IS NOT NULL
            AND decided_by_user_id IS NOT NULL)
    ),
    CONSTRAINT society_payment_proof_decision_note CHECK (
        decision_note IS NULL OR length(decision_note) <= 500
    )
);

CREATE UNIQUE INDEX society_one_pending_payment_proof_per_contribution
    ON funeral_spaces.society_payment_proof(contribution_id)
    WHERE status = 'pending_review';

CREATE INDEX society_payment_proofs_pending_by_society
    ON funeral_spaces.society_payment_proof(society_id, submitted_at)
    WHERE status = 'pending_review';

CREATE TABLE funeral_spaces.society_payment_attempt (
    payment_attempt_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    society_id uuid NOT NULL,
    member_id uuid NOT NULL,
    contribution_id uuid NOT NULL,
    provider text NOT NULL DEFAULT 'stitch' CHECK (provider = 'stitch'),
    external_reference uuid NOT NULL UNIQUE,
    provider_request_id text UNIQUE,
    amount numeric(12, 2) NOT NULL CHECK (amount > 0),
    status funeral_spaces.society_payment_status NOT NULL DEFAULT 'initiating',
    provider_status text,
    payment_url text,
    started_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY (contribution_id, society_id, member_id)
        REFERENCES funeral_spaces.society_contribution(contribution_id, society_id, member_id)
        ON DELETE RESTRICT
);

CREATE UNIQUE INDEX society_one_active_payment_attempt_per_contribution
    ON funeral_spaces.society_payment_attempt(contribution_id)
    WHERE status IN ('initiating', 'pending');

CREATE INDEX society_payment_attempts_by_member
    ON funeral_spaces.society_payment_attempt(member_id, started_at DESC);

CREATE TABLE funeral_spaces.society_payment_webhook_event (
    provider_event_id text PRIMARY KEY,
    payment_attempt_id uuid NOT NULL
        REFERENCES funeral_spaces.society_payment_attempt(payment_attempt_id) ON DELETE RESTRICT,
    event_type text NOT NULL,
    confirmation_status text NOT NULL,
    received_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO funeral_spaces.schema_migration (version, description)
VALUES (
    '017_society_payments',
    'Society receiving accounts, pending proof review, and Stitch payment attempts'
);

COMMIT;
