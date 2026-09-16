CREATE TABLE IF NOT EXISTS warehouse_source_lineage (
 tenant_id BIGINT NOT NULL,
 source_key TEXT NOT NULL CHECK(source_key ~ '^[0-9a-f]{64}$'),
 revision BIGINT NOT NULL CHECK(revision BETWEEN 1 AND 9007199254740991),
 team_id TEXT NOT NULL,
 connection_id TEXT NOT NULL,
 body JSONB NOT NULL CHECK(jsonb_typeof(body)='object' AND octet_length(body::text)<=1048576),
 body_digest TEXT NOT NULL CHECK(body_digest ~ '^[0-9a-f]{64}$'),
 request_digest TEXT NOT NULL CHECK(request_digest ~ '^[0-9a-f]{64}$'),
 previous_digest TEXT CHECK(previous_digest ~ '^[0-9a-f]{64}$'),
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 reason TEXT NOT NULL CHECK(length(btrim(reason))>0 AND octet_length(reason)<=2000),
 reviewed_by TEXT NOT NULL,
 reviewer_realm_id TEXT NOT NULL REFERENCES ory_realms(realm_id),
 steward_policy TEXT NOT NULL CHECK(steward_policy IN ('tenant_admin_default','team_stewards')),
 reviewed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,source_key,revision),
 FOREIGN KEY(tenant_id,team_id) REFERENCES teams(tenant_id,team_id),
 FOREIGN KEY(tenant_id,connection_id) REFERENCES connections(tenant_id,connection_id),
 FOREIGN KEY(tenant_id,reviewed_by) REFERENCES principals(tenant_id,principal_id)
);
CREATE OR REPLACE FUNCTION require_warehouse_lineage_chain() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE prior_revision BIGINT; prior_digest TEXT; BEGIN
 SELECT revision,digest INTO prior_revision,prior_digest FROM warehouse_source_lineage
  WHERE tenant_id=NEW.tenant_id AND source_key=NEW.source_key ORDER BY revision DESC LIMIT 1;
 IF NEW.revision<>coalesce(prior_revision,0)+1 OR NEW.previous_digest IS DISTINCT FROM prior_digest THEN
  RAISE EXCEPTION 'warehouse source lineage must extend its exact history' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS warehouse_lineage_chain ON warehouse_source_lineage;
CREATE TRIGGER warehouse_lineage_chain BEFORE INSERT ON warehouse_source_lineage FOR EACH ROW EXECUTE FUNCTION require_warehouse_lineage_chain();
DROP TRIGGER IF EXISTS context_history_immutable ON warehouse_source_lineage;
CREATE TRIGGER context_history_immutable BEFORE UPDATE OR DELETE ON warehouse_source_lineage FOR EACH ROW EXECUTE FUNCTION refuse_context_history_change();
GRANT SELECT,INSERT ON warehouse_source_lineage TO app_role;
