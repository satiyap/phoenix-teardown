# Analytics-1 base calculations and derivation evidence

Contract: `analytics-derivation/v1`. Owners: Phoenix #138, #124/#125, #135/#136.
This is the 14 September 2026 field freeze before implementing the new checker.
It supersedes executing imported parameterized SQL as-is and the recipe-only release
boundary. Existing recipe approvals, `analytics-query/v1` and `analytical-answer/v1`
retain their original meaning, hashes and decoding; they do not acquire new approval.

## Approved base calculation

The existing `metric-definition/v1` body retains its identity, definition, units and
source provenance. Its `calculation` may use the new `bigquery.base/v1` profile below.
It stays subject to the existing 32 KiB calculation and 64 KiB metric-body bounds.
All fields are required; nullable fields must be present with either a value or JSON
null. Unknown fields and duplicate JSON keys are refused. Maps/lists are explicit,
including empty ones.

| Field | Shape and meaning |
|---|---|
| `kind` | Exactly `bigquery.base/v1`. |
| `relation_sql_utf8_base64` | Standard padded base64 of exact UTF-8 GoogleSQL for the reviewed row relation; one SELECT query, no statements to execute during ingestion. At most 16 KiB decoded. Includes the approved tables, joins, population and exclusions. |
| `measure_sql_utf8_base64` | Exact UTF-8 expression over the row relation's declared output columns, encoded the same way; at most 2 KiB decoded. The counting/calculation rule, e.g. `COUNT(DISTINCT actor_id)`. |
| `columns` | Map of unique ASCII output-column names to `STRING`, `BOOL`, `DATE`, `TIMESTAMP`, `INT64`, `NUMERIC` or `BIGNUMERIC`. No wildcard output or guessed schema. |
| `time_column` | One declared DATE output column used for period and calendar grouping. Any source timezone conversion is part of the approved relation. |
| `timezone` | Valid IANA timezone governing date interpretation and resolved periods. |
| `value_input_column` | Nullable declared column for non-null input-count evidence; null means that evidence is unavailable, not fabricated. |
| `value_type` | Exact numeric result type: `INT64`, `NUMERIC` or `BIGNUMERIC`. |
| `grains` | Nonempty unique list from `day`, `week_sunday`, `week_monday`, `month`. No implicit week start or permission to change a metric's counting rule. |
| `dimensions` | Map from declared output column to `{allowed_values:[Scalar,...]}`. Lists are nonempty and unique by typed value; an explicit null Scalar permits the null group/filter. These are steward-approved values, not team restrictions. |
| `fixed_parameters` | Map from named SQL parameter to Scalar. Resolved business inputs pinned with the method. Changing one is a novel difference, never a Verified parameter change. Unresolved required inputs prevent approval/activation. |
| `sources` | Nonempty list of `{connection_id, project, dataset, table}`. Exact table names used by the reviewed relation. These declarations identify expected sources; they grant no access and contain no credentials. |
| `additivity` | `none` or `disjoint_rows`. `none` forbids summing aggregate values over groups, including overlapping distinct-user groups. `disjoint_rows` permits only aggregation whose non-overlap and unchanged counting rule the checker can establish. Unknown additivity is `none`. |

Scalar is exactly `{type, value_utf8_base64}`. `type` uses the scalar types above;
`value_utf8_base64` is null or canonical standard padded base64 of the original value's
UTF-8 text. Numeric values use validated exact decimal/integer text, BOOL uses `true`
or `false`, DATE is ISO calendar date, and TIMESTAMP has an explicit offset and at most microsecond precision. A null
Scalar remains distinct from an empty string. Each decoded value is at most 2 KiB.
This encoding preserves SQL literals and allowed/fixed values through the existing
NFC metric-digest domain. Do not normalize SQL, identifiers or literal bytes to infer
equivalence. Human views decode the fields rather than displaying the encoding.

The first base validator requires explicit output aliases matching `columns`, with
no names that collide case-insensitively. Output and CTE names use ASCII identifiers
`[A-Za-z_][A-Za-z0-9_]{0,127}`. Physical tables are fully qualified and match the
source declarations exactly, including case; a quoted full path and separately quoted
path parts identify the same declared table. Duplicate destinations through different
connection IDs are ambiguous and refused. Connection IDs retain the existing opaque
ASCII record-ID syntax; they are not SQL identifiers. Set-operation branches expose the same
ordered output aliases; complex inputs can use an explicit outer SELECT projection.
The validator checks declarations and syntax, not warehouse expression types or grants.
Actual query/result schema and current source authority remain execution checks.

