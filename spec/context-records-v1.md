# Analytics-1 canonical context records

Contract: `phoenix-context/v1`. Owner: #124; OKF adapter: #125. This freezes the
record model before its migrations. It specifies required behavior, not completed
implementation. The metric catalogue and migration 133 remain authoritative for
their existing records.

The [base-calculation and derivation contract](analytics-derivation-v1.md) extends
metric/computation candidates to exact proposed base SQL, approved dimensions and
values, time/grain rules and additivity. Candidate decisions bind that entire metric
version. Generated analysis SQL is a workflow proposal, not a new canonical approval;
its deterministic assessment and any later human endorsement retain separate evidence.

## Storage and identity

Canonical records live in the context slice's Postgres store. Payloads reuse the
existing sealing and Postgres storage mechanism in context-owned tables. Workflow
artifacts retain their current envelope, run ownership, media types and limits;
context imports do not create pretend workflow runs to hold files. Neither a
content hash nor an artifact ID grants read access.

All keys and foreign keys include `tenant_id`. IDs are opaque ASCII identifiers of
1–200 characters, starting with an alphanumeric character and continuing with
alphanumerics, `_`, `.`, `:` or `-`. Tenant and version numbers are positive
JS-safe integers. Hashes are lowercase SHA-256 hex. Timestamps are instants with
explicit offsets; stored instants use UTC. Exact numeric observations are strings.

Every version is immutable. UPDATE and DELETE of version, evidence, decision,
release, provenance-link and artifact rows are refused. Identity rows keep their
original scope. Mutable heads are projections advanced with expected-version
checks under the existing tenant-first authority lock. Search indexes are
rebuildable projections and never allocate canonical IDs.

`audit` below expands to `created_by TEXT`, `created_realm_id TEXT NULL`, and
`created_at TIMESTAMPTZ`. The principal must belong to the tenant. Human mutations
require the current enrolled identity and a realm; migration/system writers use
the actual system principal with a null realm. A source's claimed author remains
source metadata, never the authenticated creation actor. Generated proposals also
record the exact producing workflow run and artifact; initiation by a human does not make
model-written content human-authored.

`validity` expands to nullable `valid_from TIMESTAMPTZ` and `valid_until TIMESTAMPTZ`,
with `valid_until > valid_from` when both exist. Neither arrival time nor a newer
source timestamp fills missing business validity or displaces a reviewed version.

## Frozen tables

Every row includes `tenant_id BIGINT`. `?` means SQL NULL is allowed; arrays and JSON
objects are otherwise explicit, including empty ones. Foreign references below
are same-tenant composite foreign keys, not unverified JSON IDs.

