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
