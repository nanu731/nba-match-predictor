# Hosted dashboard security research

Checked November 8, 2026. Scope: the existing Cloudflare Worker, static dashboard,
D1 database, and GitHub DARKO refresh workflow. The baseline below describes the code before hardening. See [security.md](../../security.md)
for the current implemented controls and verification. This is a source review and
primary-documentation research note, not a penetration test or a claim about
Cloudflare/GitHub account settings. No deployment or account change was made.

## Decision: D1 does not supply native row-level security

D1 documents SQLite SQL semantics and its supported SQL surface, not PostgreSQL
roles or row-security policies. SQLite itself does not implement `GRANT` or
`REVOKE`. There is no documented D1 native RLS facility to enable: do not add
PostgreSQL `ALTER TABLE ... ENABLE ROW LEVEL SECURITY` or `CREATE POLICY` SQL.
This conclusion follows the documented engine and API surface; it is not a
claim that adding a `WHERE` clause creates independently enforced database RLS.
Sources: [D1 SQL statements](https://developers.cloudflare.com/d1/sql-api/sql-statements/),
[SQLite omitted features](https://www.sqlite.org/omitted.html).

The schema has forecasts, observations, results, caches, and refresh locks;
it has no user accounts or tenant-owned rows. The present requirement is public
read access to selected basketball data and restricted publication, so adding
an account system or changing databases to obtain RLS is unnecessary. If private
per-user data is introduced, revisit the authorization architecture before
storing it; the current public-data design does not provide tenant isolation.
Evidence: `cloudflare/migrations/0001_initial.sql`, `cloudflare/src/worker.mjs`.

## Implemented boundaries

- **Database access stays in the Worker.** `wrangler.jsonc` binds one D1 database
  as `DB`; browser code calls the application's API, not a SQL endpoint. Binding
  permissions are supplied by Cloudflare rather than exposed database keys.
  Knowing the database ID is not authorization. D1 HTTP administration uses
  separate API authentication. Sources: [bindings security model](https://developers.cloudflare.com/workers/runtime-apis/bindings/),
  [D1 query API authentication](https://developers.cloudflare.com/api/resources/d1/subresources/database/methods/query/).
- **Visitors cannot submit writes.** Public API routes accept GET; the automation
  route accepts GET/POST only after identity verification. Read handlers
  (`readState`, `readArchive`, `readVegas`, `readUpsets`, `readDailyPicks`) read
  stored state. Archive refresh helpers write separately through scheduled work.
  The same Worker still holds write capability: this is application enforcement,
  not a database read-only role. Evidence: `worker.mjs`, `service.mjs`,
  `archive.mjs`, `vegas.mjs`, `upset.mjs`, `picks.mjs`.
- **SQL values are bound.** Cache and date/team queries use prepared statements
  and `.bind()`. The internal bulk helper interpolates developer-chosen table
  names, not request-selected identifiers. Preserve that distinction; parameters
  protect values, not arbitrary SQL identifiers. Source: [D1 prepared statements](https://developers.cloudflare.com/d1/worker-api/prepared-statements/);
  evidence: `store.mjs` and the read handlers above.
- **Input and failure controls exist.** Date/month/team/rest validation precedes
  comparisons and history queries; automation bodies are limited to 512 KiB while
  reading the stream. Snapshot validation checks dates, finite numeric bounds,
  identities and source consistency. Monotonic source checks and a conditional
  atomic SQL update prevent stale/concurrent replacement of rating snapshots.
  Public error messages suppress internal exception details. Evidence:
  `worker.mjs`, `darko-refresh.mjs`, `lineup.mjs`, `service.mjs`, `store.mjs`.

Cloudflare documents automatic D1 encryption at rest and TLS between Workers
and D1. Those platform protections do not replace the authorization above.
Source: [D1 data security](https://developers.cloudflare.com/d1/reference/data-security/).

## Automation identity and replay

`verifyRefreshIdentity()` verifies RS256 against GitHub's fixed HTTPS JWKS URL,
then restricts issuer, exact endpoint audience, repository name, immutable
repository/owner IDs, main branch, exact workflow path/ref and schedule/manual
events. It checks issuance/not-before/expiration and rejects a lifetime over ten
minutes. GitHub documents these claims, including unique token identifier `jti`.
Source: [GitHub OIDC reference](https://docs.github.com/en/actions/reference/security/oidc);
evidence: `darko-refresh.mjs`, `darko-refresh.test.mjs`.

**Remaining limit:** the bearer is not single-use; neither `jti` nor a request
nonce is recorded. A stolen valid token can authenticate another request until
expiry, and can publish another payload if validation permits it. Freshness,
monotonic snapshots and concurrency protection reduce damage but do not prevent
replay. Keep tokens out of logs and artifacts. A persistent consumed-token
mechanism is a future response to a stronger replay requirement, not an implied
property of this implementation. The refresh script already requests a token
separately for each GET/POST. No token persistence was observed in that script.

The workflow uses read-only contents, `id-token: write`, pinned action commit
SHAs, disabled persisted checkout credentials, a six-minute timeout, concurrency
control, and `npm ci --ignore-scripts`. These are useful existing controls.
GitHub recommends minimum token privileges and full commit pinning. Permissions
for minting OIDC apply to this job, so the browser and R installation steps share
that authority; SHA pinning does not make downloaded tools or package sources
immune to compromise. R packages are installed when absent rather than restored
from `renv.lock`, which is a reproducibility limitation, not evidence of an
exploit. Source: [GitHub secure workflow guidance](https://docs.github.com/en/actions/reference/security/secure-use);
evidence: `.github/workflows/darko-refresh.yml`, `cloudflare/package-lock.json`.

## Browser headers and small follow-ups

The static `_headers` already supplies CSP, `nosniff`, referrer and permissions
policies. Its CSP confines scripts/connections to the same origin and allows
ESPN images; `style-src 'unsafe-inline'` supports current inline probability-bar
widths. Do not remove that allowance without changing and checking those bars.
`innerHTML` makes escaping external text and validating external URLs essential;
a CSP is an additional boundary, not a substitute for escaping.

Cloudflare explicitly states `_headers` does not affect Worker-generated
responses. The API helper independently supplies JSON content type, no-store and
`nosniff`; it does not inherit static CSP/referrer/permissions policies. Adding
restrictive API headers is modest defense in depth, while the rendered page
already receives its own CSP. Source: [Workers static asset headers](https://developers.cloudflare.com/workers/static-assets/headers/);
evidence: `public/_headers`, `public/app.mjs`, `src/worker.mjs`.

Small material implementation candidates, without dependencies or restructuring:

1. Reject automation POSTs with a non-JSON media type before reading the body;
   return a clear client-error status for malformed JSON. Existing authentication
   and size checks must remain before publication. This clarifies the sole write
   interface; content type is not an authentication control.
2. Add `Allow` to existing 405 responses so clients can discover supported
   methods. Include security headers in the shared JSON helper if consistent
   coverage is desired; do not claim this repairs missing document CSP.
3. Keep meaningful negative tests for wrong identity/signature, forbidden methods,
   oversized input and rejected publications preserving successful caches. Existing
   identity tests already cover several wrong claims and a tampered signature.

## Availability, zero spending, and dashboard-only checks

No visitor rate-limit binding is configured. Cache refresh locks constrain
scheduled upstream acquisition, not public API requests. Repeated public reads
can still exhaust database/Worker allowances. D1 Free exhaustion returns errors;
paid-plan excess can incur charges. Confirm the actual account plan and monitor
D1 row metrics before describing the site as protected by a zero-cost quota.
Sources: [D1 pricing and exhaustion behavior](https://developers.cloudflare.com/d1/platform/pricing/),
[Workers pricing](https://developers.cloudflare.com/workers/platform/pricing/).

If measured abuse warrants it, evaluate a native rate-limit binding for expensive
routes before adding any service. It is approximate and per Cloudflare location,
not a global spend cap; shared-IP limits can block legitimate users. Availability
and pricing must be verified for the actual account before enabling anything.
No paid protection or dependency is recommended here. Source:
[Workers rate-limiting semantics](https://developers.cloudflare.com/workers/runtime-apis/bindings/rate-limit/).

**Not verified in source:** account MFA, collaborator roles, Cloudflare API token
scope, GitHub main-branch/workflow protections, Dependabot alerts, WAF rules,
actual deployment headers, usage/plan or billing settings. Review these in their
respective dashboards; no repository diff can establish that they are enabled.
Prioritize restricting who can change the trusted main-branch workflow and who
can deploy the DB-bound Worker. Do not lock the public site behind login merely
to protect already-public forecasts.

## Implementation outcome

The subsequent hardening adds query/method allowlists, bounded local throttling,
bounded/timed JSON ingestion, explicit Worker response headers, a Picks URL
allowlist and single-use POST token IDs. It also throttles signing-key fetch
attempts, including failures and concurrent cache misses. Therefore the baseline
replay finding is addressed for publication attempts, but authenticated GET remains
reusable during validity and stolen tokens can still be raced. Isolate-local
throttling is not Cloudflare's distributed binding or a hard quota cap. Current
controls, limits and tests are recorded in the root security.md; there is still no
native D1 RLS or account/tenant isolation. No new dependency or paid service was added.
