CREATE TABLE IF NOT EXISTS analytics_reports (
 tenant_id BIGINT NOT NULL,
 report_id TEXT NOT NULL CHECK(report_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'),
 team_id TEXT NOT NULL,
 metric_id TEXT NOT NULL,
 owner_id TEXT NOT NULL,
 owner_realm_id TEXT NOT NULL REFERENCES ory_realms(realm_id),
 owner_display_name TEXT NOT NULL,
 latest_version BIGINT NOT NULL CHECK(latest_version BETWEEN 1 AND 9007199254740991),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,report_id),
 FOREIGN KEY(tenant_id,team_id) REFERENCES teams(tenant_id,team_id),
 FOREIGN KEY(tenant_id,metric_id) REFERENCES metric_catalogue(tenant_id,metric_id),
 FOREIGN KEY(tenant_id,owner_id) REFERENCES principals(tenant_id,principal_id)
);
CREATE TABLE IF NOT EXISTS analytics_report_versions (
 tenant_id BIGINT NOT NULL,
 report_id TEXT NOT NULL,
 version BIGINT NOT NULL CHECK(version BETWEEN 1 AND 9007199254740991),
 run_id TEXT NOT NULL,
 artifact_id TEXT NOT NULL,
 artifact_hash TEXT NOT NULL CHECK(artifact_hash ~ '^[0-9a-f]{64}$'),
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 record JSONB NOT NULL CHECK((jsonb_typeof(record)='object' AND record->>'record_version'='analytics-report/v1' AND record->>'signature_state'='unsigned') IS TRUE),
 PRIMARY KEY(tenant_id,report_id,version),
 FOREIGN KEY(tenant_id,report_id) REFERENCES analytics_reports(tenant_id,report_id),
 FOREIGN KEY(tenant_id,run_id,artifact_id) REFERENCES workflow_artifacts(tenant_id,run_id,artifact_id)
);
CREATE TABLE IF NOT EXISTS analytics_report_requests (
 tenant_id BIGINT NOT NULL,
 realm_id TEXT NOT NULL REFERENCES ory_realms(realm_id),
 principal_id TEXT NOT NULL,
 idempotency_key TEXT NOT NULL CHECK(length(btrim(idempotency_key)) BETWEEN 1 AND 200),
 request_digest TEXT NOT NULL CHECK(request_digest ~ '^[0-9a-f]{64}$'),
 report_id TEXT NOT NULL,
 report_version BIGINT NOT NULL,
 PRIMARY KEY(tenant_id,realm_id,principal_id,idempotency_key),
 FOREIGN KEY(tenant_id,principal_id) REFERENCES principals(tenant_id,principal_id),
 FOREIGN KEY(tenant_id,report_id,report_version) REFERENCES analytics_report_versions(tenant_id,report_id,version)
);
CREATE OR REPLACE FUNCTION require_analytical_report_version() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE prior BIGINT; head analytics_reports%ROWTYPE;
BEGIN
 PERFORM tenant_id FROM tenants WHERE tenant_id=NEW.tenant_id FOR NO KEY UPDATE;
 SELECT * INTO STRICT head FROM analytics_reports WHERE tenant_id=NEW.tenant_id AND report_id=NEW.report_id;
 SELECT COALESCE(max(version),0) INTO prior FROM analytics_report_versions WHERE tenant_id=NEW.tenant_id AND report_id=NEW.report_id;
 IF NEW.version<>prior+1 OR head.latest_version<>NEW.version THEN
  RAISE EXCEPTION 'report versions must be sequential' USING ERRCODE='23514';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM workflow_executions w JOIN runs r USING(tenant_id,run_id)
 JOIN workflow_artifacts a ON a.tenant_id=w.tenant_id AND a.run_id=w.run_id AND a.artifact_id=w.final_artifact_id
 WHERE w.tenant_id=NEW.tenant_id AND w.run_id=NEW.run_id AND w.descriptor->>'workflow_type'='analytics-query/v2'
 AND r.state='succeeded' AND r.team_id=head.team_id AND a.artifact_id=NEW.artifact_id AND a.sha256=NEW.artifact_hash) THEN
  RAISE EXCEPTION 'report must bind its exact published answer' USING ERRCODE='23514';
 END IF;
 IF (NEW.record->>'tenant_id')::BIGINT IS DISTINCT FROM NEW.tenant_id OR NEW.record->>'report_id' IS DISTINCT FROM NEW.report_id
 OR (NEW.record->>'version')::BIGINT IS DISTINCT FROM NEW.version OR NEW.record->>'team_id' IS DISTINCT FROM head.team_id
 OR NEW.record->>'metric_id' IS DISTINCT FROM head.metric_id OR NEW.record->>'digest' IS DISTINCT FROM NEW.digest
 OR NEW.record->'owner'->>'principal_id' IS DISTINCT FROM head.owner_id OR NEW.record->'owner'->>'realm_id' IS DISTINCT FROM head.owner_realm_id
 OR NEW.record->'owner'->>'display_name' IS DISTINCT FROM head.owner_display_name
 OR NEW.record->'evidence'->'publication'->>'run_id' IS DISTINCT FROM NEW.run_id
 OR NEW.record->'evidence'->'publication'->>'artifact_id' IS DISTINCT FROM NEW.artifact_id
 OR NEW.record->'evidence'->'publication'->>'sha256' IS DISTINCT FROM NEW.artifact_hash THEN
  RAISE EXCEPTION 'report record must match its indexed identity' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS analytical_report_version ON analytics_report_versions;
