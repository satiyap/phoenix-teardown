ALTER TABLE tenant_capabilities ADD COLUMN IF NOT EXISTS verification_generation BIGINT NOT NULL DEFAULT 0 CHECK(verification_generation>=0);

CREATE TABLE IF NOT EXISTS capability_verifications (
 tenant_id BIGINT NOT NULL REFERENCES tenants(tenant_id),
 verification_id TEXT NOT NULL,
 kind TEXT NOT NULL CHECK(kind='credential_storage'),
 generation BIGINT NOT NULL CHECK(generation>0),
 configuration_revision TEXT NOT NULL CHECK(length(configuration_revision)>0),
 key_version TEXT NOT NULL CHECK(length(key_version)>0),
 provider TEXT NOT NULL CHECK(length(provider)>0),
 verifier_version TEXT NOT NULL,
 executable_sha256 TEXT NOT NULL CHECK(length(executable_sha256)=64),
 requested_realm_id TEXT NOT NULL,
 requested_identity_id TEXT NOT NULL,
 reason TEXT NOT NULL CHECK(length(btrim(reason)) BETWEEN 1 AND 2000),
 requested_at TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp(),
 deadline TIMESTAMPTZ NOT NULL,
 state TEXT NOT NULL CHECK(state IN ('pending','ready','failed','superseded')),
 evidence JSONB NOT NULL DEFAULT '{}'::jsonb,
 completed_at TIMESTAMPTZ,
 PRIMARY KEY(tenant_id,verification_id),
 UNIQUE(tenant_id,kind,generation),
 CHECK((state='pending')=(completed_at IS NULL)),
 CHECK(deadline>requested_at)
);
CREATE OR REPLACE FUNCTION capability_verification_history() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION 'verification history is immutable' USING ERRCODE='23514'; END IF;
 IF OLD.state<>'pending' OR
 (NEW.tenant_id,NEW.verification_id,NEW.kind,NEW.generation,NEW.configuration_revision,NEW.key_version,NEW.provider,NEW.verifier_version,NEW.executable_sha256,NEW.requested_realm_id,NEW.requested_identity_id,NEW.reason,NEW.requested_at,NEW.deadline)
 IS DISTINCT FROM
 (OLD.tenant_id,OLD.verification_id,OLD.kind,OLD.generation,OLD.configuration_revision,OLD.key_version,OLD.provider,OLD.verifier_version,OLD.executable_sha256,OLD.requested_realm_id,OLD.requested_identity_id,OLD.reason,OLD.requested_at,OLD.deadline)
 THEN RAISE EXCEPTION 'verification identity and completed evidence are immutable' USING ERRCODE='23514'; END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS capability_verification_history_guard ON capability_verifications;
CREATE TRIGGER capability_verification_history_guard BEFORE UPDATE OR DELETE ON capability_verifications FOR EACH ROW EXECUTE FUNCTION capability_verification_history();
GRANT SELECT,INSERT,UPDATE ON capability_verifications TO app_role;
ALTER TABLE capability_verifications DROP CONSTRAINT IF EXISTS capability_verification_ready_evidence;
ALTER TABLE capability_verifications ADD CONSTRAINT capability_verification_ready_evidence CHECK (
 state<>'ready' OR (
  completed_at>=requested_at AND completed_at<deadline
  AND evidence @> '{"round_trip":true,"unauthorized_tenant_refused":true,"unauthorized_principal_refused":true,"cleaned":true}'::jsonb
  AND coalesce(length(evidence->>'challenge_sha256'),0)=64
  AND coalesce(length(evidence->>'sealed_sha256'),0)=64
  AND evidence->>'challenge_sha256' ~ '^[0-9a-f]{64}$'
  AND evidence->>'sealed_sha256' ~ '^[0-9a-f]{64}$'
 )
);
