CREATE TABLE IF NOT EXISTS query_source_lineage (
 tenant_id BIGINT NOT NULL,
 run_id TEXT NOT NULL,
 query_number INTEGER NOT NULL CHECK(query_number BETWEEN 1 AND 3),
 intent_fingerprint TEXT NOT NULL CHECK(intent_fingerprint ~ '^[0-9a-f]{64}$'),
 body JSONB NOT NULL CHECK(jsonb_typeof(body)='object' AND octet_length(body::text)<=1048576),
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 recorded_at TIMESTAMPTZ NOT NULL,
 PRIMARY KEY(tenant_id,run_id,query_number),
 FOREIGN KEY(tenant_id,run_id,query_number) REFERENCES gateway_query_calls(tenant_id,run_id,query_number)
);
CREATE OR REPLACE FUNCTION require_query_lineage_submission() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM gateway_query_calls q JOIN gateway_query_observations o USING(tenant_id,run_id,query_number)
  WHERE q.tenant_id=NEW.tenant_id AND q.run_id=NEW.run_id AND q.query_number=NEW.query_number
  AND q.fingerprint=NEW.intent_fingerprint AND o.receipt->>'action'='submit'
  AND o.recorded_at=NEW.recorded_at AND NEW.recorded_at=transaction_timestamp()
  AND NOT EXISTS(SELECT 1 FROM gateway_query_observations prior WHERE prior.tenant_id=o.tenant_id
   AND prior.run_id=o.run_id AND prior.query_number=o.query_number AND prior.sequence<o.sequence
   AND prior.receipt->>'action'='submit')) THEN
  RAISE EXCEPTION 'query lineage must bind first submission' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS query_lineage_submission ON query_source_lineage;
CREATE CONSTRAINT TRIGGER query_lineage_submission AFTER INSERT ON query_source_lineage
 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_query_lineage_submission();
DROP TRIGGER IF EXISTS context_history_immutable ON query_source_lineage;
CREATE TRIGGER context_history_immutable BEFORE UPDATE OR DELETE ON query_source_lineage FOR EACH ROW EXECUTE FUNCTION refuse_context_history_change();
GRANT SELECT,INSERT ON query_source_lineage TO app_role;
