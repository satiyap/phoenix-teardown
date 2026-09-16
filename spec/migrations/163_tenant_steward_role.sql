-- Add tenant stewardship without promoting or rewriting existing memberships.
ALTER TABLE ory_identity_memberships DROP CONSTRAINT IF EXISTS ory_identity_memberships_tenant_role_check;
ALTER TABLE ory_identity_memberships ADD CONSTRAINT ory_identity_memberships_tenant_role_check CHECK (tenant_role IN ('member','steward','admin'));
ALTER TABLE ory_enrollments DROP CONSTRAINT IF EXISTS ory_enrollments_tenant_role_check;
ALTER TABLE ory_enrollments ADD CONSTRAINT ory_enrollments_tenant_role_check CHECK (tenant_role IN ('member','steward','admin'));
ALTER TABLE analytics_review_decisions DROP CONSTRAINT IF EXISTS analytics_review_decisions_steward_policy_check;
ALTER TABLE analytics_review_decisions ADD CONSTRAINT analytics_review_decisions_steward_policy_check CHECK(steward_policy IN ('tenant_admin_default','team_stewards','tenant_stewards','tenant_admin'));
ALTER TABLE analytics_review_withdrawals DROP CONSTRAINT IF EXISTS analytics_review_withdrawals_authority_check;
ALTER TABLE analytics_review_withdrawals ADD CONSTRAINT analytics_review_withdrawals_authority_check CHECK(authority IN ('tenant_admin_default','team_stewards','tenant_stewards','tenant_admin','original_reviewer'));
ALTER TABLE warehouse_source_lineage DROP CONSTRAINT IF EXISTS warehouse_source_lineage_steward_policy_check;
ALTER TABLE warehouse_source_lineage ADD CONSTRAINT warehouse_source_lineage_steward_policy_check CHECK(steward_policy IN ('tenant_admin_default','team_stewards','tenant_stewards','tenant_admin'));
