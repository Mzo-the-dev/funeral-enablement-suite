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
        'contact_email_updated'
    ));

INSERT INTO funeral_spaces.schema_migration (version, description)
VALUES (
    '023_audit_society_contact_email_updates',
    'Allow audited updates to the contact email of onboarding Societies'
);

COMMIT;
