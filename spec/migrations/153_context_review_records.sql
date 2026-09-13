CREATE UNIQUE INDEX IF NOT EXISTS gateway_query_observation_exact_ref ON gateway_query_observations(tenant_id,run_id,query_number,sequence,digest);
CREATE TABLE IF NOT EXISTS context_baselines (
 tenant_id BIGINT NOT NULL,
 baseline_id TEXT NOT NULL CHECK(baseline_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'),
 version BIGINT NOT NULL CHECK(version=1),
 team_id TEXT NOT NULL,
 metric_id TEXT,
 metric_version BIGINT,
 value_type TEXT NOT NULL CHECK(value_type IN ('integer','decimal','boolean','string','unknown')),
 value TEXT CHECK(octet_length(value)<=8388608),
 units TEXT CHECK(length(btrim(units)) BETWEEN 1 AND 1000),
 period_start TEXT CHECK(length(btrim(period_start)) BETWEEN 1 AND 200),
 period_end TEXT CHECK(length(btrim(period_end)) BETWEEN 1 AND 200),
 timezone TEXT,
 population JSONB NOT NULL CHECK(jsonb_typeof(population)='object' AND octet_length(population::text)<=8388608),
 observed_at TIMESTAMPTZ,
 origin TEXT NOT NULL CHECK(origin IN ('external_assertion','warehouse_observation')),
 query_run_id TEXT,
 query_number INTEGER,
 query_sequence BIGINT CHECK(query_sequence BETWEEN 1 AND 9007199254740991),
 query_digest TEXT,
 result_pointer TEXT,
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 created_by TEXT NOT NULL,
 created_realm_id TEXT REFERENCES ory_realms(realm_id),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,baseline_id,version),
 UNIQUE(tenant_id,baseline_id),
 UNIQUE(tenant_id,baseline_id,version,digest),
 FOREIGN KEY(tenant_id,team_id) REFERENCES teams(tenant_id,team_id),
 FOREIGN KEY(tenant_id,metric_id,metric_version) REFERENCES metric_versions(tenant_id,metric_id,version),
 FOREIGN KEY(tenant_id,query_run_id,query_number,query_sequence,query_digest) REFERENCES gateway_query_observations(tenant_id,run_id,query_number,sequence,digest),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id),
 CHECK((metric_id IS NULL)=(metric_version IS NULL)),
 CHECK(value_type<>'unknown' OR value IS NULL),
 CHECK(value IS NULL OR value_type<>'integer' OR value ~ '^-?(0|[1-9][0-9]*)$'),
 CHECK(value IS NULL OR value_type<>'decimal' OR value ~ '^-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?$'),
 CHECK(value IS NULL OR value_type<>'boolean' OR value IN ('true','false')),
 CHECK((origin='external_assertion' AND num_nonnulls(query_run_id,query_number,query_sequence,query_digest,result_pointer)=0)
 OR (origin='warehouse_observation' AND num_nonnulls(query_run_id,query_number,query_sequence,query_digest,result_pointer)=5))
);
CREATE TABLE IF NOT EXISTS context_candidates (
 tenant_id BIGINT NOT NULL,
 candidate_id TEXT NOT NULL CHECK(candidate_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'),
 team_id TEXT NOT NULL,
 target_kind TEXT NOT NULL CHECK(target_kind IN ('metric','concept','relationship','baseline')),
 target_id TEXT NOT NULL,
 metric_target_id TEXT GENERATED ALWAYS AS (CASE WHEN target_kind='metric' THEN target_id END) STORED,
 concept_target_id TEXT GENERATED ALWAYS AS (CASE WHEN target_kind='concept' THEN target_id END) STORED,
 relationship_target_id TEXT GENERATED ALWAYS AS (CASE WHEN target_kind='relationship' THEN target_id END) STORED,
 baseline_target_id TEXT GENERATED ALWAYS AS (CASE WHEN target_kind='baseline' THEN target_id END) STORED,
 created_by TEXT NOT NULL,
 created_realm_id TEXT REFERENCES ory_realms(realm_id),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,candidate_id),
 UNIQUE(tenant_id,target_kind,target_id),
 UNIQUE(tenant_id,candidate_id,target_kind,target_id),
 FOREIGN KEY(tenant_id,team_id) REFERENCES teams(tenant_id,team_id),
 FOREIGN KEY(tenant_id,metric_target_id) REFERENCES metric_catalogue(tenant_id,metric_id),
 FOREIGN KEY(tenant_id,concept_target_id) REFERENCES context_concepts(tenant_id,concept_id),
 FOREIGN KEY(tenant_id,relationship_target_id) REFERENCES context_relationships(tenant_id,relationship_id),
 FOREIGN KEY(tenant_id,baseline_target_id) REFERENCES context_baselines(tenant_id,baseline_id),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id)
);
CREATE TABLE IF NOT EXISTS context_candidate_versions (
 tenant_id BIGINT NOT NULL,
 candidate_id TEXT NOT NULL,
 version BIGINT NOT NULL CHECK(version BETWEEN 1 AND 9007199254740991),
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 target_kind TEXT NOT NULL CHECK(target_kind IN ('metric','concept','relationship','baseline')),
 target_id TEXT NOT NULL,
 target_version BIGINT NOT NULL CHECK(target_version BETWEEN 1 AND 9007199254740991),
 metric_target_id TEXT GENERATED ALWAYS AS (CASE WHEN target_kind='metric' THEN target_id END) STORED,
 concept_target_id TEXT GENERATED ALWAYS AS (CASE WHEN target_kind='concept' THEN target_id END) STORED,
 relationship_target_id TEXT GENERATED ALWAYS AS (CASE WHEN target_kind='relationship' THEN target_id END) STORED,
 baseline_target_id TEXT GENERATED ALWAYS AS (CASE WHEN target_kind='baseline' THEN target_id END) STORED,
 origin TEXT NOT NULL CHECK(origin IN ('imported','human','generated')),
 producer_run_id TEXT,
 producer_artifact_id TEXT,
 supersedes_version BIGINT CHECK(supersedes_version BETWEEN 1 AND version-1),
 diagnostics JSONB NOT NULL CHECK(jsonb_typeof(diagnostics)='array' AND octet_length(diagnostics::text)<=8388608),
 created_by TEXT NOT NULL,
 created_realm_id TEXT REFERENCES ory_realms(realm_id),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,candidate_id,version),
 UNIQUE(tenant_id,candidate_id,digest),
 UNIQUE(tenant_id,candidate_id,version,digest),
 FOREIGN KEY(tenant_id,candidate_id,target_kind,target_id) REFERENCES context_candidates(tenant_id,candidate_id,target_kind,target_id),
 FOREIGN KEY(tenant_id,metric_target_id,target_version) REFERENCES metric_versions(tenant_id,metric_id,version),
 FOREIGN KEY(tenant_id,concept_target_id,target_version) REFERENCES context_concept_versions(tenant_id,concept_id,version),
 FOREIGN KEY(tenant_id,relationship_target_id,target_version) REFERENCES context_relationship_versions(tenant_id,relationship_id,version),
 FOREIGN KEY(tenant_id,baseline_target_id,target_version) REFERENCES context_baselines(tenant_id,baseline_id,version),
 FOREIGN KEY(tenant_id,candidate_id,supersedes_version) REFERENCES context_candidate_versions(tenant_id,candidate_id,version),
 FOREIGN KEY(tenant_id,producer_run_id,producer_artifact_id) REFERENCES workflow_artifacts(tenant_id,run_id,artifact_id),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id),
 CHECK((origin='generated' AND producer_run_id IS NOT NULL AND producer_artifact_id IS NOT NULL)
 OR (origin<>'generated' AND producer_run_id IS NULL AND producer_artifact_id IS NULL))
);
CREATE TABLE IF NOT EXISTS context_decisions (
 tenant_id BIGINT NOT NULL,
 decision_id TEXT NOT NULL CHECK(decision_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'),
 candidate_id TEXT NOT NULL,
 candidate_version BIGINT NOT NULL,
 candidate_digest TEXT NOT NULL,
 decision TEXT NOT NULL CHECK(decision IN ('approved','rejected')),
 reason TEXT NOT NULL CHECK(length(btrim(reason))>0 AND octet_length(reason)<=2000),
 decided_by TEXT NOT NULL,
 decided_realm_id TEXT NOT NULL REFERENCES ory_realms(realm_id),
 decided_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,decision_id),
 UNIQUE(tenant_id,candidate_id,candidate_version),
 UNIQUE(tenant_id,decision_id,candidate_id,candidate_version,candidate_digest),
 FOREIGN KEY(tenant_id,candidate_id,candidate_version,candidate_digest) REFERENCES context_candidate_versions(tenant_id,candidate_id,version,digest),
 FOREIGN KEY(tenant_id,decided_by) REFERENCES principals(tenant_id,principal_id)
);
CREATE TABLE IF NOT EXISTS context_releases (
 tenant_id BIGINT NOT NULL,
 release_id TEXT NOT NULL CHECK(release_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'),
 team_id TEXT NOT NULL,
 digest TEXT NOT NULL CHECK(digest ~ '^[0-9a-f]{64}$'),
 previous_release_id TEXT,
 diagnostics JSONB NOT NULL CHECK(jsonb_typeof(diagnostics)='array' AND octet_length(diagnostics::text)<=8388608),
 created_by TEXT NOT NULL,
 created_realm_id TEXT REFERENCES ory_realms(realm_id),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,release_id),
 UNIQUE(tenant_id,release_id,team_id),
 FOREIGN KEY(tenant_id,team_id) REFERENCES teams(tenant_id,team_id),
 FOREIGN KEY(tenant_id,previous_release_id,team_id) REFERENCES context_releases(tenant_id,release_id,team_id),
 FOREIGN KEY(tenant_id,created_by) REFERENCES principals(tenant_id,principal_id),
 CHECK(previous_release_id IS NULL OR previous_release_id<>release_id)
);
CREATE TABLE IF NOT EXISTS context_release_members (
 tenant_id BIGINT NOT NULL,
 release_id TEXT NOT NULL,
 candidate_id TEXT NOT NULL,
 candidate_version BIGINT NOT NULL,
 candidate_digest TEXT NOT NULL,
 decision_id TEXT NOT NULL,
 PRIMARY KEY(tenant_id,release_id,candidate_id),
 FOREIGN KEY(tenant_id,release_id) REFERENCES context_releases(tenant_id,release_id),
 FOREIGN KEY(tenant_id,candidate_id,candidate_version,candidate_digest) REFERENCES context_candidate_versions(tenant_id,candidate_id,version,digest),
 FOREIGN KEY(tenant_id,decision_id,candidate_id,candidate_version,candidate_digest) REFERENCES context_decisions(tenant_id,decision_id,candidate_id,candidate_version,candidate_digest)
);
CREATE TABLE IF NOT EXISTS context_release_heads (
 tenant_id BIGINT NOT NULL,
 team_id TEXT NOT NULL,
 release_id TEXT NOT NULL,
 generation BIGINT NOT NULL CHECK(generation BETWEEN 1 AND 9007199254740991),
 PRIMARY KEY(tenant_id,team_id),
 FOREIGN KEY(tenant_id,release_id,team_id) REFERENCES context_releases(tenant_id,release_id,team_id)
);
CREATE TABLE IF NOT EXISTS context_provenance (
 tenant_id BIGINT NOT NULL,
 subject_kind TEXT NOT NULL CHECK(subject_kind IN ('metric','concept','relationship','baseline','candidate')),
 subject_id TEXT NOT NULL,
 subject_version BIGINT NOT NULL CHECK(subject_version BETWEEN 1 AND 9007199254740991),
 evidence_id TEXT NOT NULL,
 metric_subject_id TEXT GENERATED ALWAYS AS (CASE WHEN subject_kind='metric' THEN subject_id END) STORED,
 concept_subject_id TEXT GENERATED ALWAYS AS (CASE WHEN subject_kind='concept' THEN subject_id END) STORED,
 relationship_subject_id TEXT GENERATED ALWAYS AS (CASE WHEN subject_kind='relationship' THEN subject_id END) STORED,
 baseline_subject_id TEXT GENERATED ALWAYS AS (CASE WHEN subject_kind='baseline' THEN subject_id END) STORED,
 candidate_subject_id TEXT GENERATED ALWAYS AS (CASE WHEN subject_kind='candidate' THEN subject_id END) STORED,
 PRIMARY KEY(tenant_id,subject_kind,subject_id,subject_version,evidence_id),
 FOREIGN KEY(tenant_id,evidence_id) REFERENCES context_evidence(tenant_id,evidence_id),
 FOREIGN KEY(tenant_id,metric_subject_id,subject_version) REFERENCES metric_versions(tenant_id,metric_id,version),
 FOREIGN KEY(tenant_id,concept_subject_id,subject_version) REFERENCES context_concept_versions(tenant_id,concept_id,version),
 FOREIGN KEY(tenant_id,relationship_subject_id,subject_version) REFERENCES context_relationship_versions(tenant_id,relationship_id,version),
 FOREIGN KEY(tenant_id,baseline_subject_id,subject_version) REFERENCES context_baselines(tenant_id,baseline_id,version),
 FOREIGN KEY(tenant_id,candidate_subject_id,subject_version) REFERENCES context_candidate_versions(tenant_id,candidate_id,version)
);
CREATE TABLE IF NOT EXISTS context_metric_bindings (
 tenant_id BIGINT NOT NULL,
 metric_id TEXT NOT NULL,
 metric_version BIGINT NOT NULL,
 candidate_id TEXT NOT NULL,
 candidate_version BIGINT NOT NULL,
 release_id TEXT NOT NULL,
 PRIMARY KEY(tenant_id,metric_id,metric_version),
 FOREIGN KEY(tenant_id,metric_id,metric_version) REFERENCES metric_versions(tenant_id,metric_id,version),
 FOREIGN KEY(tenant_id,candidate_id,candidate_version) REFERENCES context_candidate_versions(tenant_id,candidate_id,version),
 FOREIGN KEY(tenant_id,release_id,candidate_id) REFERENCES context_release_members(tenant_id,release_id,candidate_id)
);
CREATE OR REPLACE FUNCTION require_context_candidate_team() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE target_team TEXT;
BEGIN
 CASE NEW.target_kind
 WHEN 'metric' THEN SELECT team_id INTO STRICT target_team FROM metric_catalogue WHERE tenant_id=NEW.tenant_id AND metric_id=NEW.target_id;
 WHEN 'concept' THEN SELECT team_id INTO STRICT target_team FROM context_concepts WHERE tenant_id=NEW.tenant_id AND concept_id=NEW.target_id;
 WHEN 'relationship' THEN SELECT team_id INTO STRICT target_team FROM context_relationships WHERE tenant_id=NEW.tenant_id AND relationship_id=NEW.target_id;
 WHEN 'baseline' THEN SELECT team_id INTO STRICT target_team FROM context_baselines WHERE tenant_id=NEW.tenant_id AND baseline_id=NEW.target_id;
 ELSE RAISE EXCEPTION 'unknown context candidate target' USING ERRCODE='23514';
 END CASE;
 IF target_team IS NOT NULL AND target_team<>NEW.team_id THEN
  RAISE EXCEPTION 'candidate and target must have the same team' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS context_candidate_team ON context_candidates;