| Table | Key after tenant | Other columns |
|---|---|---|
| `context_artifacts` | `artifact_id TEXT` | `sha256 TEXT`, `size_bytes BIGINT`, `media_type TEXT`, `sealed_bytes BYTEA`, `created_at TIMESTAMPTZ` |
| `context_sources` | `source_id TEXT` | `scope_kind TEXT`, `team_id TEXT?`, `source_kind TEXT`, `source_uri TEXT?`, `audit` |
| `context_source_revisions` | `source_id TEXT, version BIGINT` | `digest TEXT`, `archive_artifact_id TEXT?`, `upstream_revision TEXT?`, `source_updated_at TIMESTAMPTZ?`, `observed_at TIMESTAMPTZ`, `supersedes_version BIGINT?`, `metadata JSONB`, `legacy_package_digest TEXT?`, `validity`, `audit` |
| `context_source_files` | `source_id TEXT, source_version BIGINT, path TEXT` | `artifact_id TEXT?`, `declared_sha256 TEXT?`, `declared_size BIGINT?`, `media_type TEXT?` |
| `context_source_acl_versions` | `source_id TEXT, version BIGINT` | `digest TEXT`, `state TEXT`, `reason TEXT`, `audit` |
| `context_source_acl_entries` | `source_id TEXT, acl_version BIGINT, ordinal INTEGER` | `team_id TEXT?`, `principal_id TEXT?` |
| `context_evidence` | `evidence_id TEXT` | `source_id TEXT`, `source_version BIGINT`, `path TEXT`, `locator_kind TEXT`, `byte_start BIGINT?`, `byte_end BIGINT?`, `line_start BIGINT?`, `line_end BIGINT?`, `json_pointer TEXT?`, `quote_sha256 TEXT?`, `external_resource TEXT?`, `external_assertion JSONB?`, `digest TEXT`, `audit` |
| `context_concepts` | `concept_id TEXT` | `team_id TEXT?`, `source_id TEXT`, `source_path TEXT`, `audit` |
| `context_concept_versions` | `concept_id TEXT, version BIGINT` | `digest TEXT`, `source_id TEXT`, `source_version BIGINT`, `type_name TEXT`, `title TEXT?`, `document_artifact_id TEXT?`, `metadata JSONB`, `supersedes_version BIGINT?`, `validity`, `audit` |
| `context_relationships` | `relationship_id TEXT` | `team_id TEXT?`, `from_concept_id TEXT`, `predicate TEXT`, `audit` |
| `context_relationship_versions` | `relationship_id TEXT, version BIGINT` | `digest TEXT`, `from_concept_id TEXT`, `from_version BIGINT`, `to_concept_id TEXT?`, `to_version BIGINT?`, `target_locator TEXT?`, `supersedes_version BIGINT?`, `validity`, `audit` |
| `context_baselines` | `baseline_id TEXT, version BIGINT` | `team_id TEXT`, `metric_id TEXT?`, `metric_version BIGINT?`, `value_type TEXT`, `value TEXT?`, `units TEXT?`, `period_start TEXT?`, `period_end TEXT?`, `timezone TEXT?`, `population JSONB`, `observed_at TIMESTAMPTZ?`, `origin TEXT`, `query_run_id TEXT?`, `query_number INTEGER?`, `query_sequence BIGINT?`, `query_digest TEXT?`, `result_pointer TEXT?`, `digest TEXT`, `audit` |
| `context_candidates` | `candidate_id TEXT` | `team_id TEXT`, `target_kind TEXT`, `target_id TEXT`, `target_fks`, `audit` |
| `context_candidate_versions` | `candidate_id TEXT, version BIGINT` | `digest TEXT`, `target_kind TEXT`, `target_id TEXT`, `target_version BIGINT`, `target_fks`, `origin TEXT`, `producer_run_id TEXT?`, `producer_artifact_id TEXT?`, `supersedes_version BIGINT?`, `diagnostics JSONB`, `audit` |
| `context_decisions` | `decision_id TEXT` | `candidate_id TEXT`, `candidate_version BIGINT`, `candidate_digest TEXT`, `decision TEXT`, `reason TEXT`, `decided_by TEXT`, `decided_realm_id TEXT`, `decided_at TIMESTAMPTZ` |
| `context_releases` | `release_id TEXT` | `team_id TEXT`, `digest TEXT`, `previous_release_id TEXT?`, `diagnostics JSONB`, `audit` |
| `context_release_members` | `release_id TEXT, candidate_id TEXT` | `candidate_version BIGINT`, `candidate_digest TEXT`, `decision_id TEXT` |
| `context_release_heads` | `team_id TEXT` | `release_id TEXT`, `generation BIGINT` |
| `context_provenance` | `subject_kind TEXT, subject_id TEXT, subject_version BIGINT, evidence_id TEXT` | `subject_fks` |
| `context_metric_bindings` | `metric_id TEXT, metric_version BIGINT` | `candidate_id TEXT`, `candidate_version BIGINT`, `release_id TEXT` |
| `context_legacy_mappings` | `package_digest TEXT, path TEXT` | `source_id TEXT`, `source_version BIGINT`, `concept_id TEXT`, `concept_version BIGINT`, `diagnostics JSONB` |