CREATE TRIGGER analytical_report_version BEFORE INSERT ON analytics_report_versions FOR EACH ROW EXECUTE FUNCTION require_analytical_report_version();
CREATE OR REPLACE FUNCTION require_analytical_report_head() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE latest BIGINT; actual BIGINT;
BEGIN
 SELECT latest_version INTO latest FROM analytics_reports WHERE tenant_id=NEW.tenant_id AND report_id=NEW.report_id;
 SELECT max(version) INTO actual FROM analytics_report_versions WHERE tenant_id=NEW.tenant_id AND report_id=NEW.report_id;
 IF latest IS DISTINCT FROM actual THEN
  RAISE EXCEPTION 'report head must point to its latest version' USING ERRCODE='23514';
 END IF;
 RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS analytical_report_head ON analytics_reports;
CREATE CONSTRAINT TRIGGER analytical_report_head AFTER INSERT OR UPDATE ON analytics_reports DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_analytical_report_head();
CREATE OR REPLACE FUNCTION preserve_analytical_report_identity() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION 'report identity is immutable' USING ERRCODE='23514'; END IF;
 IF NEW.latest_version<>OLD.latest_version+1 OR (to_jsonb(NEW)-'latest_version') IS DISTINCT FROM (to_jsonb(OLD)-'latest_version') THEN
  RAISE EXCEPTION 'only the report version may advance' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS analytical_report_identity ON analytics_reports;
CREATE TRIGGER analytical_report_identity BEFORE UPDATE OR DELETE ON analytics_reports FOR EACH ROW EXECUTE FUNCTION preserve_analytical_report_identity();
CREATE OR REPLACE FUNCTION refuse_analytical_report_rewrite() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN RAISE EXCEPTION 'report version and request history is immutable' USING ERRCODE='23514'; END $$;
DO $$ DECLARE name TEXT; BEGIN
 FOREACH name IN ARRAY ARRAY['analytics_report_versions','analytics_report_requests'] LOOP
  EXECUTE format('DROP TRIGGER IF EXISTS analytical_report_immutable ON %I',name);
  EXECUTE format('CREATE TRIGGER analytical_report_immutable BEFORE UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION refuse_analytical_report_rewrite()',name);
 END LOOP;
END $$;
GRANT SELECT,INSERT ON analytics_reports,analytics_report_versions,analytics_report_requests TO app_role;
GRANT UPDATE(latest_version) ON analytics_reports TO app_role;
