CREATE TABLE IF NOT EXISTS context_concepts (
 tenant_id BIGINT NOT NULL,
 concept_id TEXT NOT NULL CHECK(concept_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'),
 team_id TEXT,
 source_id TEXT NOT NULL,
 source_path TEXT NOT NULL,
 created_by TEXT NOT NULL,
 created_realm_id TEXT REFERENCES ory_realms(realm_id),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,concept_id),
 UNIQUE(tenant_id,source_id,source_path),
 UNIQUE(tenant_id,concept_id,source_id),
 FOREIGN KEY(tenant_id,source_id) REFERENCES context_sources(tenant_id,source_id),
 FOREIGN KEY(tenant_id,team_id) REFERENCES teams(tenant_id,team_id),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id)
);
CREATE TABLE IF NOT EXISTS context_concept_versions (
 tenant_id BIGINT NOT NULL,
 concept_id TEXT NOT NULL,
 version BIGINT NOT NULL CHECK(version BETWEEN 1 AND 9007199254740991),
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 source_id TEXT NOT NULL,
 source_version BIGINT NOT NULL,
 type_name TEXT NOT NULL CHECK(length(btrim(type_name)) BETWEEN 1 AND 200),
 title TEXT CHECK(length(btrim(title)) BETWEEN 1 AND 1000),
 document_artifact_id TEXT,
 metadata JSONB NOT NULL CHECK(jsonb_typeof(metadata)='object' AND octet_length(metadata::text)<=8388608),
 supersedes_version BIGINT CHECK(supersedes_version BETWEEN 1 AND version-1),
 valid_from TIMESTAMPTZ,
 valid_until TIMESTAMPTZ,
 created_by TEXT NOT NULL,
 created_realm_id TEXT REFERENCES ory_realms(realm_id),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,concept_id,version),
 UNIQUE(tenant_id,concept_id,digest),
 UNIQUE(tenant_id,concept_id,version,digest),
 FOREIGN KEY(tenant_id,concept_id,source_id) REFERENCES context_concepts(tenant_id,concept_id,source_id),
 FOREIGN KEY(tenant_id,source_id,source_version) REFERENCES context_source_revisions(tenant_id,source_id,version),
 FOREIGN KEY(tenant_id,document_artifact_id) REFERENCES context_artifacts(tenant_id,artifact_id),
 FOREIGN KEY(tenant_id,concept_id,supersedes_version) REFERENCES context_concept_versions(tenant_id,concept_id,version),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id),
 CHECK(valid_from IS NULL OR valid_until IS NULL OR valid_until>valid_from)
);
CREATE TABLE IF NOT EXISTS context_relationships (
 tenant_id BIGINT NOT NULL,
 relationship_id TEXT NOT NULL CHECK(relationship_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'),
 team_id TEXT,
 from_concept_id TEXT NOT NULL,
 predicate TEXT NOT NULL CHECK(length(btrim(predicate)) BETWEEN 1 AND 200),
 created_by TEXT NOT NULL,
 created_realm_id TEXT REFERENCES ory_realms(realm_id),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,relationship_id),
 UNIQUE(tenant_id,relationship_id,from_concept_id),
 FOREIGN KEY(tenant_id,from_concept_id) REFERENCES context_concepts(tenant_id,concept_id),
 FOREIGN KEY(tenant_id,team_id) REFERENCES teams(tenant_id,team_id),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id)
);
CREATE TABLE IF NOT EXISTS context_relationship_versions (
 tenant_id BIGINT NOT NULL,
 relationship_id TEXT NOT NULL,
 version BIGINT NOT NULL CHECK(version BETWEEN 1 AND 9007199254740991),
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 from_concept_id TEXT NOT NULL,
 from_version BIGINT NOT NULL,
 to_concept_id TEXT,
 to_version BIGINT,
 target_locator TEXT CHECK(length(btrim(target_locator)) BETWEEN 1 AND 4096),
 supersedes_version BIGINT CHECK(supersedes_version BETWEEN 1 AND version-1),
 valid_from TIMESTAMPTZ,
 valid_until TIMESTAMPTZ,
 created_by TEXT NOT NULL,
 created_realm_id TEXT REFERENCES ory_realms(realm_id),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,relationship_id,version),
 UNIQUE(tenant_id,relationship_id,digest),
 UNIQUE(tenant_id,relationship_id,version,digest),
 FOREIGN KEY(tenant_id,relationship_id,from_concept_id) REFERENCES context_relationships(tenant_id,relationship_id,from_concept_id),
 FOREIGN KEY(tenant_id,from_concept_id,from_version) REFERENCES context_concept_versions(tenant_id,concept_id,version),
 FOREIGN KEY(tenant_id,to_concept_id,to_version) REFERENCES context_concept_versions(tenant_id,concept_id,version),
 FOREIGN KEY(tenant_id,relationship_id,supersedes_version) REFERENCES context_relationship_versions(tenant_id,relationship_id,version),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id),
 CHECK((to_concept_id IS NULL)=(to_version IS NULL)),
 CHECK(to_concept_id IS NOT NULL OR target_locator IS NOT NULL),
 CHECK(valid_from IS NULL OR valid_until IS NULL OR valid_until>valid_from)
);
CREATE UNIQUE INDEX IF NOT EXISTS context_source_legacy_revision ON context_source_revisions(tenant_id,source_id,version,legacy_package_digest);
CREATE TABLE IF NOT EXISTS context_legacy_mappings (
 tenant_id BIGINT NOT NULL,
 package_digest TEXT NOT NULL,
 path TEXT NOT NULL,
 source_id TEXT NOT NULL,
 source_version BIGINT NOT NULL,
 concept_id TEXT NOT NULL,
 concept_version BIGINT NOT NULL,
 diagnostics JSONB NOT NULL CHECK(jsonb_typeof(diagnostics)='array'),
 PRIMARY KEY(tenant_id,package_digest,path),
 FOREIGN KEY(tenant_id,package_digest) REFERENCES knowledge_packages(tenant_id,digest),
 FOREIGN KEY(tenant_id,source_id,source_version,package_digest) REFERENCES context_source_revisions(tenant_id,source_id,version,legacy_package_digest),
 FOREIGN KEY(tenant_id,source_id,source_version,path) REFERENCES context_source_files(tenant_id,source_id,source_version,path),
 FOREIGN KEY(tenant_id,concept_id,concept_version) REFERENCES context_concept_versions(tenant_id,concept_id,version)
);
CREATE OR REPLACE FUNCTION require_context_concept_source() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM context_concepts c JOIN context_sources s ON s.tenant_id=c.tenant_id AND s.source_id=c.source_id
  JOIN context_source_files f ON f.tenant_id=c.tenant_id AND f.source_id=c.source_id AND f.path=c.source_path
  WHERE c.tenant_id=NEW.tenant_id AND c.concept_id=NEW.concept_id AND f.source_version=NEW.source_version
  AND c.team_id IS NOT DISTINCT FROM s.team_id AND f.artifact_id IS NOT DISTINCT FROM NEW.document_artifact_id) THEN
  RAISE EXCEPTION 'concept version must bind its actual source file and scope' USING ERRCODE='23514';
 END IF;
 RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS context_concept_source ON context_concept_versions;