`target_kind` is `metric`, `concept`, `relationship` or `baseline`. `target_fks`
expands to four nullable TEXT columns named `metric_target_id`, `concept_target_id`,
`relationship_target_id` and `baseline_target_id`. Each is a stored generated column:
`CASE WHEN target_kind = '<kind>' THEN target_id END`. Identity rows have the
corresponding actual composite FK to their target identity; baseline versions are
always 1. Candidate versions repeat kind/ID and have both an FK to the candidate's
unique `(tenant_id,candidate_id,target_kind,target_id)` and four composite target
version FKs using the generated columns and `target_version`. Each recognized kind
therefore has exactly one non-null, checked target. Candidate identities are unique
on `(tenant_id,target_kind,target_id)`. Their team must match the target's team when
the target has one.

`subject_kind` has the same four values plus `candidate`. `subject_fks` expands to
five nullable stored generated TEXT columns `<kind>_subject_id`, each selected by
`subject_kind` as above. Each has a same-tenant FK with `subject_version` to its
actual immutable version table. There is no unchecked polymorphic reference.

Source files and evidence reference the exact source revision and path. Concept
versions reference their identity's source ID and source revision; this needs a
repeated `source_id TEXT` column, an FK to the identity's unique
`(tenant_id,concept_id,source_id)`, and an FK to `(tenant_id,source_id,version)`.
Relationship versions similarly repeat `from_concept_id TEXT` with an FK to their
identity, then bind `(tenant_id,from_concept_id,from_version)`; target ID/version are
both null or both populated. Unresolved targets have a nonempty `target_locator`.
Resolved targets may retain the original locator without inferring more semantics.

`producer_run_id` and `producer_artifact_id` are both populated exactly when origin
is `generated`, and form an FK to the unchanged `workflow_artifacts` key. Other
origins are `imported` and `human`. A generated source is a new `phoenix_draft`
source/revision with its own bytes; it does not add a supposedly observed page to
the customer's immutable uploaded archive. Provenance points from the proposed
version to the actual source evidence. Missing team pages or templates can therefore
be proposed without claiming that the customer supplied them.

Concept identity is unique per source/path. Renaming a metric does not change its
existing metric ID. A source path rename is an explicit identity mapping; matching
prose or hashes does not infer that two differently named concepts are the same.
Relationships preserve the exact source version and either an exact known target
version or an unresolved locator. Raw markdown links yield `references`; their
presence does not establish join, causal or metric-equivalence semantics.

## Payloads, evidence and time

Artifact metadata binds exact bytes and media type inside the sealing envelope;
reads verify the envelope, hash and size. Reuse the current 64 MiB package, 10,000
file and 8 MiB per-file technical limits from spec/16. An archive artifact may hold
the bounded whole zip; extracted document artifacts obey the per-file bound. Binary
attachments and empty non-document files remain opaque source artifacts. Imported
executor and attester files never become runtime executable bindings.

`context_source_files.artifact_id` is null only when bytes were not retained, as in
the legacy migration. Declared hash/size then remain claims from the original
manifest, not proof that bytes were recovered. Later recovery creates a new source
revision with verified bytes; it never fills or rewrites an old immutable row.

Evidence always locates the source file that contains the assertion. Locator kinds
are `document`, `bytes`, `lines` and `json_pointer`; exactly the corresponding
coordinates are populated. Byte ranges are zero-based, end-exclusive over original
bytes. Lines are one-based and inclusive. A locator must fit available bytes; when
bytes are missing, its validity remains unknown and a diagnostic is required.
An outbound URL or a scope description can be retained as `external_resource`;
import does not fetch it or pretend that its contents were observed.