CREATE TRIGGER context_candidate_team BEFORE INSERT ON context_candidates FOR EACH ROW EXECUTE FUNCTION require_context_candidate_team();

CREATE OR REPLACE FUNCTION require_current_context_decision() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NEW.candidate_version IS DISTINCT FROM (SELECT max(version) FROM context_candidate_versions WHERE tenant_id=NEW.tenant_id AND candidate_id=NEW.candidate_id) THEN
  RAISE EXCEPTION 'decision must bind the latest proposed candidate version' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS context_decision_current ON context_decisions;
CREATE TRIGGER context_decision_current BEFORE INSERT ON context_decisions FOR EACH ROW EXECUTE FUNCTION require_current_context_decision();

CREATE OR REPLACE FUNCTION require_context_baseline_reference() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NEW.metric_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM metric_catalogue WHERE tenant_id=NEW.tenant_id AND metric_id=NEW.metric_id AND team_id=NEW.team_id) THEN
  RAISE EXCEPTION 'baseline and metric must have the same team' USING ERRCODE='23514';
 END IF;
 IF NEW.origin='warehouse_observation' AND NOT EXISTS(SELECT 1 FROM gateway_query_observations
  WHERE tenant_id=NEW.tenant_id AND run_id=NEW.query_run_id AND query_number=NEW.query_number AND sequence=NEW.query_sequence AND digest=NEW.query_digest
  AND result_hash IS NOT NULL AND receipt->>'action'='results' AND receipt->'receipt'->>'state'='succeeded') THEN
  RAISE EXCEPTION 'warehouse baseline must reference a successful result' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS context_baseline_reference ON context_baselines;
