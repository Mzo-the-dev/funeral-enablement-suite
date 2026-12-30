BEGIN;

ALTER TABLE funeral_spaces.society_payment_attempt
    DROP CONSTRAINT society_payment_attempt_provider_check,
    ADD CONSTRAINT society_payment_attempt_provider_check
        CHECK (provider IN ('stitch', 'paystack')),
    ADD COLUMN provider_environment text,
    ADD CONSTRAINT society_payment_attempt_provider_environment CHECK (
        (provider = 'paystack'
            AND provider_environment IS NOT NULL
            AND provider_environment IN ('test', 'live'))
        OR (provider = 'stitch' AND provider_environment IS NULL)
    );

CREATE TABLE funeral_spaces.society_paystack_subaccount (
    society_id uuid NOT NULL
        REFERENCES funeral_spaces.society(society_id) ON DELETE RESTRICT,
    provider_environment text NOT NULL
        CHECK (provider_environment IN ('test', 'live')),
    provider_subaccount_code text UNIQUE,
    status text NOT NULL
        CHECK (status IN ('provisioning', 'active', 'pending', 'failed', 'inactive')),
    updated_by_user_id uuid NOT NULL
        REFERENCES funeral_spaces.app_user(user_id) ON DELETE RESTRICT,
    provisioned_at timestamptz,
    updated_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (society_id, provider_environment),
    CONSTRAINT society_paystack_subaccount_code_matches_status CHECK (
        (status IN ('active', 'pending', 'inactive')
            AND provider_subaccount_code IS NOT NULL)
        OR (status IN ('provisioning', 'failed') AND provider_subaccount_code IS NULL)
    )
);

CREATE TABLE funeral_spaces.society_paystack_subaccount_audit (
    society_paystack_subaccount_audit_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    society_id uuid NOT NULL,
    provider_environment text NOT NULL
        CHECK (provider_environment IN ('test', 'live')),
    actor_user_id uuid NOT NULL
        REFERENCES funeral_spaces.app_user(user_id) ON DELETE RESTRICT,
    action text NOT NULL
        CHECK (action IN (
            'provision_started',
            'provision_failed',
            'provisioned',
            'bank_details_changed'
        )),
    outcome text NOT NULL
        CHECK (outcome IN (
            'provisioning',
            'failed',
            'active',
            'pending',
            'inactive'
        )),
    provider_subaccount_code text,
    occurred_at timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY (society_id, provider_environment)
        REFERENCES funeral_spaces.society_paystack_subaccount(society_id, provider_environment)
        ON DELETE RESTRICT
);

INSERT INTO funeral_spaces.schema_migration (version, description)
VALUES (
    '026_paystack_society_contributions',
    'Paystack subaccounts and one-time Society contribution payments'
);

COMMIT;
