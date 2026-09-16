CREATE TABLE IF NOT EXISTS execution_probe_requests (
 tenant_id BIGINT NOT NULL REFERENCES tenants(tenant_id),
 run_id TEXT NOT NULL,
 generation BIGINT NOT NULL CHECK(generation BETWEEN 1 AND 9007199254740991),
 configuration_revision TEXT NOT NULL CHECK(length(configuration_revision) BETWEEN 1 AND 200),
 namespace TEXT NOT NULL CHECK(length(namespace) BETWEEN 1 AND 200),
 input_sha256 TEXT NOT NULL CHECK(input_sha256 ~ '^[0-9a-f]{64}$'),
 config_sha256 TEXT NOT NULL CHECK(config_sha256 ~ '^[0-9a-f]{64}$'),
 challenge_sha256 TEXT NOT NULL CHECK(challenge_sha256 ~ '^[0-9a-f]{64}$'),
 sdk_pin_sha256 TEXT NOT NULL CHECK(sdk_pin_sha256 ~ '^[0-9a-f]{64}$'),
 executable_sha256 TEXT NOT NULL CHECK(executable_sha256 ~ '^[0-9a-f]{64}$'),
 requested_realm_id TEXT NOT NULL,
 requested_identity_id TEXT NOT NULL,
 reason TEXT NOT NULL CHECK(length(btrim(reason)) BETWEEN 1 AND 2000),
 requested_at TIMESTAMPTZ NOT NULL,
 deadline TIMESTAMPTZ NOT NULL CHECK(deadline>requested_at),
 state TEXT NOT NULL DEFAULT 'pending' CHECK(state IN ('pending','protocol_checked','failed','superseded')),
 evidence JSONB NOT NULL DEFAULT '{}' CHECK(jsonb_typeof(evidence)='object' AND octet_length(evidence::text)<=4096),
 result_artifact_id TEXT,
 failure_reason TEXT NOT NULL DEFAULT '',
 completed_at TIMESTAMPTZ,
 PRIMARY KEY(tenant_id,run_id),
 UNIQUE(tenant_id,generation),
 FOREIGN KEY(tenant_id,run_id) REFERENCES runs(tenant_id,run_id) DEFERRABLE INITIALLY DEFERRED,
 FOREIGN KEY(tenant_id,run_id,result_artifact_id) REFERENCES workflow_artifacts(tenant_id,run_id,artifact_id),
 CHECK((state='pending')=(completed_at IS NULL)),
 CHECK(state<>'protocol_checked' OR (
  completed_at>=requested_at AND completed_at<deadline AND result_artifact_id IS NOT NULL
  AND evidence->>'probe_version' IS NOT DISTINCT FROM 'execution-probe-result/v1'
  AND evidence->>'tenant_id' IS NOT DISTINCT FROM tenant_id::text
  AND evidence->>'run_id' IS NOT DISTINCT FROM run_id
  AND evidence->>'generation' IS NOT DISTINCT FROM generation::text
  AND evidence->>'config_sha256' IS NOT DISTINCT FROM config_sha256
  AND evidence->>'challenge_sha256' IS NOT DISTINCT FROM challenge_sha256
  AND evidence->>'sdk_pin_sha256' IS NOT DISTINCT FROM sdk_pin_sha256
 ))
);
CREATE OR REPLACE FUNCTION execution_probe_history() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION 'execution diagnostic history is immutable' USING ERRCODE='23514'; END IF;
 IF OLD.state<>'pending' OR
 (NEW.tenant_id,NEW.run_id,NEW.generation,NEW.configuration_revision,NEW.namespace,NEW.input_sha256,NEW.config_sha256,NEW.challenge_sha256,NEW.sdk_pin_sha256,NEW.executable_sha256,NEW.requested_realm_id,NEW.requested_identity_id,NEW.reason,NEW.requested_at,NEW.deadline)
 IS DISTINCT FROM
 (OLD.tenant_id,OLD.run_id,OLD.generation,OLD.configuration_revision,OLD.namespace,OLD.input_sha256,OLD.config_sha256,OLD.challenge_sha256,OLD.sdk_pin_sha256,OLD.executable_sha256,OLD.requested_realm_id,OLD.requested_identity_id,OLD.reason,OLD.requested_at,OLD.deadline)
 THEN RAISE EXCEPTION 'execution diagnostic identity and completed evidence are immutable' USING ERRCODE='23514'; END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS execution_probe_history_guard ON execution_probe_requests;
CREATE TRIGGER execution_probe_history_guard BEFORE UPDATE OR DELETE ON execution_probe_requests FOR EACH ROW EXECUTE FUNCTION execution_probe_history();
GRANT SELECT,INSERT,UPDATE ON execution_probe_requests TO app_role;
