-- Reservations survive retries, cancellation and worker loss; unknown usage retains allowance.
CREATE TABLE IF NOT EXISTS workflow_budget_policies (
    tenant_id BIGINT PRIMARY KEY REFERENCES tenants(tenant_id),
    usd_nanos BIGINT NOT NULL CHECK(usd_nanos BETWEEN 0 AND 9007199254740991),
    model_tokens BIGINT NOT NULL CHECK(model_tokens BETWEEN 0 AND 9007199254740991),
    billed_bytes BIGINT NOT NULL CHECK(billed_bytes BETWEEN 0 AND 9007199254740991),
    run_model_tokens BIGINT NOT NULL CHECK(run_model_tokens BETWEEN 0 AND 9007199254740991)
);
CREATE TABLE IF NOT EXISTS workflow_budget_runs (
    tenant_id BIGINT NOT NULL,
    run_id TEXT NOT NULL,
    model_tokens BIGINT NOT NULL CHECK(model_tokens BETWEEN 0 AND 9007199254740991),
    PRIMARY KEY(tenant_id,run_id),
    FOREIGN KEY(tenant_id,run_id) REFERENCES workflow_executions(tenant_id,run_id)
);
CREATE OR REPLACE FUNCTION refuse_workflow_budget_limit_update() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'pinned run budget limits are immutable' USING ERRCODE='23514';
END $$;
DROP TRIGGER IF EXISTS workflow_budget_limits_immutable ON workflow_budget_runs;
CREATE TRIGGER workflow_budget_limits_immutable BEFORE UPDATE ON workflow_budget_runs FOR EACH ROW EXECUTE FUNCTION refuse_workflow_budget_limit_update();

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='workflow_attempts_budget_claim_key' AND conrelid='workflow_attempts'::regclass) THEN
        ALTER TABLE workflow_attempts ADD CONSTRAINT workflow_attempts_budget_claim_key UNIQUE(tenant_id,run_id,step_id,ordinal,claim_token);
    END IF;
END $$;

CREATE TABLE IF NOT EXISTS workflow_budget_reservations (
    tenant_id BIGINT NOT NULL,
    run_id TEXT NOT NULL,
    reservation_id TEXT NOT NULL,
    step_id TEXT NOT NULL,
    ordinal INTEGER NOT NULL CHECK(ordinal BETWEEN 1 AND 3),
    claim_token TEXT NOT NULL CHECK(length(claim_token)>0),
    call_kind TEXT NOT NULL CHECK(call_kind IN ('model','warehouse')),
    call_ordinal INTEGER NOT NULL CHECK(call_ordinal BETWEEN 1 AND 32),
    dimension TEXT NOT NULL CHECK(dimension IN ('usd_nanos','model_tokens','billed_bytes')),
    reserved BIGINT NOT NULL CHECK(reserved BETWEEN 1 AND 9007199254740991),
    status TEXT NOT NULL CHECK(status IN ('estimated','reserved','unknown','settled','released','rejected')),
    actual BIGINT CHECK(actual BETWEEN 0 AND 9007199254740991),
    evidence_ref TEXT CHECK(length(evidence_ref) BETWEEN 1 AND 2048),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY(tenant_id,run_id,reservation_id),
    UNIQUE(tenant_id,run_id,step_id,ordinal,call_kind,call_ordinal,dimension),
    FOREIGN KEY(tenant_id,run_id) REFERENCES workflow_budget_runs(tenant_id,run_id),
    FOREIGN KEY(tenant_id,run_id,step_id,ordinal,claim_token) REFERENCES workflow_attempts(tenant_id,run_id,step_id,ordinal,claim_token),
    CHECK ((status IN ('settled','released')) = (actual IS NOT NULL AND evidence_ref IS NOT NULL)),
    CHECK(status<>'released' OR actual=0),
    CHECK(status IN ('settled','released') OR actual IS NULL)
);
CREATE INDEX IF NOT EXISTS workflow_budget_held ON workflow_budget_reservations(tenant_id,dimension) WHERE status IN ('reserved','unknown');
CREATE OR REPLACE FUNCTION refuse_workflow_budget_rebinding() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF (NEW.tenant_id,NEW.run_id,NEW.reservation_id,NEW.step_id,NEW.ordinal,NEW.claim_token,NEW.call_kind,NEW.call_ordinal,NEW.dimension,NEW.reserved,NEW.created_at)
       IS DISTINCT FROM (OLD.tenant_id,OLD.run_id,OLD.reservation_id,OLD.step_id,OLD.ordinal,OLD.claim_token,OLD.call_kind,OLD.call_ordinal,OLD.dimension,OLD.reserved,OLD.created_at)
       OR (OLD.status IN ('settled','released','rejected') AND NEW IS DISTINCT FROM OLD)
       OR (OLD.status='unknown' AND NEW.status NOT IN ('unknown','settled','released'))
       OR (OLD.status='reserved' AND NEW.status NOT IN ('reserved','unknown','settled','released')) THEN
        RAISE EXCEPTION 'budget binding and final accounting are immutable' USING ERRCODE='23514';
    END IF;
    RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS workflow_budget_immutable ON workflow_budget_reservations;
CREATE TRIGGER workflow_budget_immutable BEFORE UPDATE ON workflow_budget_reservations FOR EACH ROW EXECUTE FUNCTION refuse_workflow_budget_rebinding();

-- An abandoned attempt is still potentially billable. Neither a replacement nor a terminal
-- run projection is evidence that a request was never sent.
CREATE OR REPLACE FUNCTION retain_unknown_workflow_budget() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.status IS DISTINCT FROM OLD.status AND NEW.status IN ('failed','unknown') THEN
        UPDATE workflow_budget_reservations SET status='unknown'
        WHERE tenant_id=NEW.tenant_id AND run_id=NEW.run_id AND step_id=NEW.step_id AND ordinal=NEW.ordinal AND status='reserved';
    END IF;
    RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS workflow_attempt_budget_unknown ON workflow_attempts;
CREATE TRIGGER workflow_attempt_budget_unknown AFTER UPDATE OF status ON workflow_attempts FOR EACH ROW EXECUTE FUNCTION retain_unknown_workflow_budget();
GRANT SELECT,INSERT,UPDATE ON workflow_budget_policies,workflow_budget_reservations TO app_role;
GRANT SELECT,INSERT ON workflow_budget_runs TO app_role;

CREATE OR REPLACE FUNCTION retain_terminal_workflow_budget() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.execution_owner='temporal' AND NEW.state IS DISTINCT FROM OLD.state
       AND NEW.state IN ('succeeded','failed','cancelled','expired','indeterminate','incompatible') THEN
        UPDATE workflow_budget_reservations SET status='unknown'
        WHERE tenant_id=NEW.tenant_id AND run_id=NEW.run_id AND status='reserved';
    END IF;
    RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS workflow_terminal_budget_unknown ON runs;
CREATE TRIGGER workflow_terminal_budget_unknown AFTER UPDATE OF state ON runs FOR EACH ROW EXECUTE FUNCTION retain_terminal_workflow_budget();
