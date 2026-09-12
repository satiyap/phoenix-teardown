-- New runs choose one immutable execution owner; historical runs stay on their substrate.
ALTER TABLE runs ADD COLUMN IF NOT EXISTS execution_owner TEXT NOT NULL DEFAULT 'substrate'
    CHECK (execution_owner IN ('substrate','temporal'));
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='runs_execution_owner_key' AND conrelid='runs'::regclass) THEN
        ALTER TABLE runs ADD CONSTRAINT runs_execution_owner_key UNIQUE (tenant_id,run_id,execution_owner);
    END IF;
END $$;
CREATE OR REPLACE FUNCTION refuse_run_owner_change() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.execution_owner IS DISTINCT FROM OLD.execution_owner OR
       (OLD.execution_owner='temporal' AND (NEW.created_by,NEW.team_id) IS DISTINCT FROM (OLD.created_by,OLD.team_id)) THEN
        RAISE EXCEPTION 'execution owner is immutable; cutover requires an explicit migration' USING ERRCODE='23514';
    END IF;
    RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS run_owner_immutable ON runs;
CREATE TRIGGER run_owner_immutable BEFORE UPDATE OF execution_owner,created_by,team_id ON runs FOR EACH ROW EXECUTE FUNCTION refuse_run_owner_change();

CREATE TABLE IF NOT EXISTS workflow_artifacts (
    tenant_id BIGINT NOT NULL,
    run_id TEXT NOT NULL,
    artifact_id TEXT NOT NULL,
    sha256 TEXT NOT NULL CHECK (sha256 ~ '^[0-9a-f]{64}$'),
    size_bytes BIGINT NOT NULL CHECK (size_bytes > 0 AND size_bytes <= 5242880),
    media_type TEXT NOT NULL CHECK (media_type IN ('text/plain; charset=utf-8','application/json')),
    sealed_bytes BYTEA NOT NULL CHECK (octet_length(sealed_bytes) > 0 AND octet_length(sealed_bytes) <= 8388608),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (tenant_id,run_id,artifact_id),
    FOREIGN KEY (tenant_id,run_id) REFERENCES runs (tenant_id,run_id)
);
CREATE OR REPLACE FUNCTION refuse_workflow_artifact_update() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'workflow artifacts are immutable' USING ERRCODE='23514';
END $$;
DROP TRIGGER IF EXISTS workflow_artifact_immutable ON workflow_artifacts;
CREATE TRIGGER workflow_artifact_immutable BEFORE UPDATE ON workflow_artifacts FOR EACH ROW EXECUTE FUNCTION refuse_workflow_artifact_update();

CREATE TABLE IF NOT EXISTS workflow_executions (
    tenant_id BIGINT NOT NULL,
    run_id TEXT NOT NULL,
    execution_owner TEXT NOT NULL DEFAULT 'temporal' CHECK (execution_owner='temporal'),
    namespace TEXT NOT NULL CHECK (length(namespace) BETWEEN 1 AND 200),
    workflow_id TEXT NOT NULL,
    descriptor JSONB NOT NULL CHECK (descriptor->>'kind'='run' AND descriptor->>'version'='harness-run/v1'),
    request_digest TEXT NOT NULL CHECK (request_digest ~ '^[0-9a-f]{64}$'),
    input_artifact_id TEXT NOT NULL,
    creator_realm_id TEXT NOT NULL REFERENCES ory_realms(realm_id),
    phase TEXT NOT NULL DEFAULT 'queued' CHECK (phase IN ('queued','extracting','review','publishing','finished')),
    admitted BOOLEAN NOT NULL DEFAULT false,
    deadline TIMESTAMPTZ NOT NULL,
    final_artifact_id TEXT,
    terminal_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (tenant_id,run_id),
    UNIQUE(namespace,workflow_id),
    FOREIGN KEY (tenant_id,run_id,execution_owner) REFERENCES runs(tenant_id,run_id,execution_owner),
    FOREIGN KEY (tenant_id,run_id,input_artifact_id) REFERENCES workflow_artifacts(tenant_id,run_id,artifact_id),
    FOREIGN KEY (tenant_id,run_id,final_artifact_id) REFERENCES workflow_artifacts(tenant_id,run_id,artifact_id)
);
CREATE UNIQUE INDEX IF NOT EXISTS workflow_one_active_run ON workflow_executions ((1)) WHERE admitted AND terminal_at IS NULL;
CREATE OR REPLACE FUNCTION refuse_workflow_rebinding() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF (NEW.tenant_id,NEW.run_id,NEW.execution_owner,NEW.namespace,NEW.workflow_id,NEW.descriptor,
        NEW.request_digest,NEW.input_artifact_id,NEW.creator_realm_id,NEW.deadline)
       IS DISTINCT FROM
       (OLD.tenant_id,OLD.run_id,OLD.execution_owner,OLD.namespace,OLD.workflow_id,OLD.descriptor,
        OLD.request_digest,OLD.input_artifact_id,OLD.creator_realm_id,OLD.deadline) THEN
        RAISE EXCEPTION 'workflow intent is immutable' USING ERRCODE='23514';
    END IF;
    RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS workflow_intent_immutable ON workflow_executions;
