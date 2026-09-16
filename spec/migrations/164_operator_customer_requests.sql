-- Preserve browser provisioning intent even when execution stops before realm association.
CREATE TABLE IF NOT EXISTS operator_customer_requests (
    request_id TEXT PRIMARY KEY,
    tenant_id BIGINT NOT NULL UNIQUE REFERENCES tenants (tenant_id),
    realm_id TEXT NOT NULL,
    identity_id TEXT NOT NULL,
    principal_id TEXT NOT NULL,
    intent_hash TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    FOREIGN KEY (realm_id, identity_id) REFERENCES ory_identity_links (realm_id, identity_id)
);
GRANT SELECT,INSERT ON operator_customer_requests TO app_role;