CREATE TRIGGER context_baseline_reference BEFORE INSERT ON context_baselines FOR EACH ROW EXECUTE FUNCTION require_context_baseline_reference();

CREATE OR REPLACE FUNCTION require_context_review_aggregate_transaction() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE parent_xid xid;
BEGIN
 IF TG_TABLE_NAME='context_release_members' THEN
  SELECT xmin INTO STRICT parent_xid FROM context_releases WHERE tenant_id=NEW.tenant_id AND release_id=NEW.release_id;
 ELSE
  CASE NEW.subject_kind
  WHEN 'metric' THEN SELECT xmin INTO STRICT parent_xid FROM metric_versions WHERE tenant_id=NEW.tenant_id AND metric_id=NEW.subject_id AND version=NEW.subject_version;
  WHEN 'concept' THEN SELECT xmin INTO STRICT parent_xid FROM context_concept_versions WHERE tenant_id=NEW.tenant_id AND concept_id=NEW.subject_id AND version=NEW.subject_version;
  WHEN 'relationship' THEN SELECT xmin INTO STRICT parent_xid FROM context_relationship_versions WHERE tenant_id=NEW.tenant_id AND relationship_id=NEW.subject_id AND version=NEW.subject_version;
  WHEN 'baseline' THEN SELECT xmin INTO STRICT parent_xid FROM context_baselines WHERE tenant_id=NEW.tenant_id AND baseline_id=NEW.subject_id AND version=NEW.subject_version;
  WHEN 'candidate' THEN SELECT xmin INTO STRICT parent_xid FROM context_candidate_versions WHERE tenant_id=NEW.tenant_id AND candidate_id=NEW.subject_id AND version=NEW.subject_version;
  ELSE RAISE EXCEPTION 'unknown context provenance subject' USING ERRCODE='23514';
  END CASE;
 END IF;
 IF parent_xid<>pg_current_xact_id()::xid THEN
  RAISE EXCEPTION 'context aggregate rows must be inserted with their version' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS context_release_member_transaction ON context_release_members;
