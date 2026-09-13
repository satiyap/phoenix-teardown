CREATE TABLE IF NOT EXISTS context_artifacts (
 tenant_id BIGINT NOT NULL REFERENCES tenants(tenant_id),
 artifact_id TEXT NOT NULL CHECK(artifact_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'),
 sha256 TEXT NOT NULL CHECK(sha256 ~ '^[0-9a-f]{64}$'),
 size_bytes BIGINT NOT NULL CHECK(size_bytes BETWEEN 0 AND 67108864),
 media_type TEXT NOT NULL CHECK(length(btrim(media_type)) BETWEEN 1 AND 255),
 sealed_bytes BYTEA NOT NULL CHECK(octet_length(sealed_bytes) BETWEEN 1 AND 100663296),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,artifact_id)
);
CREATE TABLE IF NOT EXISTS context_sources (
 tenant_id BIGINT NOT NULL REFERENCES tenants(tenant_id),
 source_id TEXT NOT NULL CHECK(source_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'),
 scope_kind TEXT NOT NULL CHECK(scope_kind IN ('team','tenant','legacy')),
 team_id TEXT,
 source_kind TEXT NOT NULL CHECK(source_kind IN ('okf_zip','phoenix_draft','legacy_package')),
 source_uri TEXT CHECK(length(source_uri) BETWEEN 1 AND 4096),
 created_by TEXT NOT NULL,
 created_realm_id TEXT REFERENCES ory_realms(realm_id),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,source_id),
 FOREIGN KEY(tenant_id,team_id) REFERENCES teams(tenant_id,team_id),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id),
 CHECK((scope_kind='team')=(team_id IS NOT NULL)),
 CHECK((scope_kind='legacy')=(source_kind='legacy_package'))
);
CREATE TABLE IF NOT EXISTS context_source_revisions (
 tenant_id BIGINT NOT NULL,
 source_id TEXT NOT NULL,
 version BIGINT NOT NULL CHECK(version BETWEEN 1 AND 9007199254740991),
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 archive_artifact_id TEXT,
 upstream_revision TEXT CHECK(length(upstream_revision) BETWEEN 1 AND 4096),
 source_updated_at TIMESTAMPTZ,
 observed_at TIMESTAMPTZ NOT NULL,
 supersedes_version BIGINT CHECK(supersedes_version BETWEEN 1 AND version-1),
 metadata JSONB NOT NULL CHECK(jsonb_typeof(metadata)='object' AND octet_length(metadata::text)<=8388608),
 legacy_package_digest TEXT,
 valid_from TIMESTAMPTZ,
 valid_until TIMESTAMPTZ,
 created_by TEXT NOT NULL,
 created_realm_id TEXT REFERENCES ory_realms(realm_id),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,source_id,version),
 UNIQUE(tenant_id,source_id,digest),
 UNIQUE(tenant_id,source_id,version,digest),
 FOREIGN KEY(tenant_id,source_id) REFERENCES context_sources(tenant_id,source_id),
 FOREIGN KEY(tenant_id,source_id,supersedes_version) REFERENCES context_source_revisions(tenant_id,source_id,version),
 FOREIGN KEY(tenant_id,archive_artifact_id) REFERENCES context_artifacts(tenant_id,artifact_id),
 FOREIGN KEY(tenant_id,legacy_package_digest) REFERENCES knowledge_packages(tenant_id,digest),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id),
 CHECK(valid_from IS NULL OR valid_until IS NULL OR valid_until>valid_from)
);
CREATE TABLE IF NOT EXISTS context_source_files (
 tenant_id BIGINT NOT NULL,
 source_id TEXT NOT NULL,
 source_version BIGINT NOT NULL,
 path TEXT NOT NULL CHECK(length(path) BETWEEN 1 AND 4096 AND path=normalize(path,NFC)
  AND path !~ '(^/|/$|//|(^|/)\.{1,2}(/|$)|\\)'),
 artifact_id TEXT,
 declared_sha256 TEXT CHECK(declared_sha256 ~ '^[0-9a-f]{64}$'),
 declared_size BIGINT CHECK(declared_size BETWEEN 0 AND 8388608),
 media_type TEXT CHECK(length(btrim(media_type)) BETWEEN 1 AND 255),
 PRIMARY KEY(tenant_id,source_id,source_version,path),
 FOREIGN KEY(tenant_id,source_id,source_version) REFERENCES context_source_revisions(tenant_id,source_id,version),
 FOREIGN KEY(tenant_id,artifact_id) REFERENCES context_artifacts(tenant_id,artifact_id),
 CHECK(artifact_id IS NULL OR (declared_sha256 IS NOT NULL AND declared_size IS NOT NULL AND media_type IS NOT NULL))
);
CREATE UNIQUE INDEX IF NOT EXISTS context_source_file_case_identity ON context_source_files(tenant_id,source_id,source_version,lower(path));
CREATE TABLE IF NOT EXISTS context_source_acl_versions (
 tenant_id BIGINT NOT NULL,
 source_id TEXT NOT NULL,
 version BIGINT NOT NULL CHECK(version BETWEEN 1 AND 9007199254740991),
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 state TEXT NOT NULL CHECK(state IN ('active','revoked')),
 reason TEXT NOT NULL CHECK(length(btrim(reason)) BETWEEN 1 AND 2000),
 created_by TEXT NOT NULL,
 created_realm_id TEXT REFERENCES ory_realms(realm_id),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,source_id,version),
 FOREIGN KEY(tenant_id,source_id) REFERENCES context_sources(tenant_id,source_id),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id)
);
CREATE TABLE IF NOT EXISTS context_source_acl_entries (
 tenant_id BIGINT NOT NULL,
 source_id TEXT NOT NULL,
 acl_version BIGINT NOT NULL,
 ordinal INTEGER NOT NULL CHECK(ordinal BETWEEN 0 AND 9999),
 team_id TEXT,
 principal_id TEXT,
 PRIMARY KEY(tenant_id,source_id,acl_version,ordinal),
 FOREIGN KEY(tenant_id,source_id,acl_version) REFERENCES context_source_acl_versions(tenant_id,source_id,version),
 FOREIGN KEY(tenant_id,team_id) REFERENCES teams(tenant_id,team_id),
 FOREIGN KEY(tenant_id,principal_id) REFERENCES principals(tenant_id,principal_id),
 CHECK(num_nonnulls(team_id,principal_id)=1)
);
CREATE UNIQUE INDEX IF NOT EXISTS context_source_acl_team ON context_source_acl_entries(tenant_id,source_id,acl_version,team_id) WHERE team_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS context_source_acl_principal ON context_source_acl_entries(tenant_id,source_id,acl_version,principal_id) WHERE principal_id IS NOT NULL;
CREATE TABLE IF NOT EXISTS context_evidence (
 tenant_id BIGINT NOT NULL,
 evidence_id TEXT NOT NULL CHECK(evidence_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'),
 source_id TEXT NOT NULL,
 source_version BIGINT NOT NULL,
 path TEXT NOT NULL,
 locator_kind TEXT NOT NULL CHECK(locator_kind IN ('document','bytes','lines','json_pointer')),
 byte_start BIGINT,
 byte_end BIGINT,
 line_start BIGINT,
 line_end BIGINT,
 json_pointer TEXT,
 quote_sha256 TEXT CHECK(quote_sha256 ~ '^[0-9a-f]{64}$'),
 external_resource TEXT CHECK(length(external_resource) BETWEEN 1 AND 4096),
 external_assertion JSONB CHECK(jsonb_typeof(external_assertion)='object' AND octet_length(external_assertion::text)<=8388608),
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 created_by TEXT NOT NULL,
 created_realm_id TEXT REFERENCES ory_realms(realm_id),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,evidence_id),
 FOREIGN KEY(tenant_id,source_id,source_version,path) REFERENCES context_source_files(tenant_id,source_id,source_version,path),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id),
 CHECK(CASE locator_kind
  WHEN 'document' THEN num_nonnulls(byte_start,byte_end,line_start,line_end,json_pointer)=0
  WHEN 'bytes' THEN byte_start IS NOT NULL AND byte_end IS NOT NULL AND byte_start>=0 AND byte_end>=byte_start
   AND num_nonnulls(line_start,line_end,json_pointer)=0
  WHEN 'lines' THEN line_start IS NOT NULL AND line_end IS NOT NULL AND line_start>=1 AND line_end>=line_start
   AND num_nonnulls(byte_start,byte_end,json_pointer)=0
  WHEN 'json_pointer' THEN json_pointer IS NOT NULL AND (json_pointer='' OR left(json_pointer,1)='/')
   AND num_nonnulls(byte_start,byte_end,line_start,line_end)=0
  ELSE false END)
);
CREATE OR REPLACE FUNCTION refuse_context_history_change() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN RAISE EXCEPTION 'canonical context history is immutable' USING ERRCODE='23514'; END $$;
DO $$ DECLARE name TEXT; BEGIN
 FOREACH name IN ARRAY ARRAY['context_artifacts','context_sources','context_source_revisions','context_source_files',
  'context_source_acl_versions','context_source_acl_entries','context_evidence'] LOOP
  EXECUTE format('DROP TRIGGER IF EXISTS context_history_immutable ON %I',name);
  EXECUTE format('CREATE TRIGGER context_history_immutable BEFORE UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION refuse_context_history_change()',name);
 END LOOP;
