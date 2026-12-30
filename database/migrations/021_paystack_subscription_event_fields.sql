BEGIN;

ALTER TABLE funeral_spaces.society_platform_subscription
    ADD COLUMN provider_subscription_created_at timestamptz;

ALTER TABLE funeral_spaces.society_platform_subscription_webhook_event
    ADD COLUMN provider_next_payment_date date;

INSERT INTO funeral_spaces.schema_migration (version, description)
VALUES (
    '021_paystack_subscription_event_fields',
    'Track Paystack subscription creation separately from the initial successful charge'
);

COMMIT;
