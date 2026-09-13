CREATE TABLE IF NOT EXISTS analytics_personal_preferences (
 tenant_id BIGINT NOT NULL,
 principal_id TEXT NOT NULL,
 version BIGINT NOT NULL CHECK(version BETWEEN 1 AND 9007199254740991),
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 body JSONB NOT NULL CHECK(jsonb_typeof(body)='object' AND octet_length(body::text)<=1024
   AND body ?& ARRAY['version','view','palette','default_team_id'] AND body - ARRAY['version','view','palette','default_team_id'] = '{}'::jsonb
   AND (body->>'version') IS NOT DISTINCT FROM 'analytics-personal-preferences/v1'
   AND body->>'view' IS NOT NULL AND body->>'palette' IS NOT NULL
   AND (body->'default_team_id'='null'::jsonb OR (jsonb_typeof(body->'default_team_id')='string' AND body->>'default_team_id' ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'))
   AND body->>'view' IN ('chart','table') AND body->>'palette' IN ('default','high_contrast')),
 default_team_id TEXT GENERATED ALWAYS AS (body->>'default_team_id') STORED,
 created_realm_id TEXT NOT NULL CHECK(created_realm_id<>''),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,principal_id,version),
 UNIQUE(tenant_id,principal_id,version,digest),
 FOREIGN KEY(tenant_id,principal_id) REFERENCES principals(tenant_id,principal_id),
 FOREIGN KEY(tenant_id,default_team_id) REFERENCES teams(tenant_id,team_id)
);
CREATE OR REPLACE FUNCTION refuse_analytics_personal_preferences_change() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN RAISE EXCEPTION 'personal analytics preference versions are immutable' USING ERRCODE='23514'; END $$;
DROP TRIGGER IF EXISTS analytics_personal_preferences_immutable ON analytics_personal_preferences;
CREATE TRIGGER analytics_personal_preferences_immutable BEFORE UPDATE OR DELETE ON analytics_personal_preferences
 FOR EACH ROW EXECUTE FUNCTION refuse_analytics_personal_preferences_change();
GRANT SELECT,INSERT ON analytics_personal_preferences TO app_role;

CREATE TABLE IF NOT EXISTS analytics_display_receipts (
 tenant_id BIGINT NOT NULL,
 run_id TEXT NOT NULL,
 principal_id TEXT NOT NULL,
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 view TEXT NOT NULL CHECK(view IN ('chart','table')),
 palette TEXT NOT NULL CHECK(palette IN ('default','high_contrast')),
 source TEXT NOT NULL CHECK(source IN ('platform','team','personal')),
 preference_version BIGINT,
 preference_digest TEXT,
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,run_id,principal_id,digest),
 FOREIGN KEY(tenant_id,run_id) REFERENCES runs(tenant_id,run_id),
 FOREIGN KEY(tenant_id,principal_id) REFERENCES principals(tenant_id,principal_id),
 FOREIGN KEY(tenant_id,principal_id,preference_version,preference_digest) REFERENCES analytics_personal_preferences(tenant_id,principal_id,version,digest),
 CHECK((source IN ('platform','team') AND preference_version IS NULL AND preference_digest IS NULL)
    OR (source='personal' AND preference_version IS NOT NULL AND preference_digest IS NOT NULL))
);
DROP TRIGGER IF EXISTS analytics_display_receipt_immutable ON analytics_display_receipts;
CREATE TRIGGER analytics_display_receipt_immutable BEFORE UPDATE OR DELETE ON analytics_display_receipts
 FOR EACH ROW EXECUTE FUNCTION refuse_analytics_personal_preferences_change();
GRANT SELECT,INSERT ON analytics_display_receipts TO app_role;
