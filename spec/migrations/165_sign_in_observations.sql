-- Session timestamps come from the sign-in service, not membership creation or API access time.
CREATE TABLE IF NOT EXISTS sign_in_observations (
 realm_id TEXT NOT NULL,
 session_digest TEXT NOT NULL,
 identity_id TEXT NOT NULL,
 authenticated_at TIMESTAMPTZ NOT NULL,
 first_observed_at TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp(),
 assurance TEXT NOT NULL,
 methods TEXT NOT NULL,
 device TEXT NOT NULL,
 PRIMARY KEY(realm_id,session_digest),
 FOREIGN KEY(realm_id,identity_id) REFERENCES ory_identity_links(realm_id,identity_id)
);
CREATE INDEX IF NOT EXISTS sign_in_observations_account ON sign_in_observations(realm_id,identity_id,authenticated_at DESC);
GRANT SELECT,INSERT,UPDATE ON sign_in_observations TO app_role;