Fixed parameter names use those ASCII identifier rules, cannot collide by case, and
reserve `period_start`/`period_end` for analytical interval inputs. The used named
parameters across relation and measure must exactly match the declarations; positional
parameters, system variables and unused declarations are refused. The measure is one
expression over declared output columns, with no separate FROM or scalar subquery.
A wildcard is allowed only as the argument of COUNT. Standard type casts and EXTRACT
parts are syntax, not undeclared column references. Unknown additivity is proposed as
explicit `none`; an absent field or literal `unknown` is not silently defaulted.

Scalar identity preserves STRING bytes and compares numeric values exactly for
approved-list uniqueness. TIMESTAMP text has no more than six fractional digits,
valid offset hours/minutes and a UTC instant in years 1–9999. Reject precision loss
rather than relying on a time parser that can truncate extra fractional digits.

The steward reviews the whole exact metric version: definition, relation, measure,
source declarations, dimensions/values, time/grain rules and additivity. Imported
sign-offs cannot supply this review. The existing current-steward/admin-default
policy applies. Import candidate decisions and release publication coordinate with
the single execution-facing metric approval pointer; there is no second approval
store or automatic promotion of old recipes. Unknown source fields and required
country placeholders stay as candidate diagnostics until resolved and reviewed.

The proposed row-relation representation is a decomposition of the base calculation
for review, not a license to rewrite imported SQL and inherit its sign-off. Preserve
original source bytes and cite the proposal's evidence and producing artifact.

## Versioned analytical records

New execution uses `analytics-query/v2` and publishes `analytical-answer/v2`; registering
these workflow/API shapes remains implementation work. A plan is an immutable workflow
artifact with media type `application/json`, using the existing artifact envelope.
Business state, original bytes and source/approval authority stay in Postgres.
Workflow history carries references and coarse state, not SQL or source context.

`analysis-plan/v1` has exactly:

- `version`: `analysis-plan/v1`;
- `tenant_id`, `run_id`, `input_sha256`: actual owning workflow/input;
- `metric_id`, `metric_version`, `metric_digest`: exact approved base version;
- `request`: `{family, start, end, timezone, grain, dimensions, filters}`, with a
  half-open date interval, `time_series` or `segment_breakdown`, at most two dimensions,
  one governed metric and typed Scalar filters;
- `queries`: one to three entries `{number, base_cte, sql_utf8_base64, parameters,
  output}`. Numbers are contiguous from one. `base_cte` identifies the proposed
  relation within that query; SQL is exact UTF-8, at most 32 KiB per query. Parameters
  are a map of names to Scalar and include exact resolved period values and the
  proposed fixed-input values, whose differences from the method must be checked. `output` is `{role, value_type, units, dimensions}`; role is `primary`
  or `comparison`. Novel output meaning/units remain proposed and visibly Pending.

The model completion envelope is exactly `{queries:[...]}` with the query entries
defined above. It contains no run, metric, request, checker or assessment fields.
The server emits complete records, including explicit empty maps/lists and nullable
fields. Plan, checker and model-proposal JSON is bounded at 2 MiB, 100,000 JSON
values and depth 24; duplicate, unknown, case-folded and omitted fields are refused.
These are record/transport bounds, not token or spending quotas.

The model may propose query text, parameters and output metadata. It cannot author
trusted scope, review, capability, checker identity, assessment or receipts. The server
assembles the final plan from the actual current authorized input and validates all
proposal fields. A plan is sealed and hashed before its checker and gateway steps;
no statement, parameter or logical query identity changes on retry.

`analysis-derivation/v1` is an immutable checker artifact with exactly:

- `version`, `tenant_id`, `run_id`, `input_sha256`, `plan_sha256`;
- `metric_id`, `metric_version`, `metric_digest`;
- `checker`: `{id, version, executable_sha256, parser_module, parser_version,
  configuration_sha256}`. The deployment supplies actual executable/configuration
  identity. The selected parser is `github.com/sqlc-dev/zetajones` v0.1.0; a model does
  not fill this record and parser identity is not executor/source independence;
- `queries`: entries `{number, state, differences}` for every plan query;
- `state`: the aggregate state defined below, never a model suggestion.

