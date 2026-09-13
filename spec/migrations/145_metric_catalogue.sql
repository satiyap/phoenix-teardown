-- An explicit steward assignment ends the initial tenant-administrator default permanently.
ALTER TABLE teams ADD COLUMN IF NOT EXISTS metric_stewards_configured BOOLEAN NOT NULL DEFAULT false;
UPDATE teams t SET metric_stewards_configured=true WHERE NOT metric_stewards_configured
 AND EXISTS(SELECT 1 FROM team_members m WHERE m.tenant_id=t.tenant_id AND m.team_id=t.team_id AND m.role='steward');
CREATE OR REPLACE FUNCTION remember_metric_steward_assignment() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NEW.role='steward' THEN
  UPDATE teams SET metric_stewards_configured=true WHERE tenant_id=NEW.tenant_id AND team_id=NEW.team_id AND NOT metric_stewards_configured;
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS metric_steward_assignment ON team_members;
CREATE TRIGGER metric_steward_assignment AFTER INSERT OR UPDATE OF role ON team_members FOR EACH ROW EXECUTE FUNCTION remember_metric_steward_assignment();
CREATE OR REPLACE FUNCTION refuse_metric_steward_default_reset() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF OLD.metric_stewards_configured AND NOT NEW.metric_stewards_configured THEN
  RAISE EXCEPTION 'explicit metric stewardship cannot silently return to its default' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS metric_steward_default_immutable ON teams;
CREATE TRIGGER metric_steward_default_immutable BEFORE UPDATE OF metric_stewards_configured ON teams FOR EACH ROW EXECUTE FUNCTION refuse_metric_steward_default_reset();

CREATE TABLE IF NOT EXISTS metric_catalogue (
 tenant_id BIGINT NOT NULL,
 metric_id TEXT NOT NULL CHECK(metric_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'),
 team_id TEXT NOT NULL,
 latest_version BIGINT NOT NULL DEFAULT 0 CHECK(latest_version BETWEEN 0 AND 9007199254740991),
 approved_version BIGINT CHECK(approved_version BETWEEN 1 AND latest_version),
 created_by TEXT NOT NULL,
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,metric_id),
 FOREIGN KEY(tenant_id,team_id) REFERENCES teams(tenant_id,team_id),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id)
);
CREATE TABLE IF NOT EXISTS metric_versions (
 tenant_id BIGINT NOT NULL,
 metric_id TEXT NOT NULL,
 version BIGINT NOT NULL CHECK(version BETWEEN 1 AND 9007199254740991),
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 body JSONB NOT NULL CHECK(jsonb_typeof(body)='object' AND (body->>'schema_version') IS NOT DISTINCT FROM 'metric-definition/v1' AND octet_length(body::text)<=65536),
 created_by TEXT NOT NULL,
 created_realm_id TEXT NOT NULL REFERENCES ory_realms(realm_id),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,metric_id,version),
 UNIQUE(tenant_id,metric_id,digest),
 UNIQUE(tenant_id,metric_id,version,digest),
 FOREIGN KEY(tenant_id,metric_id) REFERENCES metric_catalogue(tenant_id,metric_id),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id)
);
CREATE TABLE IF NOT EXISTS metric_reviews (
 tenant_id BIGINT NOT NULL,
 metric_id TEXT NOT NULL,
 version BIGINT NOT NULL,
 digest TEXT NOT NULL,
 decision TEXT NOT NULL CHECK(decision IN ('approved','rejected')),
 reviewed_by TEXT NOT NULL,
 reviewer_realm_id TEXT NOT NULL REFERENCES ory_realms(realm_id),
 reviewed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 reason TEXT NOT NULL CHECK(length(btrim(reason)) BETWEEN 1 AND 2000),
 PRIMARY KEY(tenant_id,metric_id,version),
 FOREIGN KEY(tenant_id,metric_id,version,digest) REFERENCES metric_versions(tenant_id,metric_id,version,digest),
 FOREIGN KEY(tenant_id,reviewed_by) REFERENCES principals(tenant_id,principal_id)
);
CREATE OR REPLACE FUNCTION refuse_metric_history_change() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN RAISE EXCEPTION 'metric versions and reviews are immutable' USING ERRCODE='23514'; END $$;
DROP TRIGGER IF EXISTS metric_version_immutable ON metric_versions;
CREATE TRIGGER metric_version_immutable BEFORE UPDATE OR DELETE ON metric_versions FOR EACH ROW EXECUTE FUNCTION refuse_metric_history_change();
DROP TRIGGER IF EXISTS metric_review_immutable ON metric_reviews;
CREATE TRIGGER metric_review_immutable BEFORE UPDATE OR DELETE ON metric_reviews FOR EACH ROW EXECUTE FUNCTION refuse_metric_history_change();
CREATE OR REPLACE FUNCTION refuse_metric_identity_change() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF ROW(OLD.tenant_id,OLD.metric_id,OLD.team_id,OLD.created_by,OLD.created_at) IS DISTINCT FROM ROW(NEW.tenant_id,NEW.metric_id,NEW.team_id,NEW.created_by,NEW.created_at) OR NEW.latest_version<OLD.latest_version THEN
  RAISE EXCEPTION 'metric identity and version order are immutable' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS metric_identity_immutable ON metric_catalogue;
CREATE TRIGGER metric_identity_immutable BEFORE UPDATE ON metric_catalogue FOR EACH ROW EXECUTE FUNCTION refuse_metric_identity_change();

-- Deferred checks permit creation/review and their published pointers in one transaction.
CREATE OR REPLACE FUNCTION require_consistent_metric_heads() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE head metric_catalogue%ROWTYPE;
BEGIN
 SELECT * INTO STRICT head FROM metric_catalogue WHERE tenant_id=NEW.tenant_id AND metric_id=NEW.metric_id;
 IF head.latest_version=0 OR head.latest_version IS DISTINCT FROM (SELECT max(version) FROM metric_versions WHERE tenant_id=head.tenant_id AND metric_id=head.metric_id)
 OR (head.approved_version IS NOT NULL AND NOT EXISTS(SELECT 1 FROM metric_reviews WHERE tenant_id=head.tenant_id AND metric_id=head.metric_id AND version=head.approved_version AND decision='approved')) THEN
  RAISE EXCEPTION 'metric heads must reference persisted versions and approvals' USING ERRCODE='23514';
 END IF;
 RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS metric_catalogue_heads ON metric_catalogue;
CREATE CONSTRAINT TRIGGER metric_catalogue_heads AFTER INSERT OR UPDATE ON metric_catalogue DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_consistent_metric_heads();
DROP TRIGGER IF EXISTS metric_version_heads ON metric_versions;
CREATE CONSTRAINT TRIGGER metric_version_heads AFTER INSERT ON metric_versions DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_consistent_metric_heads();
GRANT SELECT,INSERT,UPDATE ON metric_catalogue TO app_role;
GRANT SELECT,INSERT ON metric_versions,metric_reviews TO app_role;
