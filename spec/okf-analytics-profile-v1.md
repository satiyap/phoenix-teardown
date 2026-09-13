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