Each difference is `{code, base_path, base_span, query_span, before_utf8_base64,
after_utf8_base64}`. `base_path` is a nullable JSON pointer into the decoded base
profile. Spans are null or `{start,end}` half-open byte offsets in the exact decoded
SQL field: the base field selected by `base_path`, or the query being assessed.
Before/after are nullable exact UTF-8 text encoded as base64; null means absent, not
empty. Parameter/dimension differences use the precise base path and typed serialized
value text rather than inventing SQL locations. Readers verify spans against retained
bytes. Differences must be inspectable; a vague novelty label is insufficient.

Plan/checker artifact hashes cover their original strict JSON bytes with the existing
artifact SHA-256 rules. Do not NFC-normalize a serialized artifact on read. Scope,
artifact identity, exact hashes and producer step/attempt are validated together.
These artifacts do not themselves authorize execution or public artifact-by-hash reads.
The initial checker identity is `phoenix.analytics-derivation`, version `1`. Its
executable/configuration hashes are supplied by trusted deployment composition and
matched against the expected identity when consuming evidence. Consumers reproduce
every query assessment, difference and aggregate result against the exact plan and
approved base. Historical evidence cannot silently inherit a different checker.
The store binds the expected step ID, operation, path, request digest and input refs
to its successful output and matching successful attempt/claim token before returning
evidence. A valid artifact from another step is insufficient. Current reader/source
authority remains required, including for retained historical output.

## Assessment and execution

A checker accepts the actual approved base and plan, validates their binding and
parses bounded SQL. The first parser preflight limits each SQL input to 32 KiB,
8,192 lexical tokens and 64 nested delimiters; the retained AST has at most 32,768
nodes and depth 256. Validate UTF-8 and lexical errors before parsing. Delimiters in
strings/comments are not nesting. The parser's context is unused; do not advertise
cancelable parsing or bypass input bounds with a goroutine timeout. Resource-limit
or malformed-input failures are explicit refusals, never Verified.

The checker distinguishes:

- `verified`: the approved row relation and measure are preserved and only supported
  period, grain, approved dimension/value and allowed aggregation changes are proved;
- `pending_verification`: a novel derivation from the selected approved base, with the
  exact difference; new tables, joins, measures, ratios or meaning-changing filters
  are not Verified just because their SQL parses;
- `failed`: a check identifies a broken rule, including summing non-additive counts;
- `out_of_scope`: no derivation from the approved base, including an unused or shadowed
  base CTE. A metric ID or an occurrence of its SQL in a comment is not lineage;
- `not_executable`: syntax, statement shape or technical bounds prevent execution.

Build a scoped dependency graph, not a global CTE-name search. Verification must account
for every selected expression, predicate, source, grouping and parameter; unsupported
constructs cannot disappear during normalization. Retain case, literals, DISTINCT,
join type/predicates and boolean structure. Neither a substring match, approximate
AST similarity nor a second model supplies proof. A structurally unrecognized but
anchored read-only derivation is Pending, not automatically Failed.

Aggregate precedence is `not_executable`, `out_of_scope`, `failed`,
`pending_verification`, then `verified`. The first three prevent new plan dispatch;
a Pending plan may proceed under actual current source authority. Only all Verified
makes a plan Verified.
Missing checker evidence means unavailable, never Verified. Source/runtime failure
and missing data do not masquerade as a successful checked computation.

Current source/table grants, read-only warehouse privileges, attempt fences,
cancellation, deadlines and result bounds apply to every query regardless of state.
A Pending label grants no privilege and must not route an unauthorized source through
an approved connection. At most three jobs use existing stable numbered identities,
append-only observations and lost-acknowledgement reconciliation. No usage/spending
quota is introduced. Retaining a late receipt does not permit publication after cancel.

Before publication, check returned dimension values against the approved value lists.
A grouping query must not silently filter away new values to manufacture conformance.
A returned unapproved value produces a recorded Pending difference in the publication
assessment; malformed numeric/shape evidence or a broken rule produces Failed. Retain
the pre-execution checker artifact unchanged and bind these result checks to their
actual result receipts. Pre-execution verification alone does not verify arbitrary
warehouse output.

A published answer binds the base/review, plan/checker artifacts and every contributing
query's SQL/parameter identity, observation and result hash. Answer-state labels are
Verified, Pending verification or Failed; syntax/scope refusals are not fabricated
numeric answers. A named eligible person's exact approval can endorse a novel
analysis; that attributed immutable review cannot erase failed checks or missing
provenance. Approval/revocation and current eligibility are separate from historical
assessment. Freshness, coverage, reproducibility and independent corroboration remain
separate; a method approval or shared-source rerun supplies none of them automatically.