CREATE TRIGGER context_release_member_transaction BEFORE INSERT ON context_release_members FOR EACH ROW EXECUTE FUNCTION require_context_review_aggregate_transaction();
DROP TRIGGER IF EXISTS context_provenance_transaction ON context_provenance;
CREATE TRIGGER context_provenance_transaction BEFORE INSERT ON context_provenance FOR EACH ROW EXECUTE FUNCTION require_context_review_aggregate_transaction();

CREATE OR REPLACE FUNCTION require_context_baseline_provenance() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM context_provenance WHERE tenant_id=NEW.tenant_id AND subject_kind='baseline' AND subject_id=NEW.baseline_id AND subject_version=NEW.version) THEN
  RAISE EXCEPTION 'baseline requires source evidence' USING ERRCODE='23514';
 END IF;
 RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS context_baseline_provenance ON context_baselines;
CREATE CONSTRAINT TRIGGER context_baseline_provenance AFTER INSERT ON context_baselines DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_context_baseline_provenance();

CREATE OR REPLACE FUNCTION require_context_release_head_advance() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE selected context_releases%ROWTYPE; selected_xid xid;
BEGIN
 SELECT * INTO STRICT selected FROM context_releases WHERE tenant_id=NEW.tenant_id AND release_id=NEW.release_id;
 SELECT xmin INTO STRICT selected_xid FROM context_releases WHERE tenant_id=NEW.tenant_id AND release_id=NEW.release_id;
 IF selected.team_id<>NEW.team_id OR selected_xid<>pg_current_xact_id()::xid THEN
  RAISE EXCEPTION 'release head must advance with its new release' USING ERRCODE='23514';
 END IF;
 IF TG_OP='INSERT' THEN
  IF NEW.generation<>1 OR selected.previous_release_id IS NOT NULL THEN
   RAISE EXCEPTION 'first release head must start at generation one' USING ERRCODE='23514';
  END IF;
 ELSE
  IF ROW(NEW.tenant_id,NEW.team_id) IS DISTINCT FROM ROW(OLD.tenant_id,OLD.team_id) OR NEW.generation<>OLD.generation+1 OR selected.previous_release_id IS DISTINCT FROM OLD.release_id THEN
   RAISE EXCEPTION 'release head must follow its previous generation' USING ERRCODE='23514';
  END IF;
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS context_release_head_advance ON context_release_heads;
CREATE TRIGGER context_release_head_advance BEFORE INSERT OR UPDATE ON context_release_heads FOR EACH ROW EXECUTE FUNCTION require_context_release_head_advance();
DROP TRIGGER IF EXISTS context_release_head_delete ON context_release_heads;
CREATE TRIGGER context_release_head_delete BEFORE DELETE ON context_release_heads FOR EACH ROW EXECUTE FUNCTION refuse_context_history_change();