CREATE TRIGGER workflow_intent_immutable BEFORE UPDATE ON workflow_executions FOR EACH ROW EXECUTE FUNCTION refuse_workflow_rebinding();

CREATE TABLE IF NOT EXISTS workflow_steps (
    tenant_id BIGINT NOT NULL,
    run_id TEXT NOT NULL,
    step_id TEXT NOT NULL,
    path TEXT NOT NULL,
    operation TEXT NOT NULL CHECK (operation IN ('extract','read_tool','review','publish')),
    request_digest TEXT NOT NULL CHECK (request_digest ~ '^[0-9a-f]{64}$'),
    inputs JSONB NOT NULL CHECK (jsonb_typeof(inputs)='array'),
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','running','succeeded','failed','unknown','cancelled')),
    attempt INTEGER NOT NULL DEFAULT 0 CHECK (attempt BETWEEN 0 AND 3),
    claim_token TEXT,
    output_artifact_id TEXT,
    receipt JSONB,
    PRIMARY KEY(tenant_id,run_id,step_id),
    FOREIGN KEY(tenant_id,run_id) REFERENCES workflow_executions(tenant_id,run_id),
    FOREIGN KEY(tenant_id,run_id,output_artifact_id) REFERENCES workflow_artifacts(tenant_id,run_id,artifact_id)
);
CREATE TABLE IF NOT EXISTS workflow_attempts (
    tenant_id BIGINT NOT NULL,
    run_id TEXT NOT NULL,
    step_id TEXT NOT NULL,
    ordinal INTEGER NOT NULL CHECK (ordinal BETWEEN 1 AND 3),
    claim_token TEXT NOT NULL,
    status TEXT NOT NULL CHECK (status IN ('running','succeeded','failed','unknown','cancelled')),
    reservation_ids JSONB NOT NULL CHECK(jsonb_typeof(reservation_ids)='array'),
    started_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    ended_at TIMESTAMPTZ,
    PRIMARY KEY(tenant_id,run_id,step_id,ordinal),
    FOREIGN KEY(tenant_id,run_id,step_id) REFERENCES workflow_steps(tenant_id,run_id,step_id)
);
CREATE OR REPLACE FUNCTION refuse_workflow_step_rebinding() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF (NEW.tenant_id,NEW.run_id,NEW.step_id,NEW.path,NEW.operation,NEW.request_digest,NEW.inputs)
       IS DISTINCT FROM (OLD.tenant_id,OLD.run_id,OLD.step_id,OLD.path,OLD.operation,OLD.request_digest,OLD.inputs) THEN
        RAISE EXCEPTION 'workflow step input is immutable' USING ERRCODE='23514';
    END IF;
    IF OLD.status='succeeded' AND NEW IS DISTINCT FROM OLD THEN
        RAISE EXCEPTION 'successful workflow step is immutable' USING ERRCODE='23514';
    END IF;
    RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS workflow_step_immutable ON workflow_steps;
CREATE TRIGGER workflow_step_immutable BEFORE UPDATE ON workflow_steps FOR EACH ROW EXECUTE FUNCTION refuse_workflow_step_rebinding();

