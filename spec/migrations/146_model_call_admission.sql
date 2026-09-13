-- Current model calls record permission to send independently of historical budget reservations.
ALTER TABLE gateway_model_calls ADD COLUMN IF NOT EXISTS admitted_at TIMESTAMPTZ;
CREATE OR REPLACE FUNCTION refuse_gateway_model_rebinding() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF ROW(NEW.tenant_id,NEW.run_id,NEW.call_id,NEW.step_id,NEW.ordinal,NEW.claim_token,NEW.call_ordinal,NEW.intent,NEW.created_at)
       IS DISTINCT FROM ROW(OLD.tenant_id,OLD.run_id,OLD.call_id,OLD.step_id,OLD.ordinal,OLD.claim_token,OLD.call_ordinal,OLD.intent,OLD.created_at)
       OR (OLD.receipt IS NOT NULL AND ROW(NEW.receipt,NEW.receipt_digest,NEW.generation_id) IS DISTINCT FROM ROW(OLD.receipt,OLD.receipt_digest,OLD.generation_id))
       OR (OLD.admitted_at IS NOT NULL AND NEW.admitted_at IS DISTINCT FROM OLD.admitted_at)
       OR (OLD.accounted AND NOT NEW.accounted) THEN
        RAISE EXCEPTION 'model call identity, admission and observed receipt are immutable' USING ERRCODE='23514';
    END IF;
    RETURN NEW;
END $$;

-- Legacy run usage can be retained without consulting or fabricating a price snapshot.
ALTER TABLE cost_records DROP CONSTRAINT IF EXISTS cost_unpriced_reason_known;
ALTER TABLE cost_records ADD CONSTRAINT cost_unpriced_reason_known CHECK (
 unpriced_reason IS NULL OR unpriced_reason IN ('model_not_in_snapshot','snapshot_unresolved','usage_incomplete','not_collected')
);
ALTER TABLE cost_records DROP CONSTRAINT IF EXISTS cost_snapshot_known;
ALTER TABLE cost_records ADD CONSTRAINT cost_snapshot_known CHECK (
 price_snapshot_digest IS NOT NULL
 OR unpriced_reason IS NOT DISTINCT FROM 'snapshot_unresolved'
 OR unpriced_reason IS NOT DISTINCT FROM 'not_collected'
);