The fixed Phoenix `test/fixtures/analytics-1/derivations.json` cases were committed in
`43319cb` before checker implementation. They define positive/novel/failure expectations,
not evidence of a completed verifier. Preserve the existing decimal/null/zero and
legacy-artifact fixtures alongside them. Prompt evaluation and actual API/runtime/
BigQuery/browser acceptance remain required by #138 and #160.


## V2 planning input and private model boundary

The `analytics-query/v2` input is a complete JSON object, bounded at 1 MiB, with `version`, `question`,
`metric`, `request`, `authorized_sources`, `team_defaults` and `limits`. `metric` is
an exact current approved MetricRecord using `bigquery.base/v1`; `request` is the
DerivationRequest above. `question` retains the person's analytical intent as data;
it may be empty for a request supplied entirely as structured parameters.
`team_defaults` is the captured record or explicit null. `limits` retains the
BigQuery acceptance transport/result/deadline limits; it contains no spending cap.
Each authorized source is `{binding, capability_id}`, where binding is the existing
SourceBinding (scoped connection/project/dataset/location, team, table and revision).
All base sources must have an exact binding. Extra entries may identify currently
readable sources for a novel derivation; source declarations never mint these grants.
Ambiguous duplicate table destinations and inconsistent connection/grant revisions
are refused. The run's capability IDs equal the sorted unique source capability IDs.
Actual admission and every later query recheck current authority.

The model sees the question, definition, units, decoded base calculation, resolved
request and available table names. It receives readable SQL and Scalar `{type,value}`
strings, including exact numbers and explicit nulls. It proposes only `{queries}`;
private harness serialization encodes SQL/scalar UTF-8 bytes into the plan proposal
shape above, without NFC normalization, numerical conversion or semantic rewriting.
Go validates that envelope again and assembles trusted plan metadata. The model has
only the private read_input tool, never warehouse execution or review tools.
The existing private gateway, pinned provider/model, deadlines, attempt fences,
cancellation and token-only usage accounting apply. V2 public admission and actual
query/publication wiring must be completed before Ask routes to this workflow.

V2 runs capture a context capability for the exact metric record. Current metric
provenance/source access is rechecked through application composition on model-call
admission, private input reads and public artifact reads. Active work additionally
requires the pinned metric to remain the currently approved version. A newer draft
does not invalidate approval. Historical reads retain the original method after a
new approval while still requiring current membership and original source access.
The plan/1 producer uses the existing fenced extract operation and commits its
sealed output only while the run is active; cancellation cannot commit a late plan.

## Committed checking and query execution

The trusted checker reads the exact successful `plan/1` producer (operation `extract`,
path `plan/1`, request digest equal to the input hash, sole input the owning input ref).
Its own `check/derivation/1` step uses operation `extract` and inputs `[input, plan]`.
Its request digest hashes the JSON array `["analysis-check-step/v1", inputs]`.
The actual current attempt must match those exact step fields before checking, and the
run must remain active with current metric, original context/source and actor authority
at completion. The successful checker output is sealed as `analysis-derivation/v1`.
Neither a successful unrelated artifact nor an unfinished producer substitutes for it.

New checker records identify the SHA-256 of the running executable, ID
`phoenix.analytics-derivation`, version `1`, parser `github.com/sqlc-dev/zetajones`
version `v0.1.0`, and the SHA-256 of the exact UTF-8 configuration string
`phoenix.analytics-derivation/v1;profile=analytics-derivation-v1;sql_bytes=32768;tokens=8192;delimiter_depth=64;ast_nodes=32768;ast_depth=256`.
A deployment does not rewrite a historical producer. Consumption of a committed old
record may reproduce its assessment with the same supported checker/parser/configuration
profile while retaining its original executable hash. A changed unsupported profile is
an explicit refusal. A caller/model cannot choose the identity for a new checker record.

Query construction consumes the exact retained input, plan and checker artifact bytes,
requires the exact committed producers, and independently reproduces every assessment.
Only aggregate Verified or Pending may dispatch. The scoped SQL tree supplies the used
physical table set, including references inside CTEs; comments and CTE names do not mint
sources. Every table must have one unambiguous authorized source binding. Select the
first used source in approved-base order as the execution connection; if all base sources
were replaced by a novel derivation, use the lexicographically first fully qualified used
table. Put that table first, then the remaining tables in lexicographic order. All sources
must share a region. SQL and scalar spellings remain exact; named parameters are sorted.

