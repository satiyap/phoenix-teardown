# Analytics-1 OKF interchange profile

Profile: `phoenix-okf/0.2-v1`. Owner: Phoenix #125. Canonical records:
[context-records-v1.md](context-records-v1.md). This is the pre-implementation
compatibility contract; it does not claim that ingestion or export is implemented.

The upstream baseline is [OKF 0.2, specification commit
0b87c52c6ef999286c745e19998fdfcd03d5dbee](https://github.com/GoogleCloudPlatform/open-knowledge-format/blob/0b87c52c6ef999286c745e19998fdfcd03d5dbee/SPEC.md).
Concepts require nonempty `type`. Unknown types/keys, absent optional fields and
broken links are tolerated. `verified` accepts a mapping or list. Root `index.md`
may declare `okf_version`; per-concept markers are a Phoenix extension. Reserved
index/log documents are handled separately from concepts. These upstream rules do
not establish Phoenix review or execution authority.

## Import result and byte preservation

The adapter accepts a zip, never a server filesystem path or arbitrary remote URL.
It preserves the original archive, every regular file and exact source bytes under
one tenant-scoped source revision. The revision records the selected profile,
declared version (nullable), archive hash and root path. The explicit upload scope
binds a real team or administrator-owned tenant source; names inside the bundle
cannot create teams, memberships, identities, credentials or source grants.

Archive validation runs before persistence: at most 64 MiB compressed and expanded,
10,000 entries, 8 MiB per regular file; reject encrypted entries, symlinks/special
files, traversal, duplicate or Unicode/case-colliding names and invalid checksums.
Directory entries count toward the entry bound. A common top-level directory may
be stripped only when it encloses every regular file; retain that root and each
original archive path in the inventory. Otherwise the archive root is the bundle
root. Empty files and opaque attachments remain in the inventory; no attachment
or uploaded code is executed, imported as a plugin, or fetched over the network.

Normal parsing selects 0.2 when no declaration exists and records that inference.
An explicit unsupported version produces `unsupported_okf_version` and no proposed
changeset. Structural document failures similarly prevent publication of a partial
changeset: retain the bounded source and diagnostics, and return a failed import.
Unknown optional content does not cause that failure. Reading the original upload
is always subject to its current source access, even after an import fails.

YAML is parsed as one bounded document with duplicate-key detection and no object
construction. Preserve raw frontmatter and scalar representations. Ambiguous or
uninterpretable values are retained with diagnostics, never silently coerced into
business facts. Aliases/tags not understood by a semantic mapper remain source
content; they do not supply typed executable fields. UTF-8 is required for markdown
and recognized template YAML. Parsing limits are 64 levels and 100,000 YAML nodes
per file, counted before expanding any aliases. Ordinary markdown prose, code
fences, links and unknown fields round-trip as original bytes.

## Field mapping

Every mapped claim has an exact file locator and byte hash. Raw content remains the
export authority for an unchanged imported document; normalized records are views
with provenance, not replacement source bytes.

| Input | Phoenix mapping and authority |
|---|---|
| `type` | Preserve spelling; recognized families route extraction, others become generic proposed concepts. |
| `title`, `description`, `tags` | Preserve as source metadata. A filename-derived display title is labelled derived. |
| `resource` | Preserve a locator or opaque descriptor. It grants no warehouse connection or fetch authority. |
| `sources[].id`, `resource`, `title` | Create located source assertions; resolve an internal file only when present in this revision. |
| `sources[].author`, `usage_count`, `last_modified`, `usage_window`; top-level `usage_window` | External claims, including original scalar precision; no Phoenix actor, popularity score or data watermark. |
| `generated.by`, `generated.at` | Imported authorship assertions, separate from authenticated uploader and observed time. |
| `verified[].by`, `verified[].at` | Normalize a bare mapping for inspection; preserve its original bytes. No decision/release or approval pointer is created. |
| `status`, `stale_after` | Source lifecycle assertions. They do not replace current approval eligibility, source ACL state or measured freshness. |
| `runtime` | Preserve; only the reviewed BigQuery execution profile can become executable in analytics-1. |
| `parameters[].name`, `type`, `required` | Proposed parameter contract; duplicates, undeclared holes and unknown required types block that computation's activation. |
| `computation` or the computation body fence | Locate exact proposed code. Multiple competing bodies, absent referenced files or unresolved external references block activation; no URL fetch. |
| `executor.resource`, `executor.receipt`, `attester.resource` | Source evidence only. Phoenix's own gateway and receipt checks execute the approved method. |
| Body links and source footnotes | Preserve original locators; resolved links become references to exact concept versions. Unresolved links remain explicit. Prose does not establish a verified join or equivalence. |
| Root `okf_version` | Declared interchange version, distinct from the selected parser profile. |
| Any other field or section | Preserve bytes and metadata; no inferred authorization or executable semantics. |

Date-only or otherwise ambiguous times remain source representations with
`ambiguous_source_time`, without a fabricated instant. Missing observation times,
units, owners, business-valid dates and measured values remain null. Imported
benchmarks become `external_assertion` baselines, never query results. A concept
that discusses several metrics stays intact; extraction may propose several metric
records, each with its own exact evidence and steward review.

## Explicit Phoenix extensions

`phoenix_templates: v0.1`, per-concept `okf_version`, `metric_id`, `owner` and the
page/section conventions in platform `templates/v0.1` are producer extensions.
They are not prerequisites for consuming ordinary OKF. External metric/team/actor
names are aliases to resolve, not canonical Phoenix IDs. Repeated names cannot
silently merge identities. Reserved indexes carrying the older Phoenix producer's
extra frontmatter are retained with `phoenix_index_extension`; do not pretend that
this is the upstream reserved-file form.

The YAML families `analysis-template`, `visual-template`, `data-template` and
`routine` are Phoenix attachments, not upstream markdown concepts. The existing
analysis/visual JSON schemas describe complete producer artifacts. A partial
imported or generated draft may fail those completeness checks and remain a
reviewable proposal with field-level diagnostics; filling a schema slot with an
invented threshold, person, operating cadence or data watermark is forbidden.
Unknown template fields remain in source bytes. Unsupported required template
behavior blocks its activation instead of being ignored by a renderer.

For the first release, reviewed team defaults and personal preferences keep their
existing exact contracts. Imported analysis/visual proposals may refer to those
records by version/digest. Optional breakdown defaults add no extra segment
restriction. Neither imported template text nor a preference may alter a reviewed
metric's meaning, population, timezone, source access or computation. Source prose
asking for novel SQL, hidden lineage, token/byte caps or dollar metering is context,
not permission to change Phoenix's selected release behavior.

Missing team pages and analysis/visual templates are proposed from actual evidence
and captured configured defaults. Each generated candidate records its producing
workflow artifact, supporting evidence and unresolved fields. Proposed platform
behavior is explicitly marked as a proposal; it is not described as observed
customer practice. The steward sees the exact proposed version and remaining
missing facts before deciding. Unrelated complete candidates may proceed through
a reviewed release whose dependency closure is complete.

## Computation activation

Archive parsing and extraction never execute SQL. The 14 September 2026 decision
supersedes executing imported parameterized SQL as-is. Imported computations,
conventions and pitfalls become proposed base calculations and dimension/value rules
under [analytics-derivation/v1](analytics-derivation-v1.md). A named current steward
approves the exact definition, base calculation and allowed derivations. The agent
then proposes each analysis's SQL; a deterministic checker records Verified, Pending
verification with its exact difference, or Failed with its broken rule. Imported
sign-offs, executor/attester code and model judgements confer no Phoenix approval.
Current source authority and read-only execution remain separate. Existing recipe
versions keep their original approval scope; the unimplemented `bigquery.sql/v1`
pass-through profile is superseded and must not become the import execution path.

The sample's `<home_cc>` and `<home_country>` stay unresolved required inputs. A
missing BigQuery MAU method is proposed from its documented definition/method and
reviewed; a Trino query, DAU result or imported benchmark cannot satisfy MAU's live
acceptance. A change of supported period on an unchanged approved computation does
not require another method review.

Activation diagnostics are scoped to the candidate/dependency: `missing_business_fact`,
`unresolved_team`, `unresolved_metric`, `unsupported_runtime`, `missing_computation`,
`ambiguous_computation`, `undeclared_parameter`, `unsupported_parameter_type`,
`unresolved_source`, `unsupported_required_semantics`, and `review_required`.
These are distinct from transport/format failure and from a successful empty result.

## Export and acceptance

Export rechecks current access for every source, evidence and release dependency
before returning any bytes. A content hash, old release or supplied zip path cannot
bypass that check. Authorization failure returns no partial archive; lossy mode does
not authorize disclosure. Unchanged imported files export byte-for-byte with unknown
fields and attachments intact. New drafts export separately with their actual origin
and evidence, never inserted into an alleged original customer upload.

Every export includes a machine-readable loss report with profile, selected release
ID/digest, source revision references and entries `{code,severity,path,detail}`.
Strict export refuses an unrepresentable required semantic field. Explicit lossy
export may retain unsupported optional semantics in the report/raw attachments;
it cannot omit required meaning, counterfeit approval or imply execution support.
Importing an export still treats all sign-offs as external assertions: Phoenix
review authority is not transferable through a zip.

Fixed acceptance cases cover plain type-only concepts, unknown keys/types,
verified mapping/list equivalence, reserved indexes, broken links, exact decimal
lexemes, opaque attachments, separate generated drafts, malformed/duplicate YAML,
unsupported versions, archive traversal/collisions/bombs, unresolved computations,
round-trip preservation, imported sign-offs, and revoked/foreign-tenant export.
All archive construction for these cases is confined to test fixtures; no warehouse
is populated and no live endpoint is called by these tests.

### Release export envelope

`phoenix-okf-release-export/v1` is a transport envelope, not a flat OKF source and
not an approval import. Its zip contains `manifest.json`, exact canonical JSON
records at `records/<kind>/<key>.json`, and each source revision under a separate
`sources/<key>/` directory. Keys are SHA-256 of the scoped record identity, so
customer paths never select a top-level export location. Each source directory
contains `files/<source path>` and, when retained, the byte-identical `archive.zip`.
It is never reconstructed and described as the original upload. Generated and human
drafts retain their own source kinds and directories. Relative paths inside each
source are unchanged; source roots are not flattened or merged.

The manifest has exactly `version`, `profile`, `authority`, `mode`, `release`,
`sources`, `records`, `files`, and `losses`. `authority` is
`external_evidence_only`; mode is `strict` or `lossy`. `release` is the selected
canonical release record with its original ID/digest, members, provenance and
publication attribution, not a current-head assertion. `sources` contains canonical
source revisions, each paired with `directory` and nullable `archive_path`.
`records` entries identify `{kind,id,version,path,sha256}` for exact candidate,
decision, metric, concept, relationship, baseline and evidence JSON records.
The transitive target and provenance closure is included. Metric exports retain
immutable scope/body/version/digest/recording/review fields and omit mutable current
catalogue pointers and stewardship policy. Producer/query references stay historical
references; they do not transfer runtime authority or assert replayability.
`files` inventories every non-manifest zip entry as `{path,sha256,size_bytes}`.
`losses` entries have `{code,severity,path,detail}`; source revision references and
release binding live in the same manifest. Unknown optional source content remains
raw bytes, including exact numeric spelling and opaque attachments.

An absent archive on a non-archive native/draft source is not loss. For a legacy
source, absent original archive bytes require explicit lossy mode and the warning
`source_archive_unavailable`, even when every original document is retained. Missing
required document bytes or unsupported required record semantics fails either mode.
Stored integrity or current authorization failure is never converted to a loss.
A failed export returns neither a manifest nor partial bytes. Strict export may
include informational provenance diagnostics but no warning of omitted content.

Transport bounds are 256 MiB encoded and total expanded bytes, 20,000 entries,
64 MiB per non-manifest entry and 8 MiB for the manifest. These bound one export,
not tenant usage. Zip entries are regular unencrypted files, have unique exact
paths and deterministic ordering, and use stored bytes without compression.
The reader verifies the complete inventory, size/hash claims and source file
bindings before exposing an envelope. It rejects unexpected entries, paths,
versions, duplicate JSON keys and missing required members. It does not persist
anything, resolve grants, execute uploaded attachments or replay decisions.

Round-trip evidence includes opening each declared source's original archive with
the existing OKF parser and preserving all original files/unknown fields; separate
canonical JSON records retain corrections and provenance without masquerading as
original source prose. Importing those records as new proposed context is a separate
admission step, with fresh local identities, current source/team authorization and
new Phoenix review. Merely decoding the envelope never supplies that admission.

### Retained release import

Whole-envelope import starts by retaining a validated export, before canonical
admission. `context-release-import/v1` is an immutable receipt for the selected local
team and caller-supplied import ID. It binds `tenant_id`, `import_id`, `team_id`,
`source: {source_id, version, digest}`, `envelope_sha256`, `envelope_size_bytes`,
`part_count`, `manifest_sha256`, `original_release: {tenant_id, release_id, digest}`,
`source_count`, `record_count`, `file_count`, `losses`, `digest`, `created_by`,
`created_realm_id`, and `created_at`, plus the `version` marker. Receipt digest uses the existing canonical context profile with kind
`release_imports`, identity `{import_id}`, and a body containing all remaining
receipt fields except `tenant_id`, `import_id` and `digest`; its creation instant
is represented in UTC. The three counts describe the validated envelope, not local proposals.

Migration 157 stores this receipt and its ordered sealed parts. Parts are at most
8 MiB, with one to thirty-two contiguous zero-based ordinals, exact total size and
media type `application/vnd.phoenix.release-import-part`. They use the existing
context artifact envelope; no ordinary source archive limit is relaxed. The manifest
is also retained as an exact file in a separate team-scoped `phoenix_draft` source,
whose URI is `phoenix:release-import/<import_id>`. Its current ACL gates every receipt
or original-envelope read. Receipt, manifest source, all parts and attributed audit
commit atomically. Database guards reject incomplete aggregates, history mutation
and appending parts after the receipt's creating transaction.

An exact retry preserves the first receipt and recording identity/time. Changed
bytes or a changed team under the same accessible import ID conflicts. Reads verify
the receipt, manifest, every sealed part and the complete decoded envelope before
returning any record or original bytes. Current identity/team/source withdrawal
refuses historical reads and retries. No local candidate, metric review, decision,
release, owner assignment, warehouse binding or grant is created by retention.

Canonical admission remains a separate operation over this retained envelope and
fresh local mappings. Incoming actor/tenant/metric/connection identifiers are never
automatic bindings to local authority. Imported decisions and warehouse observations
remain external evidence; the original records and identity mappings must stay
inspectable. The retained envelope must remain subject to the complete current
source dependency closure once its records are admitted.

### Release import requirements

Before local binding, a read-only `release-import-requirements/v1` view derives every
original metric version's identity/digest, record path/hash, name, optional original
owner and declared connection/project/dataset/table from the fully validated retained
envelope. Records are sorted by original metric ID and version; zero metrics is an
explicit empty array. Unsupported calculation kinds refuse the complete view. Legacy
recipes retain null project/dataset fields and the blocking base-conversion diagnostic.
No source name or original identity supplies local authority or an automatic match.
The exact receipt binds the result to the pending admission request. Current group
access governs the view before and after admission; no records or grants are written.

### Canonical release admission

`release-import-admission/v1` admits one retained receipt atomically as fresh local
proposals. The request has exactly `receipt_digest`, `reason`, `connections` and
`owners`. Both binding maps are explicit JSON objects from incoming IDs to local IDs;
unknown/unused keys are refused. The reason is nonblank UTF-8, at most 2,000 bytes,
without NUL. Maps have at most 20,000 entries each; the request is at most 16 MiB.
Changed intent after an admission conflicts; exact retries retain original mappings,
recording actor and time. Admission requires current team and complete source access,
not an execution-capability finding or external call.

IDs derive from the retained receipt, record kind and original identity, never from
an incoming identifier alone. Versions are mapped in original order; identical local
metric bodies may share a version while original versions remain separate immutable
mapping/evidence entries. Contradictory original identity scopes are refused. Original
sources retain byte-identical files/archives in fresh team-scoped `phoenix_draft`
sources; original source metadata/scopes remain in the retained manifest and cited
source evidence. Local observation time is the receipt's original recording time.
Generated/human source URIs are not copied as local authority. Separate proof sources
retain the exact original canonical JSON records without editing original documents.

Base calculations require explicit connection mappings. SQL, project/dataset/table,
parameters, dimensions, values and counting/additivity rules are unchanged. The chosen
local source must currently authorize the mapped table and match the base's project
and dataset. Owner mappings require currently enrolled local people; absent mappings
leave the owner unassigned with an explicit diagnostic and original owner evidence.
No local person, connection, grant or metric is created by matching an incoming ID.
Legacy recipes remain readable proposals, with a blocking conversion/review diagnostic
before new base activation; unsupported required calculation formats refuse admission.

Concepts and relationships preserve metadata, exact source/version links, unresolved
locators and business validity. Baselines preserve exact value/unit/period/population
claims but become `external_assertion`; incoming query receipts remain cited original
records and are not local observations. Candidates have imported origin, new local
recording attribution and no decision. Original approvals and release history are
mapped to evidence records, never replayed into `context_decisions`, `metric_reviews`
or a release head. Local candidate review and publication remain separate operations.

Migration 158 stores immutable admission, source-group membership and old/local
mappings. Mappings identify original kind/ID/version/hash and exact local
kind/ID/version/digest. Admission digest uses the existing canonical context profile
with kind `release_import_admissions`, scoped import identity, request digest, sorted
members/mappings and actual recording identity/time. Every copied source and proof
source shares an access group with the retained manifest. Current withdrawal of any
group source denies the retained envelope and all mapped records. Source members may
be assembled inside their creating transaction, but deferred guards require complete
membership/mappings and an admission before commit and forbid later appends.

All records, provenance, mappings, membership and audit commit together. Readback
reproduces the deterministic projection from retained bytes and immutable bindings,
checks exact mapped versions under current access, and keeps subsequent corrections
and approvals separate. There is no mutable imported approval pointer or second
execution authority. Whole-envelope semantic round-trip fixtures compare declared
meaning and provenance, with authority resets and explicit local bindings preserved.

## Generated analytics proposal payload

`okf-analytics-proposals/v1` is the immutable JSON output of proposal extraction,
not an approval or an executable workflow registration. Its input binding is
`context: {input, source, team_id}`. `input` is the existing exact
`artifact-ref/v1` for the captured extraction request; `source` is
`{source_id, version, digest}` for the retained upload. The trusted workflow
adapter supplies this binding, and admission compares it to the actual input and
current source/team authority. A model cannot choose tenants, actors or grants.

The root contains exactly `version`, `context`, `metrics`, `baselines` and `drafts`.
Every field described here is required, including explicit nulls and empty arrays.
Duplicate or unknown JSON fields are refused. The payload is at most 5 MiB, with
100,000 JSON nodes and 16 levels. A batch contains at most 32 metrics, 64 baselines
and three missing-content drafts, and at least one proposal. These are technical
artifact bounds, not token/spending quotas; further batches use the same durable
workflow rather than a second execution engine.

Every proposal has a `key` (the existing opaque identifier syntax), `citations`
(one to sixteen), and `missing` (an explicit array). Keys are local to their kind
within this source and batch; they cannot allocate canonical identity or merge
existing metrics. A steward edit preserves the selected canonical identity. A
citation is `{path, start_byte, end_byte, sha256}` into the exact source file,
with a nonempty UTF-8 range and the hash of those bytes. Admission must resolve
all citations under the bound source revision and current access. A missing fact
is `{field, code, detail}`: a JSON pointer into the proposal, one of this profile's
activation diagnostic codes, and a nonempty explanation. Missing facts remain
blocking candidate diagnostics until supplied and reviewed.

A metric proposal has `key`, `source_path`, `name`, `definition`, `units`,
`calculation`, `citations`, and `missing`. `name`, `definition`, `units` and
`calculation` are nullable. Every null field has a corresponding missing-fact
entry. Non-null text uses the existing metric bounds (200, 16,000 and 100 UTF-8
bytes). Non-null calculation uses the existing `bigquery.base/v1` canonical
representation and 32 KiB bound. The private model-facing adapter accepts SQL and
scalar text and encodes exact bytes before constructing this persisted payload;
the model is not asked to calculate base64 or content hashes. Shape validation
alone does not approve SQL. Base validation, source binding and steward review
still apply. Incomplete required metric fields remain a draft; neither a made-up
unit nor a fabricated computation may fill them.

A baseline proposal has `key`, `source_path`, `metric_key`, `value_type`, `value`,
`units`, `period_start`, `period_end`, `timezone`, `population`, `observed_at`,
`citations`, and `missing`. Nullable fields retain the canonical baseline rules;
`population` is an explicit JSON object. `metric_key` is null or identifies a
metric in this batch. Numeric values are exact strings. Admission always assigns
`external_assertion`, never warehouse observation or query receipts. Unknown
observation times remain null; a date-only source claim is not an instant.

A missing-content draft has `key`, `kind`, `content`, `citations`, and `missing`.
`kind` is `team`, `analysis-template` or `visual-template`. `content` is exact UTF-8
markdown for a Team concept or YAML with the matching template type, at most
1 MiB per draft. Incomplete templates remain reviewable with explicit missing
facts; content never supplies a credential, plugin or rendering script. The
application stores it in a separate `phoenix_draft` source and records the actual
producing workflow output artifact, never inside the customer's original zip.

The payload contains no approval, reviewer, tenant-role, provider receipt or
business-validity assignment. The application allocates canonical records under
its existing transaction and identity rules, ties every generated candidate to
this committed output, and applies complete current source/producer access before
writing anything. The new workflow's admission, model prompt, execution and
publication wiring remain separate implementation work under #125.

### Extraction input and admission

`okf-extraction-input/v1` contains `version`, `source`, `team_id` and the optional
`defaults_source` described below, using the source binding above. It identifies immutable source context to read through
the governed workflow; it does not carry credentials or grant access. Proposal
admission reads this actual stored input and the committed output from the same
run, verifies both references, then compares the output binding. Caller-supplied
proposal JSON is not an admission path. This input format does not by itself
register or enable a workflow.

Admission stores generated bytes in a separate `phoenix_draft` source with the
reserved immutable `phoenix:workflow-output/` source URI prefix. This marker
confers no access. Such a source requires its own current readership and current
access to the source dependencies recorded through its concepts' typed provenance
links. No dependency evidence means refusal; recursive dependencies cannot bypass
access. Uploading a newer revision cannot erase the immutable provenance of an
older generated document. The application writes the source, its concept/evidence
links and the proposal records in one transaction.

Complete metrics become native proposed metric versions, with validated-base or
blocking diagnostics and actual source citations. Incomplete required metric
fields remain generated concept drafts; missing units or computations are never
invented. Baselines remain external assertions, and missing metric associations
remain explicit. A generated candidate binds the exact producing output and its
supporting evidence. Identical retries return their original records; admission
never creates a decision, approval pointer or release.

### Durable extraction profile

`okf-extraction/v1` is a separate workflow profile. Existing workflow versions are
unchanged. It accepts the extraction input above, one explicit active team and a
human initiating principal. Its warehouse `capability_ids` are empty: extraction
cannot execute warehouse queries. Before enqueuing, the context store checks the
exact source revision, supported parsed OKF profile and current source/team access.

The same transaction seals a `harness-capability/v1` record as the immutable
`context_capability` workflow artifact. Its sole action is `context.read`; its
`context_source` resources bind the exact source IDs and revision digests, including
the defaults snapshot when captured.
It binds the initiating principal, selected team, initial ACL digest and run
deadline. Every runtime authority check and actual-reader artifact access requires
that stored capability, the original input binding, and current context authority.
A changed ACL is evaluated for current access; its historical digest in the
capability does not grant continued access. No configured context authorizer is a
hard refusal for this profile. Cancellation and terminal cleanup do not require
continued source access.

The run retains the three-round, three-attempt technical envelope, zero review
waits and zero quota fields. The source stays in context storage; bounded exact
source reads supply content. Outputs use `okf-analytics-proposals/v1` and a fenced
`extract/1` operation. A successful extraction is still a proposal, never a metric
approval. Source access loss, late output after cancellation and mismatched source
or input identities refuse new admission. The runtime's final success record must
follow the atomic proposal admission, and recovery reuses the committed result.

### Private model boundary

The model receives the captured extraction request and has only `read_context`.
Its arguments contain exactly `paths`: an empty array asks for the complete source
inventory, and a nonempty array selects at most 128 distinct canonical paths from
that revision. Responses identify the input and source binding. File batches
preserve exact UTF-8 text and hashes; non-UTF-8 attachments are identified as opaque
without interpreting their bytes. A response larger than 2 MiB is refused, never
truncated. Reads are fenced, current-authorized and have immutable operation/result
receipts. The existing three-round/three-call envelope applies.

The private model's output has exactly `metrics`, `baselines` and `drafts`, with
the proposal shape above except that citations contain `path` and an exact `quote`,
and base SQL/scalar fields carry plain text (`relation_sql`, `measure_sql`, scalar
`value`). The platform supplies version/input/source/team bindings, UTF-8 base64
encoding, citation offsets and quotation hashes. A quote must occur exactly once
in its named source file; absent or ambiguous quotes refuse the batch. Original
baseline strings and SQL bytes are preserved. This transformation does not approve
business meaning or query validity; all proposals still require the declared
validation and steward decision.

### Captured team defaults

New application submissions include `defaults_source` in `okf-extraction-input/v1`:
a source-ID/version/digest reference to a separate immutable `phoenix_draft`
snapshot. Its URI is `phoenix:team-defaults/<team_id>`, and `defaults.json` contains
`version: okf-team-defaults/v1` and the complete attributed team-default record, or
explicit `defaults: null` when none is configured. The context store retains its
capture time and team readership. This is captured platform configuration, not
imported customer practice or a new default-setting decision. Historical inputs
without the optional reference continue to mean that no defaults were captured.

The run capability also binds this snapshot resource and its initial ACL digest;
every runtime/read check requires current access to both sources. Inventory
responses supply the captured defaults bytes and their source reference. Later
team-default edits do not rewrite an existing run's context. Generated team,
analysis and visual drafts automatically receive provenance to this snapshot in
addition to their quoted bundle evidence. Metric meaning, counting rules and
calculation timezone must still come from their metric evidence and steward
review. Snapshotting defaults grants no review or execution authority.

### Human metric correction

A current metric steward may submit a complete replacement of a candidate's name,
definition, units, base calculation, optional owner and business-valid interval,
with the exact candidate version/digest and a nonempty reason. Source references,
source bytes, evidence, producer artifacts and previous decisions are not editable.
The replacement must pass metric and base validation. It explicitly resolves the
old missing-field diagnostics, but creates only a human-origin proposal: a separate
exact steward decision and release publication remain necessary.

For a native metric, the candidate identity is retained and a new candidate version
supersedes the exact edited version. For an incomplete generated `MetricProposal`,
the native metric uses the extraction's original source/team/path/key identity;
the concept candidate remains unchanged. An immutable audit event binds the exact
source and resulting candidate IDs, versions and digests, actor and correction
reason. Conflicting newer candidates or metric versions refuse the edit. An exact
lost-ack retry reuses the original correction without another version or event.
Current team/source access is required on both initial submission and retry.

This operation does not change the meaning of imported review assertions, retarget
an existing candidate, approve a generated proposal or edit arbitrary source/team/
template documents. Human edits retain original evidence as provenance, not as a
claim that the source or model authored the replacement.

### Human draft correction

A current steward may correct a generated team, analysis-template or visual-template
candidate with its exact version/digest, a nonempty reason, complete UTF-8 content
(up to 1 MiB) and an explicit list of remaining missing facts (at most 128). The
existing OKF document/type/version validation and missing-fact vocabulary apply.
The type, scope, original evidence and producing artifacts are not client-editable.
Remaining missing facts stay blocking; an empty list explicitly declares them
resolved for the new proposal, subject to separate steward approval.

The concept and candidate retain stable identities and gain immutable versions.
The Phoenix draft source gains a revision replacing only the selected file; sibling
files and all earlier revisions remain unchanged. Human metadata and evidence for
the new bytes distinguish the correction from model output. Original bundle and
captured-default provenance remain current-access dependencies. Revision 1 remains
the exact original generated batch, including on extraction replay after edits.
A correction does not mutate the producing artifact, earlier decisions or a release.

Source, concept, evidence, candidate and audit writes are atomic. The exact request
reuses its committed result on retry under current steward and source authority.
Newer candidate/concept versions or an independently changed target file refuse a
stale edit. Edits to different sibling files preserve one another. The API accepts
at most 8 MiB of bounded, unambiguous JSON so escaped content can represent the full
1 MiB document; this is a transport bound, not a usage quota.

### Import and review queues

The current human may list compact import and candidate summaries for one explicitly
selected, currently readable team. Import rows identify the latest immutable revision
of each team-scoped OKF zip and its recorded inspection status. This is not a claim
that mapping, extraction, review or activation completed. Candidate rows identify the
latest version, its actual title/type, current decision and blocking/evidence counts,
with separate older approved/published version pointers and a source locator. Exact
detail APIs retain the full evidence and content. A current-steward flag describes
current review authority without granting it on a later write.

Candidate filters may select source ID, exact source revision, target kind and
`all`, `pending`, `approved` or `rejected` decision states. Default state is `pending`;
only the latest candidate version's decision determines the filter. Source matching
uses that version's typed evidence, so human corrections remain associated with the
original import. An explicit source filter must itself be currently readable.

Pages contain 1–100 items (default 25), ordered by stable record ID, with an exclusive
ID cursor and an explicit nullable next cursor. Current source and dependency access
is applied before the visible page limit and continuation. No global total or hidden
record ID is returned. Membership/source withdrawal takes effect on the next request.
The read and authorization checks share one transaction; unexpected storage/integrity
failures are errors, never empty success. Empty pages serialize `items: []`. Paging
is a live view between requests, not a cross-request snapshot. Execution capability
is not required for these stored-record reads.

The optional `proposals_only` queue filter defaults to false. When true, it selects
latest candidates with generated or human origin before pagination; imported source
pages remain available in the unfiltered view.

Human-corrected concept metadata includes the submitted typed `missing` list, with
its exact field, code and detail strings. Editors read generated missing facts from
the bound producing artifact and human missing facts from that metadata; they must
not infer field identities by splitting formatted diagnostic prose. Earlier versions
remain immutable and readable.
