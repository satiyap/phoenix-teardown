-- Identity remains in principals/Ory; these rows grant bounded workflow and source access.
CREATE TABLE IF NOT EXISTS workflow_service_grants (
 tenant_id BIGINT NOT NULL,
 grant_id TEXT NOT NULL,
 principal_id TEXT NOT NULL,
 team_id TEXT NOT NULL,
 expires_at TIMESTAMPTZ NOT NULL,
 revoked_at TIMESTAMPTZ,
 granted_by TEXT NOT NULL,
 PRIMARY KEY(tenant_id,grant_id),
 FOREIGN KEY(tenant_id,principal_id) REFERENCES principals(tenant_id,principal_id),
 FOREIGN KEY(tenant_id,team_id) REFERENCES teams(tenant_id,team_id),
 FOREIGN KEY(tenant_id,granted_by) REFERENCES principals(tenant_id,principal_id)
);
CREATE TABLE IF NOT EXISTS workflow_source_grants (
 tenant_id BIGINT NOT NULL,
 grant_id TEXT NOT NULL,
 team_id TEXT NOT NULL,
 principal_id TEXT,
 connection_id TEXT NOT NULL,
 connection_revision TEXT NOT NULL CHECK(connection_revision ~ '^[0-9a-f]{64}$'),
 tables JSONB NOT NULL CHECK(jsonb_typeof(tables)='array' AND jsonb_array_length(tables) BETWEEN 1 AND 30),
 expires_at TIMESTAMPTZ NOT NULL,
 revoked_at TIMESTAMPTZ,
 granted_by TEXT NOT NULL,
 PRIMARY KEY(tenant_id,grant_id),
 FOREIGN KEY(tenant_id,team_id) REFERENCES teams(tenant_id,team_id),
 FOREIGN KEY(tenant_id,principal_id) REFERENCES principals(tenant_id,principal_id),
 FOREIGN KEY(tenant_id,connection_id) REFERENCES connections(tenant_id,connection_id),
 FOREIGN KEY(tenant_id,granted_by) REFERENCES principals(tenant_id,principal_id)
);
CREATE OR REPLACE FUNCTION refuse_workflow_grant_rebinding() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF (to_jsonb(NEW)-'revoked_at') IS DISTINCT FROM (to_jsonb(OLD)-'revoked_at')
    OR (OLD.revoked_at IS NOT NULL AND NEW.revoked_at IS DISTINCT FROM OLD.revoked_at) THEN
  RAISE EXCEPTION 'workflow grant scope is immutable and revocation is permanent' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS workflow_service_grant_immutable ON workflow_service_grants;
CREATE TRIGGER workflow_service_grant_immutable BEFORE UPDATE ON workflow_service_grants FOR EACH ROW EXECUTE FUNCTION refuse_workflow_grant_rebinding();
DROP TRIGGER IF EXISTS workflow_source_grant_immutable ON workflow_source_grants;
CREATE TRIGGER workflow_source_grant_immutable BEFORE UPDATE ON workflow_source_grants FOR EACH ROW EXECUTE FUNCTION refuse_workflow_grant_rebinding();

ALTER TABLE workflow_executions ALTER COLUMN creator_realm_id DROP NOT NULL;
ALTER TABLE workflow_executions ADD COLUMN IF NOT EXISTS creator_service_grant_id TEXT;
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conname='workflow_execution_service_grant' AND conrelid='workflow_executions'::regclass) THEN
  ALTER TABLE workflow_executions ADD CONSTRAINT workflow_execution_service_grant FOREIGN KEY(tenant_id,creator_service_grant_id) REFERENCES workflow_service_grants(tenant_id,grant_id);
 END IF;
END $$;
ALTER TABLE workflow_executions DROP CONSTRAINT IF EXISTS workflow_execution_actor;
ALTER TABLE workflow_executions ADD CONSTRAINT workflow_execution_actor CHECK((creator_realm_id IS NULL)<>(creator_service_grant_id IS NULL));
CREATE OR REPLACE FUNCTION refuse_workflow_rebinding() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF (NEW.tenant_id,NEW.run_id,NEW.execution_owner,NEW.namespace,NEW.workflow_id,NEW.descriptor,
     NEW.request_digest,NEW.input_artifact_id,NEW.creator_realm_id,NEW.creator_service_grant_id,NEW.deadline)
    IS DISTINCT FROM
    (OLD.tenant_id,OLD.run_id,OLD.execution_owner,OLD.namespace,OLD.workflow_id,OLD.descriptor,
     OLD.request_digest,OLD.input_artifact_id,OLD.creator_realm_id,OLD.creator_service_grant_id,OLD.deadline) THEN
  RAISE EXCEPTION 'workflow intent is immutable' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;

CREATE TABLE IF NOT EXISTS workflow_source_capabilities (
 tenant_id BIGINT NOT NULL,
 run_id TEXT NOT NULL,
 capability_id TEXT NOT NULL,
 record JSONB NOT NULL CHECK(
  (record->>'kind') IS NOT DISTINCT FROM 'capability' AND
  (record->>'version') IS NOT DISTINCT FROM 'harness-capability/v1' AND
  (record->>'tenant_id') IS NOT DISTINCT FROM tenant_id::text AND
  (record->>'run_id') IS NOT DISTINCT FROM run_id AND
  (record->>'capability_id') IS NOT DISTINCT FROM capability_id),
 PRIMARY KEY(tenant_id,run_id,capability_id),
 FOREIGN KEY(tenant_id,run_id) REFERENCES workflow_executions(tenant_id,run_id),
 FOREIGN KEY(tenant_id,capability_id) REFERENCES workflow_source_grants(tenant_id,grant_id)
);
CREATE OR REPLACE FUNCTION refuse_workflow_source_capability_update() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 RAISE EXCEPTION 'workflow source capability is immutable' USING ERRCODE='23514';
END $$;
DROP TRIGGER IF EXISTS workflow_source_capability_immutable ON workflow_source_capabilities;
CREATE TRIGGER workflow_source_capability_immutable BEFORE UPDATE ON workflow_source_capabilities FOR EACH ROW EXECUTE FUNCTION refuse_workflow_source_capability_update();
GRANT SELECT,INSERT,UPDATE ON workflow_service_grants,workflow_source_grants TO app_role;
GRANT SELECT,INSERT ON workflow_source_capabilities TO app_role;

CREATE OR REPLACE FUNCTION require_temporal_intent() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NEW.execution_owner='temporal' AND (
   NOT EXISTS(SELECT 1 FROM workflow_executions WHERE tenant_id=NEW.tenant_id AND run_id=NEW.run_id)
   OR NOT EXISTS(SELECT 1 FROM workflow_outbox WHERE tenant_id=NEW.tenant_id AND run_id=NEW.run_id AND kind='start')
   OR EXISTS(SELECT 1 FROM workflow_executions w CROSS JOIN LATERAL jsonb_array_elements_text(w.descriptor->'capability_ids') selected(id)
     WHERE w.tenant_id=NEW.tenant_id AND w.run_id=NEW.run_id AND NOT EXISTS(
       SELECT 1 FROM workflow_source_capabilities c WHERE c.tenant_id=w.tenant_id AND c.run_id=w.run_id AND c.capability_id=selected.id))) THEN
  RAISE EXCEPTION 'Temporal run requires atomic workflow and capability intent' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