CREATE OR REPLACE FUNCTION require_context_metric_binding() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM context_release_members m
  JOIN context_candidate_versions c ON c.tenant_id=m.tenant_id AND c.candidate_id=m.candidate_id AND c.version=m.candidate_version AND c.digest=m.candidate_digest
  JOIN context_decisions d ON d.tenant_id=m.tenant_id AND d.decision_id=m.decision_id
  JOIN metric_reviews r ON r.tenant_id=c.tenant_id AND r.metric_id=c.target_id AND r.version=c.target_version
  WHERE m.tenant_id=NEW.tenant_id AND m.release_id=NEW.release_id AND m.candidate_id=NEW.candidate_id AND m.candidate_version=NEW.candidate_version
  AND c.target_kind='metric' AND c.target_id=NEW.metric_id AND c.target_version=NEW.metric_version
  AND d.decision='approved' AND r.decision='approved' AND r.reviewed_by=d.decided_by AND r.reviewer_realm_id=d.decided_realm_id AND r.reviewed_at=d.decided_at AND r.reason=d.reason) THEN
  RAISE EXCEPTION 'metric binding must preserve its exact approved member and reviewer' USING ERRCODE='23514';
 END IF;
 RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS context_metric_binding_exact ON context_metric_bindings;
CREATE CONSTRAINT TRIGGER context_metric_binding_exact AFTER INSERT ON context_metric_bindings DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_context_metric_binding();

