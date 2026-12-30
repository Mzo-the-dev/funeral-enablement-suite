BEGIN;

ALTER TABLE funeral_spaces.society
    ADD COLUMN contribution_due_day_confirmed boolean NOT NULL DEFAULT false;

UPDATE funeral_spaces.society
   SET contribution_due_day_confirmed = true
 WHERE status = 'active';

ALTER TABLE funeral_spaces.society_onboarding_audit
    DROP CONSTRAINT society_onboarding_audit_action_check;

ALTER TABLE funeral_spaces.society_onboarding_audit
    ADD CONSTRAINT society_onboarding_audit_action_check
    CHECK (action IN (
        'society_created',
        'society_activated',
        'member_number_assigned',
        'contribution_due_day_assigned'
    ));

INSERT INTO funeral_spaces.schema_migration (version, description)
VALUES (
    '022_confirm_society_contribution_due_day',
    'Require confirmation and audit of the Society-agreed monthly contribution deadline'
);

COMMIT;