CREATE TABLE IF NOT EXISTS workflow_decisions (
    tenant_id BIGINT NOT NULL,
    run_id TEXT NOT NULL,
    request_id TEXT NOT NULL,
    artifact_id TEXT NOT NULL,
    artifact_hash TEXT NOT NULL CHECK(artifact_hash ~ '^[0-9a-f]{64}$'),
    status TEXT NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','approved','rejected','expired','superseded')),
    expires_at TIMESTAMPTZ NOT NULL,
    decided_by TEXT,
    decided_at TIMESTAMPTZ,
    PRIMARY KEY(tenant_id,run_id,request_id),
    UNIQUE(tenant_id,run_id),
    FOREIGN KEY(tenant_id,run_id) REFERENCES workflow_executions(tenant_id,run_id),
    FOREIGN KEY(tenant_id,run_id,artifact_id) REFERENCES workflow_artifacts(tenant_id,run_id,artifact_id),
    FOREIGN KEY(tenant_id,decided_by) REFERENCES principals(tenant_id,principal_id),
    CHECK ((status IN ('approved','rejected'))=(decided_by IS NOT NULL AND decided_at IS NOT NULL))
);
CREATE OR REPLACE FUNCTION refuse_workflow_decision_rebinding() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF (NEW.tenant_id,NEW.run_id,NEW.request_id,NEW.artifact_id,NEW.artifact_hash,NEW.expires_at)
       IS DISTINCT FROM (OLD.tenant_id,OLD.run_id,OLD.request_id,OLD.artifact_id,OLD.artifact_hash,OLD.expires_at)
       OR (OLD.status<>'pending' AND NEW IS DISTINCT FROM OLD) THEN
        RAISE EXCEPTION 'workflow review binding and terminal decision are immutable' USING ERRCODE='23514';
    END IF;
    RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS workflow_decision_immutable ON workflow_decisions;
CREATE TRIGGER workflow_decision_immutable BEFORE UPDATE ON workflow_decisions FOR EACH ROW EXECUTE FUNCTION refuse_workflow_decision_rebinding();

CREATE TABLE IF NOT EXISTS workflow_outbox (
    message_id BIGSERIAL PRIMARY KEY,
    tenant_id BIGINT NOT NULL,
    run_id TEXT NOT NULL,
    kind TEXT NOT NULL CHECK(kind IN ('start','cancel','review')),
    lease_token TEXT,
    lease_until TIMESTAMPTZ,
    delivered_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE(tenant_id,run_id,kind),
    FOREIGN KEY(tenant_id,run_id) REFERENCES workflow_executions(tenant_id,run_id),
    CHECK ((lease_token IS NULL)=(lease_until IS NULL))
);
CREATE INDEX IF NOT EXISTS workflow_outbox_pending ON workflow_outbox(message_id) WHERE delivered_at IS NULL;

-- Existing cancellation writers also notify Temporal, in the same projection transaction.
CREATE OR REPLACE FUNCTION notify_temporal_run_state() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.execution_owner='temporal' AND NEW.state IS DISTINCT FROM OLD.state THEN
        IF NEW.state='cancelling' THEN
            INSERT INTO workflow_outbox(tenant_id,run_id,kind) VALUES(NEW.tenant_id,NEW.run_id,'cancel') ON CONFLICT DO NOTHING;
        END IF;
        IF NEW.state IN ('succeeded','failed','cancelled','expired','indeterminate','incompatible') THEN
            UPDATE workflow_executions SET terminal_at=coalesce(terminal_at,now()),admitted=false,phase='finished'
                WHERE tenant_id=NEW.tenant_id AND run_id=NEW.run_id;
        END IF;
    END IF;
    RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS temporal_run_state_notifications ON runs;
CREATE TRIGGER temporal_run_state_notifications AFTER UPDATE OF state ON runs FOR EACH ROW EXECUTE FUNCTION notify_temporal_run_state();

CREATE OR REPLACE FUNCTION require_temporal_intent() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.execution_owner='temporal' AND (NOT EXISTS(SELECT 1 FROM workflow_executions WHERE tenant_id=NEW.tenant_id AND run_id=NEW.run_id)
       OR NOT EXISTS(SELECT 1 FROM workflow_outbox WHERE tenant_id=NEW.tenant_id AND run_id=NEW.run_id AND kind='start')) THEN
        RAISE EXCEPTION 'Temporal run requires atomic workflow intent' USING ERRCODE='23514';
    END IF;
    RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS temporal_intent_required ON runs;
CREATE CONSTRAINT TRIGGER temporal_intent_required AFTER INSERT ON runs DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_temporal_intent();

GRANT SELECT,INSERT ON workflow_artifacts TO app_role;
GRANT SELECT,INSERT,UPDATE ON workflow_executions,workflow_steps,workflow_attempts,workflow_decisions,workflow_outbox TO app_role;
GRANT USAGE,SELECT ON SEQUENCE workflow_outbox_message_id_seq TO app_role;
