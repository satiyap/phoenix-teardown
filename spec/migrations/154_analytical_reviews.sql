CREATE TABLE IF NOT EXISTS analytics_review_requests (
 tenant_id BIGINT NOT NULL,
 review_id TEXT NOT NULL CHECK(review_id ~ '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,199}$'),
 run_id TEXT NOT NULL,
 sequence BIGINT NOT NULL CHECK(sequence BETWEEN 1 AND 9007199254740991),
 artifact_id TEXT NOT NULL,
 artifact_hash TEXT NOT NULL CHECK(artifact_hash ~ '^[0-9a-f]{64}$'),
 team_id TEXT NOT NULL,
 requested_by TEXT NOT NULL,
 requested_realm_id TEXT NOT NULL REFERENCES ory_realms(realm_id),
 requested_display_name TEXT NOT NULL,
 reason TEXT NOT NULL CHECK(octet_length(reason)<=2000),
 idempotency_key TEXT NOT NULL CHECK(length(btrim(idempotency_key)) BETWEEN 1 AND 200),
 intent_digest TEXT NOT NULL CHECK(intent_digest ~ '^[0-9a-f]{64}$'),
 requested_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,review_id),
 UNIQUE(tenant_id,run_id,sequence),
 UNIQUE(tenant_id,requested_realm_id,requested_by,idempotency_key),
 FOREIGN KEY(tenant_id,run_id,artifact_id) REFERENCES workflow_artifacts(tenant_id,run_id,artifact_id),
 FOREIGN KEY(tenant_id,team_id) REFERENCES teams(tenant_id,team_id),
 FOREIGN KEY(tenant_id,requested_by) REFERENCES principals(tenant_id,principal_id)
);
CREATE TABLE IF NOT EXISTS analytics_review_decisions (
 tenant_id BIGINT NOT NULL,
 decision_id TEXT NOT NULL,
 review_id TEXT NOT NULL,
 decision TEXT NOT NULL CHECK(decision IN ('approved','rejected')),
 reason TEXT NOT NULL CHECK(length(btrim(reason))>0 AND octet_length(reason)<=2000),
 decided_by TEXT NOT NULL,
 decided_realm_id TEXT NOT NULL REFERENCES ory_realms(realm_id),
 decided_display_name TEXT NOT NULL,
 steward_policy TEXT NOT NULL CHECK(steward_policy IN ('tenant_admin_default','team_stewards')),
 evidence_max_age_seconds BIGINT NOT NULL CHECK(evidence_max_age_seconds BETWEEN 0 AND 604800),
 CHECK(decision<>'approved' OR evidence_max_age_seconds>0),
 decided_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,decision_id),
 UNIQUE(tenant_id,review_id),
 UNIQUE(tenant_id,decision_id,review_id),
 FOREIGN KEY(tenant_id,review_id) REFERENCES analytics_review_requests(tenant_id,review_id),
 FOREIGN KEY(tenant_id,decided_by) REFERENCES principals(tenant_id,principal_id)
);
CREATE TABLE IF NOT EXISTS analytics_review_withdrawals (
 tenant_id BIGINT NOT NULL,
 withdrawal_id TEXT NOT NULL,
 review_id TEXT NOT NULL,
 decision_id TEXT NOT NULL,
 reason TEXT NOT NULL CHECK(length(btrim(reason))>0 AND octet_length(reason)<=2000),
 withdrawn_by TEXT NOT NULL,
 withdrawn_realm_id TEXT NOT NULL REFERENCES ory_realms(realm_id),
 withdrawn_display_name TEXT NOT NULL,
 authority TEXT NOT NULL CHECK(authority IN ('tenant_admin_default','team_stewards','original_reviewer')),
 withdrawn_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,withdrawal_id),
 UNIQUE(tenant_id,review_id),
 FOREIGN KEY(tenant_id,decision_id,review_id) REFERENCES analytics_review_decisions(tenant_id,decision_id,review_id),
 FOREIGN KEY(tenant_id,withdrawn_by) REFERENCES principals(tenant_id,principal_id)
);
CREATE OR REPLACE FUNCTION require_analytical_review_subject() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE prior_sequence BIGINT; prior_decision TEXT; prior_withdrawal TEXT;
BEGIN
 PERFORM tenant_id FROM tenants WHERE tenant_id=NEW.tenant_id FOR NO KEY UPDATE;
 SELECT r.sequence,d.decision,w.withdrawal_id INTO prior_sequence,prior_decision,prior_withdrawal
 FROM analytics_review_requests r
 LEFT JOIN analytics_review_decisions d ON d.tenant_id=r.tenant_id AND d.review_id=r.review_id
 LEFT JOIN analytics_review_withdrawals w ON w.tenant_id=d.tenant_id AND w.decision_id=d.decision_id
 WHERE r.tenant_id=NEW.tenant_id AND r.run_id=NEW.run_id ORDER BY r.sequence DESC LIMIT 1;
 IF NEW.sequence<>COALESCE(prior_sequence,0)+1 OR (prior_sequence IS NOT NULL AND (prior_decision IS NULL OR (prior_decision='approved' AND prior_withdrawal IS NULL))) THEN
  RAISE EXCEPTION 'analysis review must follow terminal history' USING ERRCODE='23514';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM workflow_executions w JOIN runs r USING(tenant_id,run_id)
 JOIN workflow_artifacts a ON a.tenant_id=w.tenant_id AND a.run_id=w.run_id AND a.artifact_id=w.final_artifact_id
 WHERE w.tenant_id=NEW.tenant_id AND w.run_id=NEW.run_id AND w.descriptor->>'workflow_type'='analytics-query/v2'
 AND r.state='succeeded' AND r.team_id=NEW.team_id AND a.artifact_id=NEW.artifact_id AND a.sha256=NEW.artifact_hash) THEN
  RAISE EXCEPTION 'analysis review must bind its exact published subject' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS analytical_review_subject ON analytics_review_requests;
CREATE TRIGGER analytical_review_subject BEFORE INSERT ON analytics_review_requests FOR EACH ROW EXECUTE FUNCTION require_analytical_review_subject();
CREATE OR REPLACE FUNCTION require_analytical_review_withdrawal() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM analytics_review_decisions WHERE tenant_id=NEW.tenant_id AND decision_id=NEW.decision_id AND review_id=NEW.review_id AND decision='approved') THEN
  RAISE EXCEPTION 'only an endorsement can be withdrawn' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS analytical_review_withdrawal ON analytics_review_withdrawals;
CREATE TRIGGER analytical_review_withdrawal BEFORE INSERT ON analytics_review_withdrawals FOR EACH ROW EXECUTE FUNCTION require_analytical_review_withdrawal();
CREATE OR REPLACE FUNCTION refuse_analytical_review_rewrite() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 RAISE EXCEPTION 'analysis review history is immutable' USING ERRCODE='23514';
END $$;
DO $$ DECLARE name TEXT; BEGIN
 FOREACH name IN ARRAY ARRAY['analytics_review_requests','analytics_review_decisions','analytics_review_withdrawals'] LOOP
  EXECUTE format('DROP TRIGGER IF EXISTS analytical_review_immutable ON %I',name);
  EXECUTE format('CREATE TRIGGER analytical_review_immutable BEFORE UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION refuse_analytical_review_rewrite()',name);
 END LOOP;
END $$;
GRANT SELECT,INSERT ON analytics_review_requests,analytics_review_decisions,analytics_review_withdrawals TO app_role;