For query `n`, the `query-call/v2` binding digest hashes the JSON array
`["analysis-query-binding/v2", scope, input_ref, metric_id, metric_version, metric_digest, plan_ref, checker_ref, n, ordered_sources, request_digest]`.
The full artifact references bind identity as well as bytes. Retry attempts do not enter
that business binding; the gateway separately retains original attempt ownership and
refuses rebinding. Query steps use operation `query`, inputs `[input, plan, checker]`,
and this binding digest. Their IDs/paths are `query/n/submit`, `query/n/results`, or
`query/n/inspect/i` (inspection 0–3600). Entering query execution changes the v2 phase
from `extracting` to `querying`; historical v1 phases and IDs remain unchanged.

`analysis-operation/v2` retains the existing QueryOutput fields: version, scope,
input hash, binding digest, query number and exact durable gateway observation.
Consumption rechecks these against the retained analysis and the selected numbered
query. Recovery after uncertain submission may point to an actual inspect observation.
Completion seals the operation under its successful query attempt. A result receipt is
execution evidence; result checks and publication are still required before an answer.

## Analytical answer v2 and result checking

`analytical-answer/v2` retains the owning input reference, exact metric record,
resolved request, captured team defaults, full plan and derivation references, a
separate embedded immutable `analysis-result-check/v1` record and one query entry
per planned query. It does not reinterpret a v1 answer. A query entry includes its
selected successful operation producer, exact operation output, declared output
role/type/units/dimensions, ordered source bindings, SQL and parameters, typed points,
coverage and claim binding. Selection is `{query_number, action, inspection, artifact}`;
publication accepts `results` or `inspect` and verifies that exact expected step,
its winning attempt, complete input references and exact artifact bytes. The selected
observation must also match the durable gateway row, including digest and recorded time.

The result assessment records version, tenant/run scope, input hash, full plan and
derivation references, actual result-checker identity, and a per-query record of number,
observation digest, result hash, nullable verification state and findings. Findings have
`code`, `column`, nullable zero-based `row` and nullable typed `value`. The pre-execution
assessment remains unchanged. New result checks identify `phoenix.analytics-result`,
version `1`, the actual executing binary SHA-256, and the SHA-256 of the exact UTF-8
configuration string
`phoenix.analytics-result/v1;profile=analytical-answer-v2;answer_bytes=5242880;missing_counts=unknown;new_values=pending;corroboration=unknown`.
Supported historical records retain their executable identity while complete answer
reproduction rechecks their profile and original evidence.

Result fields are mapped by name rather than positional assumptions: `value` has the
proposal's exact numeric type; `bucket_start` is DATE and required for time series;
each dimension uses its declared name or `dim_i` (zero-based), unambiguously. Optional
`source_rows` and `value_rows` are INT64. Nested/repeated fields, unknown extra columns,
duplicate groups, malformed scalar values, REQUIRED nulls and contradictory counts are
Failed findings and produce no points for that query. For a Verified derivation, returned
buckets must match the requested period and grain; novelty in a returned dimension cannot
waive that invariant. A Pending query's out-of-request bucket remains a visible difference.
Only exactly recognized simple count/sum measures inherit their known count/null invariants;
a novel measure cannot inherit the base measure's numerical constraints.

Returned unapproved dimension values remain in the result and add a Pending finding with
the exact row/column/value. They are never removed to manufacture verification. Exact native
numeric values remain typed strings without float conversion; null, zero and absent groups
remain distinct. Coverage reports requested/observed buckets and nullable observed group-row
counts, not unique people or ingestion completeness. Missing counts remain null. A pre-execution
Pending query's count aliases do not prove their counting expressions: typed point/coverage
counts remain null with `coverage_unproven`, while the original result is retained. A new
returned value in an otherwise Verified derivation does not invalidate its proved counters. Completeness,
source reproducibility and independent corroboration stay unknown; as-of is null with reason
`no_source_watermark`. Job times do not create a watermark, and rerunning a shared source is
not independent corroboration. Base review does not endorse the result: human endorsement
remains `none` until separate attributed result-review evidence exists.

