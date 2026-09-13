-- Logical query identity survives worker replacement; observation history is append-only.
CREATE TABLE IF NOT EXISTS gateway_query_calls (
    tenant_id BIGINT NOT NULL,
    run_id TEXT NOT NULL,
    query_number INTEGER NOT NULL CHECK(query_number BETWEEN 1 AND 3),
    step_id TEXT NOT NULL,
    ordinal INTEGER NOT NULL CHECK(ordinal BETWEEN 1 AND 3),
    claim_token TEXT NOT NULL CHECK(length(claim_token) BETWEEN 1 AND 200),
    capability_id TEXT NOT NULL CHECK(length(capability_id) BETWEEN 1 AND 200),
    source_revision TEXT NOT NULL CHECK(source_revision ~ '^[0-9a-f]{64}$'),
    binding_digest TEXT NOT NULL CHECK(binding_digest ~ '^[0-9a-f]{64}$'),
    request_digest TEXT NOT NULL CHECK(request_digest ~ '^[0-9a-f]{64}$'),
    fingerprint TEXT NOT NULL CHECK(fingerprint ~ '^[0-9a-f]{64}$'),
    project TEXT NOT NULL,
    location TEXT NOT NULL,
    job_id TEXT NOT NULL,
    sealed_intent BYTEA NOT NULL CHECK(octet_length(sealed_intent) BETWEEN 1 AND 3145728),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY(tenant_id,run_id,query_number),
    UNIQUE(project,location,job_id),
    FOREIGN KEY(tenant_id,run_id,step_id,ordinal,claim_token)
        REFERENCES workflow_attempts(tenant_id,run_id,step_id,ordinal,claim_token)
);
CREATE TABLE IF NOT EXISTS gateway_query_observations (
    tenant_id BIGINT NOT NULL,
    run_id TEXT NOT NULL,
    query_number INTEGER NOT NULL,
    sequence BIGINT NOT NULL CHECK(sequence>0),
    digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
    receipt JSONB NOT NULL CHECK(jsonb_typeof(receipt)='object' AND octet_length(receipt::text)<=131072),
    result_hash TEXT CHECK(result_hash ~ '^[0-9a-f]{64}$'),
    sealed_result BYTEA CHECK(octet_length(sealed_result) BETWEEN 1 AND 94371840),
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY(tenant_id,run_id,query_number,sequence),
    UNIQUE(tenant_id,run_id,query_number,digest),
    FOREIGN KEY(tenant_id,run_id,query_number) REFERENCES gateway_query_calls(tenant_id,run_id,query_number),
    CHECK((result_hash IS NULL)=(sealed_result IS NULL)),
    CHECK(result_hash IS NOT DISTINCT FROM nullif(receipt->'receipt'->>'result_hash','')),
    CHECK(result_hash IS NULL OR (receipt->>'action'='results' AND receipt->'receipt'->>'state'='succeeded'))
);
CREATE OR REPLACE FUNCTION refuse_gateway_query_rewrite() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'query identity and observations are immutable' USING ERRCODE='23514';
END $$;
DROP TRIGGER IF EXISTS gateway_query_call_immutable ON gateway_query_calls;
CREATE TRIGGER gateway_query_call_immutable BEFORE UPDATE OR DELETE ON gateway_query_calls
    FOR EACH ROW EXECUTE FUNCTION refuse_gateway_query_rewrite();
DROP TRIGGER IF EXISTS gateway_query_observation_immutable ON gateway_query_observations;
CREATE TRIGGER gateway_query_observation_immutable BEFORE UPDATE OR DELETE ON gateway_query_observations
    FOR EACH ROW EXECUTE FUNCTION refuse_gateway_query_rewrite();
-- SELECT FOR UPDATE serializes appends; the trigger still refuses all identity changes.
GRANT SELECT,INSERT,UPDATE ON gateway_query_calls TO app_role;
GRANT SELECT,INSERT ON gateway_query_observations TO app_role;
