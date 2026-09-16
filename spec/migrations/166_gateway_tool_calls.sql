-- One receipt per MCP tool call a run's harness makes. Arguments and results stay plane-side;
-- a receipt holds their digests and a static outcome code only.
CREATE TABLE IF NOT EXISTS gateway_tool_calls (
    tenant_id BIGINT NOT NULL,
    run_id TEXT NOT NULL,
    step_id TEXT NOT NULL,
    ordinal INTEGER NOT NULL CHECK(ordinal BETWEEN 1 AND 3),
    claim_token TEXT NOT NULL CHECK(length(claim_token) BETWEEN 1 AND 200),
    sequence INTEGER NOT NULL CHECK(sequence BETWEEN 1 AND 1000),
    tool TEXT NOT NULL CHECK(tool ~ '^[a-z][a-z_]{0,63}$'),
    arguments_digest TEXT NOT NULL CHECK(arguments_digest ~ '^[0-9a-f]{64}$'),
    outcome TEXT NOT NULL CHECK(outcome IN ('succeeded','read_refused','query_refused','allowance_exhausted','deadline_passed')),
    result_digest TEXT CHECK(result_digest ~ '^[0-9a-f]{64}$'),
    called_at TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp(),
    PRIMARY KEY(tenant_id,run_id,step_id,ordinal,sequence),
    FOREIGN KEY(tenant_id,run_id,step_id,ordinal,claim_token)
        REFERENCES workflow_attempts(tenant_id,run_id,step_id,ordinal,claim_token),
    CHECK((outcome='succeeded')=(result_digest IS NOT NULL))
);
CREATE OR REPLACE FUNCTION refuse_gateway_tool_call_rewrite() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'tool call receipts are immutable' USING ERRCODE='23514';
END $$;
DROP TRIGGER IF EXISTS gateway_tool_call_immutable ON gateway_tool_calls;
CREATE TRIGGER gateway_tool_call_immutable BEFORE UPDATE OR DELETE ON gateway_tool_calls
    FOR EACH ROW EXECUTE FUNCTION refuse_gateway_tool_call_rewrite();
GRANT SELECT,INSERT ON gateway_tool_calls TO app_role;