CREATE OR REPLACE FUNCTION require_context_release_complete() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE selected context_releases%ROWTYPE;
BEGIN
 SELECT * INTO STRICT selected FROM context_releases WHERE tenant_id=NEW.tenant_id AND release_id=NEW.release_id;
 IF NOT EXISTS(SELECT 1 FROM context_release_heads WHERE tenant_id=selected.tenant_id AND team_id=selected.team_id AND release_id=selected.release_id) THEN
  RAISE EXCEPTION 'new release must publish its head in the same transaction' USING ERRCODE='23514';
 END IF;
 IF EXISTS(SELECT 1 FROM context_release_members m
  JOIN context_candidates c ON c.tenant_id=m.tenant_id AND c.candidate_id=m.candidate_id
  JOIN context_decisions d ON d.tenant_id=m.tenant_id AND d.decision_id=m.decision_id
  WHERE m.tenant_id=selected.tenant_id AND m.release_id=selected.release_id AND (c.team_id<>selected.team_id OR d.decision<>'approved'
   OR EXISTS(SELECT 1 FROM context_decisions newer WHERE newer.tenant_id=m.tenant_id AND newer.candidate_id=m.candidate_id AND newer.candidate_version>m.candidate_version AND newer.decision='approved'))) THEN
  RAISE EXCEPTION 'release members must be the applicable approved versions in its team' USING ERRCODE='23514';
 END IF;
 IF EXISTS(SELECT 1 FROM context_release_members m JOIN context_candidate_versions c ON c.tenant_id=m.tenant_id AND c.candidate_id=m.candidate_id AND c.version=m.candidate_version
  WHERE m.tenant_id=selected.tenant_id AND m.release_id=selected.release_id AND c.target_kind='metric' AND (
   NOT EXISTS(SELECT 1 FROM context_metric_bindings b JOIN context_candidate_versions original ON original.tenant_id=b.tenant_id AND original.candidate_id=b.candidate_id AND original.version=b.candidate_version WHERE b.tenant_id=c.tenant_id AND b.metric_id=c.target_id AND b.metric_version=c.target_version AND b.candidate_id=c.candidate_id AND original.target_kind='metric' AND original.target_id=c.target_id AND original.target_version=c.target_version)
   OR NOT EXISTS(SELECT 1 FROM metric_catalogue a WHERE a.tenant_id=c.tenant_id AND a.metric_id=c.target_id AND a.approved_version=c.target_version))) THEN
  RAISE EXCEPTION 'release metric members must project into the metric approval pointer' USING ERRCODE='23514';
 END IF;
 RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS context_release_complete ON context_releases;
