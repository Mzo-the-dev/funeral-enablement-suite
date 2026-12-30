BEGIN;

ALTER TABLE funeral_spaces.society_onboarding_audit
    DROP CONSTRAINT society_onboarding_audit_action_check;

ALTER TABLE funeral_spaces.society_onboarding_audit
    ADD CONSTRAINT society_onboarding_audit_action_check
    CHECK (action IN (
        'society_created',
        'society_activated',
        'member_number_assigned',
        'contribution_due_day_assigned',
        'contact_email_updated',
        'society_auto_activated'
    ));

ALTER TABLE funeral_spaces.society_onboarding_audit
    ALTER COLUMN actor_user_id DROP NOT NULL;

INSERT INTO funeral_spaces.schema_migration (version, description)
VALUES (
    '024_automatic_society_activation',
    'Audit automatic Society activation after subscription and onboarding readiness'
);

COMMIT;
