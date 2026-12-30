BEGIN;

ALTER TABLE funeral_spaces.society_member
  ALTER COLUMN member_number DROP NOT NULL;

ALTER TABLE funeral_spaces.society_onboarding_audit
  DROP CONSTRAINT society_onboarding_audit_action_check;

ALTER TABLE funeral_spaces.society_onboarding_audit
  ADD CONSTRAINT society_onboarding_audit_action_check
  CHECK (action IN (
    'society_created',
    'society_activated',
    'member_number_assigned'
  ));

INSERT INTO funeral_spaces.schema_migration (version, description)
VALUES (
  '019_optional_onboarding_member_numbers',
  'Allow optional initial member numbers and audit their assignment'
);

COMMIT;
