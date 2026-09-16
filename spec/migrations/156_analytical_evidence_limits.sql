CREATE TABLE IF NOT EXISTS analytics_evidence_limits (
 tenant_id BIGINT NOT NULL REFERENCES tenants(tenant_id),
 version BIGINT NOT NULL CHECK(version BETWEEN 1 AND 9007199254740991),
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 body JSONB NOT NULL CHECK(octet_length(body::text)<=131072),
 reason TEXT NOT NULL CHECK(length(btrim(reason))>0 AND octet_length(reason)<=2000),
 created_by TEXT NOT NULL,
 created_realm_id TEXT NOT NULL REFERENCES ory_realms(realm_id),
 created_display_name TEXT NOT NULL,
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,version),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id),
 CHECK((jsonb_typeof(body)='object' AND body->>'version'='analytics-evidence-limits/v1'
  AND jsonb_typeof(body->'metrics')='array' AND jsonb_typeof(body->'sources')='array'
  AND jsonb_array_length(body->'metrics')<=100 AND jsonb_array_length(body->'sources')<=100) IS TRUE)
);
CREATE OR REPLACE FUNCTION require_analytical_evidence_limits_sequence() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE prior BIGINT;
BEGIN
 PERFORM tenant_id FROM tenants WHERE tenant_id=NEW.tenant_id FOR NO KEY UPDATE;
 SELECT max(version) INTO prior FROM analytics_evidence_limits WHERE tenant_id=NEW.tenant_id;
 IF NEW.version<>COALESCE(prior,0)+1 THEN
  RAISE EXCEPTION 'evidence limits must append the next version' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS analytical_evidence_limits_sequence ON analytics_evidence_limits;
CREATE TRIGGER analytical_evidence_limits_sequence BEFORE INSERT ON analytics_evidence_limits FOR EACH ROW EXECUTE FUNCTION require_analytical_evidence_limits_sequence();
DROP TRIGGER IF EXISTS analytical_evidence_limits_immutable ON analytics_evidence_limits;
CREATE TRIGGER analytical_evidence_limits_immutable BEFORE UPDATE OR DELETE ON analytics_evidence_limits FOR EACH ROW EXECUTE FUNCTION refuse_analytical_review_rewrite();
GRANT SELECT,INSERT ON analytics_evidence_limits TO app_role;
REVOKE UPDATE,DELETE ON analytics_evidence_limits FROM app_role;