Every planned query must be represented at publication. A selected failed/unknown job without
a result creates an explicit incomplete entry and no points. An expected result hash without
its matching artifact is an integrity refusal, not a partial answer. Overall completion is
`complete` or `incomplete`; verification is null when required results are unavailable, unless
another recorded result check has already established Failed. With all results available,
Failed takes precedence over Pending and then Verified. Complete here means required job
results are represented, not complete source data. Individual valid query points can remain
inspectable in an incomplete or Failed multi-query answer.

Point identity uses bounded shared hashes: hash
`["analytical-claim-context/v2", input_ref, metric_scope, metric_version, metric_digest, request, plan_ref, derivation_ref, result_assessment]`,
then per-query hash
`["analytical-claim-binding/v2", context_digest, selection, output_declaration, query_output]`.
A point ID is `ac_` plus the hash of
`["analytical-claim/v2", query_claim_binding, point_without_claim_id]`.
This binds every point to its producer, exact method/period/units, all assessment evidence,
and typed value/group/counts without rehashing a large assessment for every point.

Publication reads all exact producers and sealed gateway results, builds the result assessment
and answer, stores the answer, appends its publication effect and settles the run in one
transaction under current actor/metric/source authority. Exact publication retry returns the
existing immutable artifact. Authorized historical reads reproduce the complete answer from
its original evidence under the actual reader's current access; a newer metric approval does
not rewrite the old method. Both answer storage and strict decoding are bounded at 5 MiB.

## V2 durable orchestration

The shared runtime registers `phoenix.analytics-query.v2` only when the typed private
analysis planner, checked analytical executor and required store operations are present.
Its outbox profile is `analytics-query/v2`; an unavailable profile is refused, never routed
to text review or the historical v1 analytical workflow. V1 workflow names/history remain
unchanged. The activity origin binds tenant/run, request digest, engine workflow ID and
namespace to Postgres before work.

The workflow invokes `phoenix.PlanAnalysis`, `phoenix.CheckAnalysis`, numbered
`phoenix.DerivedQuery` operations and `phoenix.PublishDerived`. Only artifact references,
query counts/numbers, states and bounded technical metadata enter engine history. SQL,
submitted input, model output, result rows, credentials and claim tokens stay in the
existing scoped Postgres/private-process boundaries. Activity errors and panics are
sanitized before crossing the engine boundary.

Plan and query activities recover existing successful step output instead of repeating
model or warehouse work. Checker retries reuse the committed output and reproduce the
exact evidence. Each new operation reloads current authority and exact producer bindings;
engine history is not the business-state or verification authority. Failed/out-of-scope/
non-executable assessments start no query. The workflow supports one to three sequential
numbered jobs and uses durable two-second timers for inspection, bounded by the existing
inspection maximum and the owning run deadline. Unknown completion never authorizes another
submission. An actual failed/cancelled job receives an inspect producer before inclusion in
an incomplete publication; other authorized numbered queries can still finish.

New model/query activities retain the existing finite per-step attempt policy and heartbeats.
Cancellation or deadline prevents later numbered operations and publication. The existing
disconnected finalizer records terminal run state; already-incurred observations can be
retained without publishing cancelled work. Post-cancellation provider cleanup remains a
separate authority requirement. This registration does not itself enable public Ask v2
admission or reinterpret historical analytical inputs.


## Public analytical admission and question resolution

New public question inputs retain `analytics-question/v1` and pin
`resolution_version: question-resolution/v2`. Inputs without that field retain the
v1 resolver and output profile; an unknown profile is refused. A committed resolution
must reproduce under the profile in its exact input. New clarification continuations
retain their initiating profile. The model supplies question parameters, never SQL,
source authority or a verification grade. The private native-output wire name remains
`Proposal` for both profiles.

For an approved `bigquery.base/v1`, resolution uses the base timezone and explicit
Sunday/Monday weekly grains. An ambiguous generic week asks for clarification. Novel
but supported dimensions, values and grains remain request intent for the separate
planner/checker; resolution does not turn them into an approval or substitute an
ordinary metric answer. Existing approved recipes retain their v1 execution path.

Direct analytical submission and question handoff read the current approved metric,
its explicit base connections and currently granted table inventory inside the run
admission transaction. Inventory includes related tables on those selected connections,
not unrelated warehouses. Each physical table has one unambiguous connection binding.
The run pins source revisions and capability IDs; no credential is released by this
selection. Later operations recheck current authority. Team defaults accept the base
calculation contract. A question captures defaults, including their absence, so defaults
added later cannot silently change its historical request.

