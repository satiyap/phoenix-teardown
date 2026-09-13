CREATE TABLE IF NOT EXISTS analytics_team_defaults (
 tenant_id BIGINT NOT NULL,
 team_id TEXT NOT NULL,
 version BIGINT NOT NULL CHECK(version BETWEEN 1 AND 9007199254740991),
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 body JSONB NOT NULL CHECK(jsonb_typeof(body)='object' AND octet_length(body::text)<=2048
  AND body ?& ARRAY['version','default_metric_id','default_breakdown','timezone','view','palette']
  AND body - ARRAY['version','default_metric_id','default_breakdown','timezone','view','palette']='{}'::jsonb
  AND CASE WHEN jsonb_typeof(body->'default_breakdown')='array' THEN jsonb_array_length(body->'default_breakdown')<=2 ELSE false END
  AND (body->>'version') IS NOT DISTINCT FROM 'analytics-team-defaults/v1'
  AND jsonb_typeof(body->'timezone')='string' AND length(body->>'timezone') BETWEEN 1 AND 200
  AND body->>'view' IS NOT NULL AND body->>'view' IN ('chart','table')
  AND body->>'palette' IS NOT NULL AND body->>'palette' IN ('default','high_contrast')
  AND (body->'default_metric_id'='null'::jsonb OR (jsonb_typeof(body->'default_metric_id')='string' AND body->>'default_metric_id' ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'))),
 default_metric_id TEXT GENERATED ALWAYS AS (body->>'default_metric_id') STORED,
 created_by TEXT NOT NULL,
 created_realm_id TEXT NOT NULL CHECK(created_realm_id<>''),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 reason TEXT NOT NULL CHECK(length(trim(reason)) BETWEEN 1 AND 2000),
 PRIMARY KEY(tenant_id,team_id,version),
 UNIQUE(tenant_id,team_id,version,digest),
 FOREIGN KEY(tenant_id,team_id) REFERENCES teams(tenant_id,team_id),
 FOREIGN KEY(tenant_id,default_metric_id) REFERENCES metric_catalogue(tenant_id,metric_id),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id)
);
DROP TRIGGER IF EXISTS analytics_team_defaults_immutable ON analytics_team_defaults;
CREATE TRIGGER analytics_team_defaults_immutable BEFORE UPDATE OR DELETE ON analytics_team_defaults
 FOR EACH ROW EXECUTE FUNCTION refuse_analytics_personal_preferences_change();
GRANT SELECT,INSERT ON analytics_team_defaults TO app_role;

ALTER TABLE analytics_display_receipts ADD COLUMN IF NOT EXISTS team_id TEXT;
ALTER TABLE analytics_display_receipts ADD COLUMN IF NOT EXISTS team_defaults_version BIGINT;
ALTER TABLE analytics_display_receipts ADD COLUMN IF NOT EXISTS team_defaults_digest TEXT;
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conname='analytics_display_team_defaults_ref' AND conrelid='analytics_display_receipts'::regclass) THEN
  ALTER TABLE analytics_display_receipts ADD CONSTRAINT analytics_display_team_defaults_ref
   FOREIGN KEY(tenant_id,team_id,team_defaults_version,team_defaults_digest) REFERENCES analytics_team_defaults(tenant_id,team_id,version,digest);
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conname='analytics_display_team_defaults_shape' AND conrelid='analytics_display_receipts'::regclass) THEN
  ALTER TABLE analytics_display_receipts ADD CONSTRAINT analytics_display_team_defaults_shape CHECK(
   (team_id IS NULL AND team_defaults_version IS NULL AND team_defaults_digest IS NULL AND source<>'team')
   OR (team_id IS NOT NULL AND team_defaults_version IS NOT NULL AND team_defaults_digest IS NOT NULL AND source<>'platform'));
 END IF;
END $$;