Line locators split on LF and retain original CR/LF bytes. A final LF terminates
its line; it does not invent another empty line. Empty documents have no line 1.
JSON pointers use the string form of [RFC 6901](https://www.rfc-editor.org/rfc/rfc6901.html),
with exact Unicode key matching, strict escapes and existing zero-based array
positions. URI fragments and pointers containing NUL are not accepted by this
storage interface; the original content remains citable through document/byte
locators. Ambiguous JSON, missing values and out-of-range coordinates are errors.
JSON quotes preserve the selected value's original numeric spelling and internal
whitespace; enclosing JSON whitespace is excluded. Document quotes include all bytes.

For retained bytes, the writer derives `quote_sha256` from the selected bytes and
refuses a supplied hash that disagrees. Missing bytes leave that hash unknown on
new evidence; a hash claim cannot create an observed quote. Read results expose
`locator_status: matched` or `unavailable`, with an explicit loss diagnostic when
unavailable. A matched locator is not claim verification, imported endorsement or
Phoenix approval. Every read rechecks current source access before returning the
record, quote or a record-specific integrity/conflict error.

Missing observed times, business-valid times, units, metric bindings or values stay
null. Date-only source times retain their original representation in metadata and
remain without an instant unless the source supplies an unambiguous timezone.
Baselines distinguish `external_assertion` from `warehouse_observation`; imported
benchmark values are not demo results, verified query receipts or current watermarks.
An unbound baseline can be inspected but cannot be reused as a compatible measurement.

## Authority, review and publication

New sources use `team` or `tenant` scope. Team uploads are owned by an existing team;
tenant-wide sources require a tenant administrator. ACL entries grant reads to
current team members or exact current principals. They never grant stewardship.
For new sources, an active ACL with no applicable entry is unreadable; a revoked source is
unreadable regardless of historical release membership. Default team-source ACLs
use the owning team and the existing team-read rules. Source ACL changes require
current source-owner stewardship, with the existing administrator-default policy,
and commit with an attributed audit event. Tenant-wide source ACL changes require
a current tenant administrator. Current identity, tenant and realm checks always apply.

Legacy sources use `legacy` scope and delegate publication visibility to the
existing knowledge-package access path for the requested package digest while the
latest canonical ACL is active. Revocation in the canonical ACL also denies legacy
source materialization and evidence reads, including reads for pinned runs. Original
snapshot bytes remain unchanged; a pin is a reference, not a lasting source grant.
The initial legacy ACL adds no new read entries. A digest
is not converted into a tenant-wide grant. Existing historical run reads continue
to use their run reader and immutable pin; canonical adoption does not reinterpret
migration 133 or invent a missing run pin.

Context and artifact reads go through authorized source/evidence/release methods.
A raw archive download requires access to the complete enclosed source set, not
permission to read one member. A release read checks the current source permissions
of its full requested dependency set before returning content. Index candidates
are filtered before model context is assembled, never after generation.

Candidates preserve their producing artifact and evidence. Imported `verified`
signals are external assertions. Decisions are immutable `approved` or `rejected`,
one terminal decision per exact candidate version/digest, with a nonempty reason
of at most 2,000 UTF-8 bytes so it can project into the existing metric review.
Decision submission checks current tenant-steward or tenant-administrator authority and the latest proposed version.
A new unreviewed candidate does not replace an already approved version. Deferral,
information requests and corrective UI workflows remain #129 work; correction can
create a new candidate version without erasing the previous decision.

Publication checks current publisher stewardship, exact approved candidate versions,
and current readable dependency closure under the tenant authority lock. A newer
approval supersedes an older selection; an unreviewed newer draft does not. Members,
provenance, release digest, head advance, metric bindings and audit commit atomically.
The metric catalogue remains the execution-facing definition/calculation store.
Imported candidates project their existing exact metric versions and attributable
review into that catalogue at release publication; they do not establish a second
independent approved-method pointer. Releasing a newer context candidate for an
unchanged exact metric version preserves its original native review and first
metric binding; the new release separately records the newer context decision.
A changed metric version requires its own native review/binding. The existing direct metric-review route must
refuse candidate-bound imports and direct callers to the coordinated context review
path. Otherwise it could activate an import before its release dependencies pass.
Each release is the complete selected context for its team. Omitting a previously
context-published metric clears its active approval pointer, retaining its immutable
method review and binding; independent native metrics are unaffected. Historical
reads expose eligibility separately. Dependency closure includes explicit canonical
references and their provenance; referenced source records do not acquire approval
merely by being dependencies of an approved member.

Legacy adoption retains known package registration actor/time and observed layer
bindings in revision metadata, distinct from the actual migration writer in audit
fields. It keeps original publication facts in `knowledge_layers` and maps
packages/nodes through `context_legacy_mappings`. It creates no context release,
review decision, native metric approval or reviewed release head. Generic legacy
concepts remain readable under the current authorization route with their missing
evidence explicitly shown. A later reviewed release is a new attributed action.

New source revisions and ACL versions allocate monotonic versions under the tenant
lock; the highest version is current. Supersession points to an earlier version of
the same identity. It records history, not priority between conflicting sources.
ACL entries contain exactly one of `team_id` and `principal_id`; entries are unique
within a version by that target, independent of their display ordinal. Source revisions and candidate bodies have unique scoped digests for retry
recovery. ACLs may repeat an earlier content digest after revocation/restoration;
the expected current version identifies the transition and its retry. Identical
current ACL content is a no-op, while restoring earlier content creates a new
immutable version. Digest equality alone must never select a historical ACL as
current. Releases name one team, and their members and prior release must belong
to that team. A release member's decision binds the same candidate version/digest
and is approved. No partially assembled release is visible: deferred constraints
and one transaction enforce closure, head generation and native metric binding.

## Digest domains and idempotency

Use the existing spec/03 NFC + safe-integer canonical JSON profile. Record digests
hash the spec/03 envelope with `kind: context_record`, profile `nfc+intjson/v1`, and
payload `{record_version:"phoenix-context/v1",kind,tenant_id,id,body}`. Register that
new domain in the source contract and implementations before storing its digests.
`kind` is the table name without `context_`; `id` is an object containing that table's
identity key fields except the allocated version. `body` is the table's remaining
columns, excluding `digest`, allocated `version`, generated FK columns and audit
fields. Evidence's `json_pointer` and `external_resource`, relationships'
`target_locator`, and baselines' `result_pointer` digest values are null
when absent, otherwise `{utf8_base64: <base64 of the exact UTF-8 locator>}`. Their
stored/public fields remain strings. This preserves exact selectors and opaque
resources through the NFC canonicalization profile; normalizing a JSON selector
could collapse distinct source keys or result selectors. Include immutable identity scope (`team_id`, source ID or relationship
origin as applicable). Encode nullable fields explicitly. Timestamps normalize to
UTC RFC3339 with microsecond precision before hashing. Reject non-exact instant
conversion; keep source representations as metadata with diagnostics rather than
silently rounding them. Version numbers on references
and `supersedes_version` remain in the body; only the new row's allocated version is
excluded. A repeated semantic body recovers the existing row and its audit actor/time.

For aggregates, source revisions additionally include their path-sorted source-file
rows; ACL versions include entries sorted by kind/ID without display ordinals;
candidate versions include the sorted evidence IDs as `provenance_evidence` and
the immutable `target_digest`; releases include their sorted complete `members`
and `provenance` arrays. These arrays are explicit even when empty. Evidence IDs bind immutable,
checked evidence digests. Construction of these aggregates and their rows is atomic.
Provenance links are inserted in the same transaction as their subject version,
and release members in the same transaction as their release. Later evidence
requires a new proposed version rather than changing a published digest closure.
Server audit time is retained separately and does not turn an identical retry into
a new version.
Artifact hashes continue to hash raw bytes. Release member and provenance sets are
sorted by typed scoped identity before hashing; ordinary source arrays preserve order.

Human/generated proposals use server-created IDs and scoped idempotency records.
Legacy IDs are deterministic: SHA-256 of `phoenix.context-legacy-id/v1\n` plus the
canonical JSON array `[tenant_id, kind, package_digest, path]`, prefixed by `ctx_`.
The empty path names the source; a node path names its concept.
For a legacy relationship, the path argument is the canonical JSON array
`[from_path,to_path,legacy_edge_kind]` serialized as a string. A search rebuild
cannot change that mapping. Known legacy package digests and run-resolution digests
are preserved under their original algorithms, not recalculated in the new domain.

## Frozen migration fixture and acceptance

`contracts/legacy-context-fixture.json` supplies a real legacy manifest shape, exact
raw document bytes, an immutable run knowledge snapshot and expected original
digests. One document's bytes are deliberately unavailable to migration. It includes
two teams, a forbidden tenant, publication withdrawal, two conflicting proposed
definitions, a changed effective date and a source revocation sequence.

The migration must retain both versions and original pins; produce deterministic
source/concept mappings; preserve the known registration actor/time; report absent
original archive, source revision, verification and missing document bytes; and create
no Phoenix review from source sign-offs. Repetition and index rebuild keep IDs stable.
Current team/source withdrawal must deny new reads even when the old record is pinned.
The fixture is a contract input until migration tests execute it against Postgres;
validating its hashes alone is not migration acceptance. The platform fixture test
checks the original algorithms before migration code is introduced.

## Field constraints

`source_kind` is `okf_zip`, `legacy_package` or `phoenix_draft` in this release.
Team scope requires `team_id`; tenant scope requires it to be null. Legacy scope
keeps the package's existing publication authority and does not infer a team from
registration actor or bundle name. Paths are relative NFC POSIX paths: no absolute
paths, empty components, `.`/`..`, NUL, backslashes or case-fold collisions within a
revision. The importer checks archive traversal, symlinks and decompressed totals
before committing any file; those are payload-safety checks, not business quotas.

`metadata`, `population` and `external_assertion` are JSON objects. Diagnostics are
arrays of `{code, severity, path, detail}` with nonempty code/detail, severity
`info`, `warning` or `blocking`, and a relative path or explicit null. Loss codes in
the migration fixture are stable contract values. `legacy_document_unavailable`
names its missing path; the other legacy losses apply to the source revision.
A source review date without an offset remains in raw metadata, never a fabricated
`decided_at` instant.

Baselines have `version=1`, unique `(tenant_id,baseline_id)`, and `value_type` of
`integer`, `decimal`, `boolean`, `string` or `unknown`. Unknown requires a null
value. Other values are exact strings checked against their declared type;
booleans use `true`/`false`. Metric ID/version are both null or both set with an FK
to the exact metric version. Period values retain source precision; a date-only
period does not become an instant. Evidence/provenance is required for every
baseline, and origin is exactly `external_assertion` or `warehouse_observation`.
For `warehouse_observation`, all five query-reference fields are required. They
bind an actual `(tenant_id,run_id,query_number,sequence,digest)` from
`gateway_query_observations`; the result pointer identifies the exact scalar in
its verified result. The observation must be a successful results receipt, and
the persisted value must match that scalar with its declared type. Reads also
require current run and warehouse-source access. External assertions have all five
fields null; an imported job ID alone cannot establish a warehouse observation.
A changed observation is a new baseline identity; changing method meaning creates
a new metric version instead.

Foreign references to decisions, candidate versions and metric versions include
their digest where one is carried. Published metric bindings are unique per exact
metric version and must correspond to the release's member and decision. All
identity, source-revision, provenance and release dependency checks are enforced
before publication, including source reads whose ACL changed after proposal.

## Reviewed warehouse source lineage

`warehouse-lineage/v1` records belong to the context slice. Each immutable revision
binds an exact tenant/team/BigQuery connection/project/dataset/table, optional local
human owner, active/withdrawn state, a complete-or-incomplete set of upstream origin
IDs and the digests of cited evidence. Scope identity is the canonical context digest
of those source fields, including the owning team. Origin IDs are tenant-scoped,
reviewed identities reused for the same upstream source; Phoenix does not infer them
from connection/table/publisher names. At most 1024 origins and 256 evidence records
fit one bounded declaration. A complete declaration requires at least one origin;
every declaration requires at least one currently readable matched evidence record.
Unknown lineage remains incomplete; withdrawal is an explicit new revision.

Current tenant stewards and administrators with source-team access,
review declarations. Both read and write require current source/table authority and
all cited context evidence. The exact configured project/dataset/table must match.
An owner is explicitly assigned to an active local enrolled human and gains no new
permission. Imported assertions do not become a reviewed lineage declaration.

The body digest includes source scope, owner, state, completeness, sorted unique origin
IDs, and evidence IDs. The request digest adds the reason. The record digest additionally
binds the revision, previous digest, exact evidence digests, actual reviewer/realm,
review time and stewardship policy. Stored body JSON includes the evidence digest array.
Expected-version writes serialize through tenant authority; an unchanged retry for
revision expected+1 returns the first attributed record. A new changed declaration
requires the current expected revision. Record and audit commit atomically. Migration
159 enforces immutable history and contiguous digest-linked revisions.

Exact historical reads retain their recorded scope and assessments under current
source/evidence access. Missing current lineage is explicit absence; an inaccessible
source is a refusal. Current revision and can-review state are read projections.
Declarations alone confer neither numerical agreement nor independent corroboration.
A later claim comparison must bind actual receipts, compatible measurement scopes,
and reviewed complete upstream sets; identical physical tables or overlapping origins
cannot establish source independence. Original answer artifacts remain unchanged.


### Query-time warehouse lineage snapshot

`query-source-lineage/v1` is an immutable context record captured with the first
warehouse submission observation, under the same initiating-actor/source authority
transaction. It is not a warehouse snapshot or a reproducibility guarantee. It does
not change existing query-intent, receipt, claim or answer hashes.

The record contains `version`, `tenant_id`, `run_id`, `query_number` (1–3),
`intent_fingerprint`, `team_id`, `actor_principal_id`, `actor_realm_id`, `state`,
`sources`, `recorded_at` and `digest`. State is `captured` for an initiating human or
`unsupported_actor` for service initiation. Unsupported actors have an empty realm;
no human authority is inferred. Every intent source appears once, in intent order,
with its exact warehouse-lineage scope and nullable `revision` and `digest`. Both
reference fields are null when no declaration was captured. A non-null revision is
positive and has a SHA-256 digest. Unsupported actors have only null references.
There are 1–480 sources. The record digest uses context canonical hashing, collection
`query_source_lineage`, identity `{run_id, query_number}`, and all remaining fields
except the digest. Source scopes and tenant, intent fingerprint, actor and time are
bound; null references remain null. Revision references resolve to exact immutable
warehouse declarations, including their evidence hashes, never to the latest version.

A retry after first submission cannot attach or refresh a snapshot. Earlier queries
without one remain explicitly unknown. References do not copy source documents or
release secrets. A current human reader must still have source and cited-evidence
access to resolve them. Missing, incomplete, withdrawn, superseded and inaccessible
lineage cannot establish independence; numerical agreement and compatible claim
scope require separate evidence. A snapshot does not endorse any result.

Migration 160 retains one record per tenant/run/query, bound to its query intent.
Snapshot insertion requires the first submission observation in the same transaction;
updates and deletes are refused. The gateway requires its application-composed
recorder before new submission. Snapshot failures roll back sender admission.


### Metric-owned numeric policy

Metric definitions optionally retain `numeric_policy` (`metric-numeric-policy/v1`).
Absent policies leave historical bytes and hashes unchanged and do not invent a
quantity or currency classification. A policy participates in the metric's digest
and exact steward review. Its required fields are `version`, `quantity` (`count` or
`currency`), `currency` (null for counts, an explicit three-uppercase-letter code
for amounts), `display_scale` (0–38, zero for counts) and `rounding` (`half_even`).
Optional `absolute_tolerance` and `relative_tolerance` are canonical nonnegative
BIGNUMERIC decimal strings, defaulting to zero when absent. Exponents, redundant
zeros, negative values, unknown fields and unsupported versions are refused.
Tolerance changes are new metric versions requiring review; user display preferences
cannot override them. A missing policy does not block historical or new execution.

Numeric comparison uses unrounded exact values. The inclusive allowed difference is
max(absolute_tolerance, relative_tolerance * max(abs(left), abs(right))). Both-zero
reference magnitudes are zero, so a relative tolerance never creates an absolute
allowance. Null yields unknown. Count values must be nonnegative integers. Display
uses half-even rounding at the declared scale and never changes comparison inputs.
Units, currency, metric/population identity, period/grain/timezone and dimensions
must be compatible before any comparison supports corroboration; no implicit unit
or FX conversion is permitted. Missing quantity metadata is explicitly not comparable.
