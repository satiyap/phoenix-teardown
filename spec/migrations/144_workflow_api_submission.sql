-- Platform-owned workflows use their immutable workflow descriptor, not an invented legacy agent.
ALTER TABLE runs ALTER COLUMN agent_id DROP NOT NULL;
ALTER TABLE runs ALTER COLUMN pinned_definition_digest DROP NOT NULL;
ALTER TABLE runs ALTER COLUMN pinned_adapter_identity DROP NOT NULL;
ALTER TABLE runs ALTER COLUMN pinned_adapter_digest DROP NOT NULL;
ALTER TABLE runs ALTER COLUMN pinned_payload_schema DROP NOT NULL;
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conname='runs_owner_pin_shape' AND conrelid='runs'::regclass) THEN
  ALTER TABLE runs ADD CONSTRAINT runs_owner_pin_shape CHECK (
   num_nulls(agent_id,pinned_definition_digest,pinned_adapter_identity,pinned_adapter_digest,pinned_payload_schema)=0
   OR (execution_owner='temporal' AND num_nulls(agent_id,pinned_definition_digest,pinned_adapter_identity,pinned_adapter_digest,pinned_payload_schema)=5)
  );
 END IF;
END $$;
CREATE OR REPLACE FUNCTION refuse_workflow_legacy_pin_change() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF OLD.execution_owner='temporal' AND ROW(NEW.agent_id,NEW.pinned_definition_digest,NEW.pinned_adapter_identity,NEW.pinned_adapter_digest,NEW.pinned_payload_schema)
 IS DISTINCT FROM ROW(OLD.agent_id,OLD.pinned_definition_digest,OLD.pinned_adapter_identity,OLD.pinned_adapter_digest,OLD.pinned_payload_schema) THEN
  RAISE EXCEPTION 'workflow legacy metadata cannot be rebound' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS workflow_legacy_pin_immutable ON runs;
CREATE TRIGGER workflow_legacy_pin_immutable BEFORE UPDATE ON runs FOR EACH ROW EXECUTE FUNCTION refuse_workflow_legacy_pin_change();

DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conname='runs_workflow_submitter_key' AND conrelid='runs'::regclass) THEN
  ALTER TABLE runs ADD CONSTRAINT runs_workflow_submitter_key UNIQUE(tenant_id,run_id,created_by);
 END IF;
END $$;

-- Admission replay cannot expire into another model execution or expose a different actor's run.
CREATE TABLE IF NOT EXISTS workflow_submissions (
 tenant_id BIGINT NOT NULL,
 principal_id TEXT NOT NULL,
 idempotency_key TEXT NOT NULL CHECK(length(idempotency_key) BETWEEN 1 AND 200),
 request_digest TEXT NOT NULL CHECK(request_digest ~ '^[0-9a-f]{64}$'),
 run_id TEXT NOT NULL,
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,principal_id,idempotency_key),
 UNIQUE(tenant_id,run_id),
 FOREIGN KEY(tenant_id,principal_id) REFERENCES principals(tenant_id,principal_id),
 FOREIGN KEY(tenant_id,run_id) REFERENCES workflow_executions(tenant_id,run_id),
 FOREIGN KEY(tenant_id,run_id,principal_id) REFERENCES runs(tenant_id,run_id,created_by)
);
CREATE OR REPLACE FUNCTION refuse_workflow_submission_update() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 RAISE EXCEPTION 'workflow submission identity is immutable' USING ERRCODE='23514';
END $$;
DROP TRIGGER IF EXISTS workflow_submission_immutable ON workflow_submissions;
CREATE TRIGGER workflow_submission_immutable BEFORE UPDATE ON workflow_submissions FOR EACH ROW EXECUTE FUNCTION refuse_workflow_submission_update();
GRANT SELECT,INSERT ON workflow_submissions TO app_role;
