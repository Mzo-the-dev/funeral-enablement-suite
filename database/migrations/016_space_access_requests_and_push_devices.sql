BEGIN;

ALTER TABLE funeral_spaces.registration_submission
    ADD COLUMN requested_space_id uuid
        REFERENCES funeral_spaces.space (space_id) ON DELETE SET NULL;

CREATE INDEX registration_submission_requested_space
    ON funeral_spaces.registration_submission (user_id, requested_space_id, completed_at DESC)
    WHERE requested_space_id IS NOT NULL;

UPDATE funeral_spaces.registration_question question
   SET is_required = false,
       prompt = 'Society name or invitation code (optional)'
  FROM funeral_spaces.registration_form_version form
  JOIN funeral_spaces.space_type type USING (space_type_id)
 WHERE question.form_version_id = form.form_version_id
   AND type.code = 'society'
   AND question.question_key = 'society_reference';

CREATE TABLE funeral_spaces.push_device (
    push_device_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES funeral_spaces.app_user (user_id) ON DELETE CASCADE,
    firebase_installation_id text NOT NULL UNIQUE,
    platform text NOT NULL CHECK (platform IN ('android', 'ios')),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    last_seen_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT push_device_installation_id_nonblank
        CHECK (length(trim(firebase_installation_id)) BETWEEN 1 AND 4096)
);

CREATE INDEX push_device_by_user
    ON funeral_spaces.push_device (user_id, last_seen_at DESC);

INSERT INTO funeral_spaces.schema_migration (version, description)
VALUES (
    '016_space_access_requests_and_push_devices',
    'Optional registration Space intent and registered push devices'
);

COMMIT;
