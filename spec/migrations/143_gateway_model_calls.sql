-- Model content stays in private process memory; durable calls contain hashes and usage only.
CREATE TABLE IF NOT EXISTS gateway_model_calls (
    tenant_id BIGINT NOT NULL,
    run_id TEXT NOT NULL,
    call_id TEXT NOT NULL CHECK(call_id ~ '^[0-9a-f]{64}$'),
    step_id TEXT NOT NULL,
    ordinal INTEGER NOT NULL CHECK(ordinal BETWEEN 1 AND 3),
    claim_token TEXT NOT NULL CHECK(length(claim_token) BETWEEN 1 AND 200),
    call_ordinal INTEGER NOT NULL CHECK(call_ordinal BETWEEN 1 AND 3),
    intent JSONB NOT NULL CHECK(jsonb_typeof(intent)='object'),
    receipt JSONB CHECK(jsonb_typeof(receipt)='object'),
    receipt_digest TEXT CHECK(receipt_digest ~ '^[0-9a-f]{64}$'),
    generation_id TEXT CHECK(generation_id ~ '^[A-Za-z0-9_-]{1,200}$'),
    accounted BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY(tenant_id,run_id,call_id),
    UNIQUE(tenant_id,run_id,step_id,ordinal,call_ordinal),
    UNIQUE(generation_id),
    FOREIGN KEY(tenant_id,run_id,step_id,ordinal,claim_token) REFERENCES workflow_attempts(tenant_id,run_id,step_id,ordinal,claim_token),
    CHECK((receipt IS NULL)=(receipt_digest IS NULL)),
    CHECK(NOT accounted OR receipt IS NOT NULL),
    CHECK(generation_id IS NOT DISTINCT FROM nullif(receipt->>'generation_id',''))
);
CREATE OR REPLACE FUNCTION refuse_gateway_model_rebinding() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF ROW(NEW.tenant_id,NEW.run_id,NEW.call_id,NEW.step_id,NEW.ordinal,NEW.claim_token,NEW.call_ordinal,NEW.intent,NEW.created_at)
       IS DISTINCT FROM ROW(OLD.tenant_id,OLD.run_id,OLD.call_id,OLD.step_id,OLD.ordinal,OLD.claim_token,OLD.call_ordinal,OLD.intent,OLD.created_at)
       OR (OLD.receipt IS NOT NULL AND ROW(NEW.receipt,NEW.receipt_digest,NEW.generation_id) IS DISTINCT FROM ROW(OLD.receipt,OLD.receipt_digest,OLD.generation_id))
       OR (OLD.accounted AND NOT NEW.accounted) THEN
        RAISE EXCEPTION 'model call intent and observed receipt are immutable' USING ERRCODE='23514';
    END IF;
    RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS gateway_model_call_immutable ON gateway_model_calls;
CREATE TRIGGER gateway_model_call_immutable BEFORE UPDATE ON gateway_model_calls FOR EACH ROW EXECUTE FUNCTION refuse_gateway_model_rebinding();
CREATE INDEX IF NOT EXISTS gateway_model_receipts_pending ON gateway_model_calls(tenant_id,run_id,call_id) WHERE NOT accounted AND receipt IS NOT NULL;
GRANT SELECT,INSERT,UPDATE ON gateway_model_calls TO app_role;
