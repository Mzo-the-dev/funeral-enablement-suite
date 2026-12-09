BEGIN;

CREATE TABLE funeral_spaces.society_registered_details (
    society_id uuid PRIMARY KEY
        REFERENCES funeral_spaces.society(society_id) ON DELETE RESTRICT,
    registration_number text,
    contact_person_name text,
    contact_email text,
    contact_phone text,
    physical_address_line_1 text,
    physical_address_line_2 text,
    physical_locality text,
    physical_province text,
    physical_postal_code text,
    physical_country_code char(2) NOT NULL DEFAULT 'ZA',
    postal_address_same_as_physical boolean NOT NULL DEFAULT false,
    postal_address_line_1 text,
    postal_address_line_2 text,
    postal_locality text,
    postal_province text,
    postal_postal_code text,
    postal_country_code char(2) NOT NULL DEFAULT 'ZA',
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT society_registration_number_length CHECK (
        registration_number IS NULL
        OR length(trim(registration_number)) BETWEEN 1 AND 80
    ),
    CONSTRAINT society_contact_person_length CHECK (
        contact_person_name IS NULL
        OR length(trim(contact_person_name)) BETWEEN 1 AND 160
    ),
    CONSTRAINT society_contact_email_length CHECK (
        contact_email IS NULL
        OR length(trim(contact_email)) BETWEEN 3 AND 254
    ),
    CONSTRAINT society_contact_phone_length CHECK (
        contact_phone IS NULL
        OR length(trim(contact_phone)) BETWEEN 7 AND 32
    ),
    CONSTRAINT society_physical_address_length CHECK (
        (physical_address_line_1 IS NULL OR length(trim(physical_address_line_1)) BETWEEN 1 AND 200)
        AND (physical_address_line_2 IS NULL OR length(trim(physical_address_line_2)) BETWEEN 1 AND 200)
        AND (physical_locality IS NULL OR length(trim(physical_locality)) BETWEEN 1 AND 120)
        AND (physical_province IS NULL OR length(trim(physical_province)) BETWEEN 1 AND 120)
        AND (physical_postal_code IS NULL OR length(trim(physical_postal_code)) BETWEEN 1 AND 16)
    ),
    CONSTRAINT society_postal_address_length CHECK (
        (postal_address_line_1 IS NULL OR length(trim(postal_address_line_1)) BETWEEN 1 AND 200)
        AND (postal_address_line_2 IS NULL OR length(trim(postal_address_line_2)) BETWEEN 1 AND 200)
        AND (postal_locality IS NULL OR length(trim(postal_locality)) BETWEEN 1 AND 120)
        AND (postal_province IS NULL OR length(trim(postal_province)) BETWEEN 1 AND 120)
        AND (postal_postal_code IS NULL OR length(trim(postal_postal_code)) BETWEEN 1 AND 16)
    ),
    CONSTRAINT society_postal_address_copy_consistency CHECK (
        NOT postal_address_same_as_physical
        OR (
            postal_address_line_1 IS NULL
            AND postal_address_line_2 IS NULL
            AND postal_locality IS NULL
            AND postal_province IS NULL
            AND postal_postal_code IS NULL
        )
    ),
    CONSTRAINT society_address_country_codes CHECK (
        physical_country_code ~ '^[A-Z]{2}$'
        AND postal_country_code ~ '^[A-Z]{2}$'
    )
);

CREATE TABLE funeral_spaces.society_onboarding_audit (
    society_onboarding_audit_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    society_id uuid NOT NULL
        REFERENCES funeral_spaces.society(society_id) ON DELETE RESTRICT,
    actor_user_id uuid NOT NULL
        REFERENCES funeral_spaces.app_user(user_id) ON DELETE RESTRICT,
    action text NOT NULL CHECK (action IN ('society_created', 'society_activated')),
    reason text NOT NULL CHECK (length(trim(reason)) BETWEEN 10 AND 500),
    before_data jsonb NOT NULL DEFAULT '{}'::jsonb,
    after_data jsonb NOT NULL DEFAULT '{}'::jsonb,
    occurred_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX society_onboarding_audit_by_society
    ON funeral_spaces.society_onboarding_audit(society_id, occurred_at DESC);

INSERT INTO funeral_spaces.schema_migration (version, description)
VALUES (
    '018_platform_admin_society_onboarding',
    'Add registered Society details and audited operator onboarding'
);

COMMIT;
