BEGIN;

ALTER TABLE funeral_spaces.society
    ADD COLUMN contribution_due_day smallint,
    ADD COLUMN activated_at timestamptz;

UPDATE funeral_spaces.society society
   SET contribution_due_day = coalesce(
       (
           SELECT contribution_days.due_day
             FROM (
                 SELECT extract(day FROM contribution.due_date)::smallint AS due_day,
                        count(*) AS occurrence_count
                   FROM funeral_spaces.society_contribution contribution
                  WHERE contribution.society_id = society.society_id
                  GROUP BY extract(day FROM contribution.due_date)::smallint
                  ORDER BY count(*) DESC, due_day
                  LIMIT 1
             ) contribution_days
       ),
       25
   ),
       activated_at = CASE
           WHEN society.status = 'active' THEN now()
           ELSE NULL
       END;

ALTER TABLE funeral_spaces.society
    ALTER COLUMN contribution_due_day SET NOT NULL,
    ADD CONSTRAINT society_contribution_due_day_range
        CHECK (contribution_due_day BETWEEN 1 AND 31);

CREATE TYPE funeral_spaces.society_platform_subscription_status AS ENUM (
    'pending_payment',
    'active',
    'past_due',
    'cancelled'
);

CREATE TYPE funeral_spaces.society_platform_subscription_interval AS ENUM (
    'monthly',
    'annually'
);

CREATE TYPE funeral_spaces.society_platform_subscription_checkout_status AS ENUM (
    'initializing',
    'pending',
    'succeeded',
    'failed'
);

CREATE TABLE funeral_spaces.society_platform_subscription (
    society_id uuid PRIMARY KEY
        REFERENCES funeral_spaces.society(society_id) ON DELETE RESTRICT,
    billing_interval funeral_spaces.society_platform_subscription_interval NOT NULL,
    amount_minor integer NOT NULL CHECK (amount_minor > 0),
    currency_code char(3) NOT NULL DEFAULT 'ZAR'
        CHECK (currency_code = 'ZAR'),
    provider_plan_code text NOT NULL,
    status funeral_spaces.society_platform_subscription_status NOT NULL
        DEFAULT 'pending_payment',
    provider_subscription_code text UNIQUE,
    provider_customer_code text,
    initial_payment_received_at timestamptz,
    last_paid_at timestamptz,
    next_payment_date date,
    will_not_renew boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT society_platform_subscription_price CHECK (
        (billing_interval = 'monthly' AND amount_minor = 10000)
        OR (billing_interval = 'annually' AND amount_minor = 120000)
    ),
    CONSTRAINT society_platform_subscription_plan_code CHECK (
        length(trim(provider_plan_code)) BETWEEN 1 AND 80
    )
);

CREATE TABLE funeral_spaces.society_platform_subscription_checkout (
    checkout_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    society_id uuid NOT NULL
        REFERENCES funeral_spaces.society_platform_subscription(society_id)
        ON DELETE RESTRICT,
    provider_reference text NOT NULL UNIQUE,
    amount_minor integer NOT NULL CHECK (amount_minor > 0),
    currency_code char(3) NOT NULL DEFAULT 'ZAR'
        CHECK (currency_code = 'ZAR'),
    status funeral_spaces.society_platform_subscription_checkout_status NOT NULL
        DEFAULT 'initializing',
    authorization_url text,
    provider_transaction_id text UNIQUE,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    paid_at timestamptz,
    CONSTRAINT society_platform_subscription_checkout_url CHECK (
        authorization_url IS NULL OR authorization_url ~ '^https://'
    )
);

CREATE UNIQUE INDEX society_one_open_platform_subscription_checkout
    ON funeral_spaces.society_platform_subscription_checkout(society_id)
    WHERE status IN ('initializing', 'pending');

CREATE TABLE funeral_spaces.society_platform_subscription_payment (
    payment_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    society_id uuid NOT NULL
        REFERENCES funeral_spaces.society_platform_subscription(society_id)
        ON DELETE RESTRICT,
    provider_transaction_id text NOT NULL UNIQUE,
    provider_reference text NOT NULL,
    amount_minor integer NOT NULL CHECK (amount_minor > 0),
    currency_code char(3) NOT NULL CHECK (currency_code = 'ZAR'),
    paid_at timestamptz NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX society_platform_subscription_payments_by_society
    ON funeral_spaces.society_platform_subscription_payment(society_id, paid_at DESC);

CREATE TABLE funeral_spaces.society_platform_subscription_webhook_event (
    event_hash char(64) PRIMARY KEY,
    event_type text NOT NULL,
    provider_reference text,
    provider_transaction_id text,
    provider_subscription_code text,
    provider_customer_code text,
    provider_plan_code text,
    customer_email text,
    received_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT society_platform_subscription_event_hash CHECK (
        event_hash ~ '^[0-9a-f]{64}$'
    )
);

CREATE INDEX society_platform_subscription_webhook_customer
    ON funeral_spaces.society_platform_subscription_webhook_event(
        provider_customer_code,
        provider_plan_code
    )
    WHERE provider_customer_code IS NOT NULL
      AND provider_plan_code IS NOT NULL;

INSERT INTO funeral_spaces.schema_migration (version, description)
VALUES (
    '020_society_due_day_and_subscriptions',
    'Add recurring contribution due days, contribution activation dates, and Paystack Society subscriptions'
);

COMMIT;
