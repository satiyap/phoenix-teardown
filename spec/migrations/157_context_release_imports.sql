CREATE TABLE IF NOT EXISTS context_release_imports (
 tenant_id BIGINT NOT NULL REFERENCES tenants(tenant_id),
 import_id TEXT NOT NULL CHECK(import_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'),
 team_id TEXT NOT NULL,
 source_id TEXT NOT NULL,
 source_version BIGINT NOT NULL CHECK(source_version=1),
 source_digest TEXT NOT NULL CHECK(source_digest ~ '^[0-9a-f]{64}$'),
 envelope_sha256 TEXT NOT NULL CHECK(envelope_sha256 ~ '^[0-9a-f]{64}$'),
 envelope_size_bytes BIGINT NOT NULL CHECK(envelope_size_bytes BETWEEN 1 AND 268435456),
 part_count INTEGER NOT NULL CHECK(part_count BETWEEN 1 AND 32),
 manifest_sha256 TEXT NOT NULL CHECK(manifest_sha256 ~ '^[0-9a-f]{64}$'),
 original_tenant_id BIGINT NOT NULL CHECK(original_tenant_id BETWEEN 1 AND 9007199254740991),
 original_release_id TEXT NOT NULL CHECK(original_release_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'),
 original_release_digest TEXT NOT NULL CHECK(original_release_digest ~ '^[0-9a-f]{64}$'),
 source_count INTEGER NOT NULL CHECK(source_count BETWEEN 0 AND 20000),
 record_count INTEGER NOT NULL CHECK(record_count BETWEEN 0 AND 20000),
 file_count INTEGER NOT NULL CHECK(file_count BETWEEN 0 AND 20000),
 losses JSONB NOT NULL CHECK(jsonb_typeof(losses)='array' AND octet_length(losses::text)<=8388608),
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 created_by TEXT NOT NULL,
 created_realm_id TEXT NOT NULL REFERENCES ory_realms(realm_id),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,import_id),
 UNIQUE(tenant_id,source_id),
 FOREIGN KEY(tenant_id,team_id) REFERENCES teams(tenant_id,team_id),
 FOREIGN KEY(tenant_id,source_id,source_version,source_digest) REFERENCES context_source_revisions(tenant_id,source_id,version,digest),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id),
 CHECK(part_count=(envelope_size_bytes+8388607)/8388608)
);
CREATE TABLE IF NOT EXISTS context_release_import_parts (
 tenant_id BIGINT NOT NULL,
 import_id TEXT NOT NULL,
 ordinal INTEGER NOT NULL CHECK(ordinal BETWEEN 0 AND 31),
 artifact_id TEXT NOT NULL,
 PRIMARY KEY(tenant_id,import_id,ordinal),
 FOREIGN KEY(tenant_id,import_id) REFERENCES context_release_imports(tenant_id,import_id),
 FOREIGN KEY(tenant_id,artifact_id) REFERENCES context_artifacts(tenant_id,artifact_id)
);
CREATE OR REPLACE FUNCTION require_context_release_import_part_transaction() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE parent_xid xid; BEGIN
 SELECT xmin INTO STRICT parent_xid FROM context_release_imports WHERE tenant_id=NEW.tenant_id AND import_id=NEW.import_id;
 IF parent_xid<>pg_current_xact_id()::xid THEN
  RAISE EXCEPTION 'release import parts must commit with their receipt' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS context_release_import_part_transaction ON context_release_import_parts;
CREATE TRIGGER context_release_import_part_transaction BEFORE INSERT ON context_release_import_parts FOR EACH ROW EXECUTE FUNCTION require_context_release_import_part_transaction();
CREATE OR REPLACE FUNCTION require_context_release_import_complete() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE count_parts BIGINT; bytes_parts BIGINT; first_part INTEGER; last_part INTEGER; BEGIN
 SELECT count(*),coalesce(sum(a.size_bytes),0),min(p.ordinal),max(p.ordinal)
 INTO count_parts,bytes_parts,first_part,last_part
 FROM context_release_import_parts p JOIN context_artifacts a USING(tenant_id,artifact_id)
 WHERE p.tenant_id=NEW.tenant_id AND p.import_id=NEW.import_id;
 IF count_parts<>NEW.part_count OR bytes_parts<>NEW.envelope_size_bytes OR first_part<>0 OR last_part<>NEW.part_count-1
 OR EXISTS(SELECT 1 FROM context_release_import_parts p JOIN context_artifacts a USING(tenant_id,artifact_id)
  WHERE p.tenant_id=NEW.tenant_id AND p.import_id=NEW.import_id AND
  (a.media_type<>'application/vnd.phoenix.release-import-part' OR
   a.size_bytes<>CASE WHEN p.ordinal=NEW.part_count-1 THEN NEW.envelope_size_bytes-8388608*(NEW.part_count-1) ELSE 8388608 END))
 OR NOT EXISTS(SELECT 1 FROM context_sources s WHERE s.tenant_id=NEW.tenant_id AND s.source_id=NEW.source_id
  AND s.scope_kind='team' AND s.team_id=NEW.team_id AND s.source_kind='phoenix_draft'
  AND s.source_uri='phoenix:release-import/'||NEW.import_id) THEN
  RAISE EXCEPTION 'release import receipt is incomplete' USING ERRCODE='23514';
 END IF;
 RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS context_release_import_complete ON context_release_imports;
CREATE CONSTRAINT TRIGGER context_release_import_complete AFTER INSERT ON context_release_imports DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_context_release_import_complete();
DO $$ DECLARE name TEXT; BEGIN
 FOREACH name IN ARRAY ARRAY['context_release_imports','context_release_import_parts'] LOOP
  EXECUTE format('DROP TRIGGER IF EXISTS context_history_immutable ON %I',name);
  EXECUTE format('CREATE TRIGGER context_history_immutable BEFORE UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION refuse_context_history_change()',name);
 END LOOP;
END $$;
GRANT SELECT,INSERT ON context_release_imports,context_release_import_parts TO app_role;
