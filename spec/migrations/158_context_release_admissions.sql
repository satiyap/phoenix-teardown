CREATE TABLE IF NOT EXISTS context_release_import_admissions (
 tenant_id BIGINT NOT NULL,
 import_id TEXT NOT NULL,
 receipt_digest TEXT NOT NULL CHECK(receipt_digest ~ '^[0-9a-f]{64}$'),
 request_digest TEXT NOT NULL CHECK(request_digest ~ '^[0-9a-f]{64}$'),
 request JSONB NOT NULL CHECK(jsonb_typeof(request)='object' AND octet_length(request::text)<=16777216),
 member_count INTEGER NOT NULL CHECK(member_count BETWEEN 0 AND 40000),
 mapping_count INTEGER NOT NULL CHECK(mapping_count BETWEEN 1 AND 40001),
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 created_by TEXT NOT NULL,
 created_realm_id TEXT NOT NULL REFERENCES ory_realms(realm_id),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,import_id),
 FOREIGN KEY(tenant_id,import_id) REFERENCES context_release_imports(tenant_id,import_id),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id)
);
CREATE TABLE IF NOT EXISTS context_release_import_members (
 tenant_id BIGINT NOT NULL,
 import_id TEXT NOT NULL,
 source_id TEXT NOT NULL,
 PRIMARY KEY(tenant_id,import_id,source_id),
 UNIQUE(tenant_id,source_id),
 FOREIGN KEY(tenant_id,import_id) REFERENCES context_release_import_admissions(tenant_id,import_id) DEFERRABLE INITIALLY DEFERRED,
 FOREIGN KEY(tenant_id,source_id) REFERENCES context_sources(tenant_id,source_id) DEFERRABLE INITIALLY DEFERRED
);
CREATE TABLE IF NOT EXISTS context_release_import_mappings (
 tenant_id BIGINT NOT NULL,
 import_id TEXT NOT NULL,
 original_kind TEXT NOT NULL CHECK(original_kind IN ('source','metric','concept','relationship','baseline','candidate','decision','evidence','release')),
 original_id TEXT NOT NULL CHECK(original_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'),
 original_version BIGINT NOT NULL CHECK(original_version BETWEEN 1 AND 9007199254740991),
 original_digest TEXT NOT NULL CHECK(original_digest ~ '^[0-9a-f]{64}$'),
 local_kind TEXT NOT NULL CHECK(local_kind IN ('source','metric','concept','relationship','baseline','candidate','evidence')),
 local_id TEXT NOT NULL CHECK(local_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'),
 local_version BIGINT NOT NULL CHECK(local_version BETWEEN 1 AND 9007199254740991),
 local_digest TEXT NOT NULL CHECK(local_digest ~ '^[0-9a-f]{64}$'),
 PRIMARY KEY(tenant_id,import_id,original_kind,original_id,original_version),
 FOREIGN KEY(tenant_id,import_id) REFERENCES context_release_import_admissions(tenant_id,import_id) DEFERRABLE INITIALLY DEFERRED
);
CREATE OR REPLACE FUNCTION require_release_admission_aggregate_transaction() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE parent_xid xid; BEGIN
 SELECT xmin INTO STRICT parent_xid FROM context_release_import_admissions WHERE tenant_id=NEW.tenant_id AND import_id=NEW.import_id;
 IF parent_xid<>pg_current_xact_id()::xid THEN
  RAISE EXCEPTION 'release admission members must commit with admission' USING ERRCODE='23514';
 END IF;
 RETURN NULL;
END $$;
CREATE OR REPLACE FUNCTION require_release_admission_complete() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF (SELECT count(*) FROM context_release_import_members WHERE tenant_id=NEW.tenant_id AND import_id=NEW.import_id)<>NEW.member_count
 OR (SELECT count(*) FROM context_release_import_mappings WHERE tenant_id=NEW.tenant_id AND import_id=NEW.import_id)<>NEW.mapping_count
 OR EXISTS(SELECT 1 FROM context_release_import_members m JOIN context_sources s USING(tenant_id,source_id)
  JOIN context_release_imports i ON i.tenant_id=m.tenant_id AND i.import_id=m.import_id
  WHERE m.tenant_id=NEW.tenant_id AND m.import_id=NEW.import_id AND
   (s.scope_kind<>'team' OR s.team_id<>i.team_id OR s.source_kind<>'phoenix_draft' OR s.source_uri IS DISTINCT FROM 'phoenix:release-import/'||NEW.import_id)) THEN
  RAISE EXCEPTION 'release admission aggregate is incomplete' USING ERRCODE='23514';
 END IF;
 RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS release_admission_complete ON context_release_import_admissions;
CREATE CONSTRAINT TRIGGER release_admission_complete AFTER INSERT ON context_release_import_admissions DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_release_admission_complete();
DO $$ DECLARE name TEXT; BEGIN
 FOREACH name IN ARRAY ARRAY['context_release_import_admissions','context_release_import_members','context_release_import_mappings'] LOOP
  EXECUTE format('DROP TRIGGER IF EXISTS context_history_immutable ON %I',name);
  EXECUTE format('CREATE TRIGGER context_history_immutable BEFORE UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION refuse_context_history_change()',name);
 END LOOP;
 FOREACH name IN ARRAY ARRAY['context_release_import_members','context_release_import_mappings'] LOOP
  EXECUTE format('DROP TRIGGER IF EXISTS release_admission_member_transaction ON %I',name);
  EXECUTE format('CREATE CONSTRAINT TRIGGER release_admission_member_transaction AFTER INSERT ON %I DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_release_admission_aggregate_transaction()',name);
 END LOOP;
END $$;
GRANT SELECT,INSERT ON context_release_import_admissions,context_release_import_members,context_release_import_mappings TO app_role;