`GET /v1/analyses/{id}` returns a versioned v1/v2 answer payload. V2 reads share the
runtime's exact producer, checker-profile and gateway-result reproduction, under current
reader access. Historical evidence, current method eligibility and display preferences
remain separate. This response includes complete, failed and incomplete checked results;
absence of a published answer does not imply successful verification.

Follow-up admission reads the authorized publication and records its metric/parameters
and previous question intent. It does not copy prior numeric results or SQL as answer
authority. Clarification replies retain attribution. Previous intent is used only when
the same metric is selected. The current catalogue remains authoritative; a new topic
may select another metric. A question's public successor identifies `analytics-query/v2`,
and cancellation follows that committed successor. The durable runtime owns terminal
cancellation, while the API records the request and prevents new execution.


The public analytical answer view includes `derivation_assessment` for every v2
answer. It is the exact committed `analysis-derivation/v1` reproduced from the
pinned plan/checker inputs under the current reader transaction, not a fresh model
judgement. It exposes each query's state, difference code, source/query spans and
exact encoded before/after values. This view enrichment does not rewrite immutable
published answer bytes. V1 views omit it. The final answer state still depends on
the result assessment and completeness, not solely on the pre-execution check.


## Analytical status before publication

`GET /v1/analyses/{id}/status` reads v2 runs under current tenant, team, source and
reader authority, without requiring execution readiness or a published answer. Its
`analytical-status/v1` response retains the exact input reference, pinned metric and
request, current durable run state and recorded finite failure reason. A completed
checker adds the actual `analysis-derivation/v1`, reproduced from the exact successful
plan/check producers and winning attempts. Missing or unfinished checks remain absent;
a mismatched completed check fails the read rather than silently becoming unknown.

A failed, unsupported or out-of-scope derivation can therefore name its rules without
running a query or inventing a result. A passing derivation in this status view is not
result verification. Cancellation, deadline, model/source failures and incomplete query
outcomes remain distinct from derivation findings. Published answers continue through
the existing answer endpoint, where result evidence is independently reproduced.


## Read-only claim comparison

`POST /v1/analyses/{id}/claims/{claim_id}/compare` accepts only another run/claim
reference in the caller's tenant. Both published answers, winning producers, result
receipts, exact metric versions and current source/evidence permissions are reproduced
in one tenant-authority transaction. The response is `analytical-comparison/v1`, a
current read projection, not a mutation or a replacement of either historical claim.
It records assessment time, both complete claim/publication and lineage references,
current human review/age assessments and current-method eligibility.

Numeric comparison requires the same scoped metric/version/digest, request population,
period/grain/timezone/filters, point bucket/dimensions, declared metric output and
parameters. Different scope is `not_comparable`, not disagreement. A missing numeric
quantity policy is not guessed. The metric-owned policy defined in context-records-v1
supplies exact-by-default tolerances and half-even display. Values are compared before
rounding, with no floating-point conversion. Null is `unknown`.

`source_relationship` is separate: an identical physical project/dataset/table is
`shared`, including through another connection. A currently valid reviewed overlap in
upstream origin IDs is also shared. Independence requires submission-time snapshots
and complete, active, current, digest-matched declarations for every source on both
sides, with disjoint upstream sets. Missing, withdrawn, superseded or incomplete
knowledge cannot establish independence. No second source is discovered or queried.

`independent_corroboration` is agreement/disagreement only for a comparable non-null
numeric assessment, independent sources, both current methods, and both current review
assessments reading verified within their evidence-age bounds. Failed computation,
rejected/withdrawn review, stale evidence or missing policy stays non-corroborating.
An endorsement cannot erase existing failed/missing evidence. Original answer hashes
and their recorded corroboration fields stay untouched.

The checker identifies the actual running executable with SHA-256. Its ID is
`phoenix.analytics-comparison`, version `1`; configuration SHA-256 hashes the UTF-8
string `phoenix.analytics-comparison/v1;scope=exact;relative=max_magnitude;boundary=inclusive;rounding=half_even;lineage=submission_current;eligibility=current_verified`.
Unknown body/query fields and machine credentials are refused; responses are no-store.
No comparison history, endorsement, job, source binding, model request or audit mutation
is created by this read operation. UI adoption requires its own screen walkthrough.