CREATE CONSTRAINT TRIGGER context_release_complete AFTER INSERT ON context_releases DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_context_release_complete();

DO $$ DECLARE name TEXT; BEGIN
 FOREACH name IN ARRAY ARRAY['context_baselines','context_candidates','context_candidate_versions','context_decisions','context_releases','context_release_members','context_provenance','context_metric_bindings'] LOOP
  EXECUTE format('DROP TRIGGER IF EXISTS context_history_immutable ON %I',name);
  EXECUTE format('CREATE TRIGGER context_history_immutable BEFORE UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION refuse_context_history_change()',name);
 END LOOP;
END $$;
GRANT SELECT,INSERT ON context_baselines,context_candidates,context_candidate_versions,context_decisions,context_releases,context_release_members,context_provenance,context_metric_bindings TO app_role;
GRANT SELECT,INSERT,UPDATE ON context_release_heads TO app_role;

CREATE OR REPLACE FUNCTION require_context_metric_review_release() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE target_version BIGINT;
BEGIN
 IF TG_TABLE_NAME='metric_reviews' THEN
  target_version:=NEW.version;
 ELSE
  target_version:=NEW.approved_version;
  IF TG_OP='UPDATE' AND NEW.approved_version IS NOT DISTINCT FROM OLD.approved_version THEN RETURN NULL; END IF;
 END IF;
 IF target_version IS NOT NULL AND EXISTS(SELECT 1 FROM context_candidates WHERE tenant_id=NEW.tenant_id AND target_kind='metric' AND target_id=NEW.metric_id)
 AND NOT EXISTS(SELECT 1 FROM context_metric_bindings WHERE tenant_id=NEW.tenant_id AND metric_id=NEW.metric_id AND metric_version=target_version) THEN
  RAISE EXCEPTION 'candidate-bound metric approval requires its context release binding' USING ERRCODE='23514';
 END IF;
 RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS context_metric_review_release ON metric_reviews;
CREATE CONSTRAINT TRIGGER context_metric_review_release AFTER INSERT ON metric_reviews DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_context_metric_review_release();
DROP TRIGGER IF EXISTS context_metric_approval_release ON metric_catalogue;
CREATE CONSTRAINT TRIGGER context_metric_approval_release AFTER INSERT OR UPDATE ON metric_catalogue DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_context_metric_review_release();