CREATE CONSTRAINT TRIGGER context_concept_source AFTER INSERT ON context_concept_versions DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_context_concept_source();
CREATE OR REPLACE FUNCTION require_context_record_initial_version() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE found BOOLEAN; BEGIN
 IF TG_TABLE_NAME='context_concepts' THEN
  SELECT EXISTS(SELECT 1 FROM context_concept_versions WHERE tenant_id=NEW.tenant_id AND concept_id=NEW.concept_id AND version=1) INTO found;
 ELSE
  SELECT EXISTS(SELECT 1 FROM context_relationship_versions WHERE tenant_id=NEW.tenant_id AND relationship_id=NEW.relationship_id AND version=1) INTO found;
 END IF;
 IF NOT found THEN RAISE EXCEPTION 'context identity requires its first version atomically' USING ERRCODE='23514'; END IF;
 RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS context_concept_initial_version ON context_concepts;
CREATE CONSTRAINT TRIGGER context_concept_initial_version AFTER INSERT ON context_concepts DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_context_record_initial_version();
DROP TRIGGER IF EXISTS context_relationship_initial_version ON context_relationships;
CREATE CONSTRAINT TRIGGER context_relationship_initial_version AFTER INSERT ON context_relationships DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_context_record_initial_version();
CREATE OR REPLACE FUNCTION require_context_relationship_scope() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM context_concepts c WHERE c.tenant_id=NEW.tenant_id AND c.concept_id=NEW.from_concept_id
  AND c.team_id IS NOT DISTINCT FROM NEW.team_id) THEN
  RAISE EXCEPTION 'relationship scope must match its origin concept' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS context_relationship_scope ON context_relationships;
CREATE TRIGGER context_relationship_scope BEFORE INSERT ON context_relationships FOR EACH ROW EXECUTE FUNCTION require_context_relationship_scope();
DO $$ DECLARE name TEXT; BEGIN
 FOREACH name IN ARRAY ARRAY['context_concepts','context_concept_versions','context_relationships','context_relationship_versions','context_legacy_mappings'] LOOP
  EXECUTE format('DROP TRIGGER IF EXISTS context_history_immutable ON %I',name);
  EXECUTE format('CREATE TRIGGER context_history_immutable BEFORE UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION refuse_context_history_change()',name);
 END LOOP;
END $$;
GRANT SELECT,INSERT ON context_concepts,context_concept_versions,context_relationships,context_relationship_versions,context_legacy_mappings TO app_role;
-- Existing pins keep their bytes; current source revocation still gates materialization.
CREATE OR REPLACE FUNCTION context_legacy_package_available(target_tenant BIGINT,target_digest TEXT) RETURNS BOOLEAN LANGUAGE sql STABLE AS $$
 SELECT NOT EXISTS(
  SELECT 1 FROM context_source_revisions r
  JOIN LATERAL (SELECT state FROM context_source_acl_versions a
   WHERE a.tenant_id=r.tenant_id AND a.source_id=r.source_id ORDER BY version DESC LIMIT 1) acl ON true
  WHERE r.tenant_id=target_tenant AND r.legacy_package_digest=target_digest AND acl.state='revoked')
$$;
CREATE OR REPLACE FUNCTION require_context_legacy_mapping() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM context_concepts c JOIN context_concept_versions v USING(tenant_id,concept_id)
  WHERE c.tenant_id=NEW.tenant_id AND c.concept_id=NEW.concept_id AND c.source_id=NEW.source_id
   AND c.source_path=NEW.path AND v.version=NEW.concept_version AND v.source_version=NEW.source_version) THEN
  RAISE EXCEPTION 'legacy mapping must preserve the exact source path and version' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS context_legacy_mapping_exact ON context_legacy_mappings;
CREATE TRIGGER context_legacy_mapping_exact BEFORE INSERT ON context_legacy_mappings FOR EACH ROW EXECUTE FUNCTION require_context_legacy_mapping();
CREATE INDEX IF NOT EXISTS context_concept_title_search ON context_concept_versions USING gin(to_tsvector('simple',coalesce(title,'')));