END $$;

-- An append after the parent transaction would rewrite a version's digested contents.
CREATE OR REPLACE FUNCTION require_context_aggregate_transaction() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE parent_xid xid; BEGIN
 IF TG_TABLE_NAME='context_source_files' THEN
  SELECT xmin INTO STRICT parent_xid FROM context_source_revisions
   WHERE tenant_id=NEW.tenant_id AND source_id=NEW.source_id AND version=NEW.source_version;
 ELSE
  SELECT xmin INTO STRICT parent_xid FROM context_source_acl_versions
   WHERE tenant_id=NEW.tenant_id AND source_id=NEW.source_id AND version=NEW.acl_version;
 END IF;
 IF parent_xid<>pg_current_xact_id()::xid THEN
  RAISE EXCEPTION 'context aggregate members must be inserted with their version' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS context_file_parent_transaction ON context_source_files;
CREATE TRIGGER context_file_parent_transaction BEFORE INSERT ON context_source_files FOR EACH ROW EXECUTE FUNCTION require_context_aggregate_transaction();
DROP TRIGGER IF EXISTS context_acl_parent_transaction ON context_source_acl_entries;
CREATE TRIGGER context_acl_parent_transaction BEFORE INSERT ON context_source_acl_entries FOR EACH ROW EXECUTE FUNCTION require_context_aggregate_transaction();

CREATE OR REPLACE FUNCTION require_context_source_initial_records() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM context_source_revisions WHERE tenant_id=NEW.tenant_id AND source_id=NEW.source_id AND version=1)
 OR NOT EXISTS(SELECT 1 FROM context_source_acl_versions WHERE tenant_id=NEW.tenant_id AND source_id=NEW.source_id AND version=1) THEN
  RAISE EXCEPTION 'a context source requires its first revision and ACL atomically' USING ERRCODE='23514';
 END IF;
 RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS context_source_initial_records ON context_sources;
CREATE CONSTRAINT TRIGGER context_source_initial_records AFTER INSERT ON context_sources DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_context_source_initial_records();
GRANT SELECT,INSERT ON context_artifacts,context_sources,context_source_revisions,context_source_files,context_source_acl_versions,context_source_acl_entries,context_evidence TO app_role;
