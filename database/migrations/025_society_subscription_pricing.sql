BEGIN;

ALTER TABLE funeral_spaces.society_platform_subscription
    DROP CONSTRAINT society_platform_subscription_price;

INSERT INTO funeral_spaces.schema_migration (version, description)
VALUES (
    '025_society_subscription_pricing',
    'Allow verified Society subscription prices to follow configured Paystack plans'
);

COMMIT;
