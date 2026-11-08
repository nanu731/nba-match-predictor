# Website security

Reviewed November 8, 2026. This file records the protections in the current source
and the work a maintainer must keep doing. Markdown does not enable security, and
no audit can guarantee that a website has no vulnerabilities.

## Database access and row-level security

**Native database row-level security is not enabled.** This project uses
Cloudflare D1, whose SQL engine is SQLite. D1 does not document PostgreSQL-style
row policies, and SQLite does not implement database `GRANT`/`REVOKE` roles. Adding
`ENABLE ROW LEVEL SECURITY` or `CREATE POLICY` to this database would not provide
the requested protection. See [D1 SQL](https://developers.cloudflare.com/d1/sql-api/sql-statements/)
and [SQLite's omitted features](https://www.sqlite.org/omitted.html).

The app has no visitor accounts or tenant-owned records. Its forecasts and
basketball reports are public. The applicable boundary is application
**authorization**, enforced by the Worker:

| Data/action | Visitor | Authorized refresh workflow |
| --- | --- | --- |
| Published forecasts, results, schedules, reports and model explanations | GET through named API routes | GET |
| Query arbitrary SQL or choose a database table | Denied | No application endpoint |
| Read the raw DARKO rating cache | Denied | Authenticated GET on the automation route |
| Publish a rating/rotation update | Denied | Authenticated POST, validated payload and single-use token ID |
| Change saved daily picks or archived forecasts through a public API | Denied | No public mutation route; server collection rules govern writes |
| Administer D1 or deploy code | Denied | Separate Cloudflare account/API permissions, outside visitor APIs |

The browser receives no database credentials or D1 binding. Fixed queries use
bound values and validated dates/team IDs; requests cannot select arbitrary rows,
tables or SQL. The Worker still has database write capability for scheduled and
authenticated publication. This is not independently enforced database RLS, and a
compromised Worker or privileged Cloudflare account could bypass application rules.
[D1 bindings](https://developers.cloudflare.com/d1/worker-api/d1-database/)
and [prepared statements](https://developers.cloudflare.com/d1/worker-api/prepared-statements/).

If accounts, saved bets or private per-user data are added, stop before storing
that data: introduce a verified user identity and ownership authorization on every
read/write. Choose a database with native RLS if independent row policies are a
requirement. Never trust a client-supplied owner ID as authorization. No migration,
new login system or paid database was introduced for the current public dashboard.

## Enforced request controls

`cloudflare/src/security.mjs` and `worker.mjs` enforce:

- A named API-route and query-parameter allowlist. Unknown parameters, duplicate
  parameters and request URLs over 2,048 characters are rejected before database
  access. Existing date, team and rest validation still applies.
- Public API methods are GET only. Rejected methods return 405 with an `Allow`
  header. The authenticated automation route accepts GET and POST.
- Refresh uploads require `application/json`, a JSON object, at most 512 KiB,
  and completion within 15 seconds. Both declared length and streamed byte count
  are checked; malformed JSON/UTF-8, oversize bodies and timeouts are rejected.
- Public errors omit database exceptions, tokens and request bodies.
- Fixed source URLs and source validation constrain upstream fetches. No endpoint
  fetches a visitor-supplied URL.

API responses send JSON, `nosniff`, `no-store` and no permissive CORS header. A
cross-origin browser cannot use its cookies to publish: there are no visitor
session cookies or public mutation endpoints, and publication requires an explicit
workflow bearer. CORS is not authorization; non-browser clients can read the
intentionally public data.

## Automation authentication and replay

`darko-refresh.mjs` verifies the GitHub RS256 signature against GitHub's fixed HTTPS
signing-key endpoint. It checks issuer, exact audience, immutable repository and
owner IDs, main branch, exact workflow/ref, permitted event, nonempty bounded
`jti`, issuance/not-before/expiration and a maximum ten-minute token lifetime.
Untrusted token claims alone cannot authorize a request.
[GitHub OIDC claims](https://docs.github.com/en/actions/reference/security/oidc).

A valid POST consumes its verified issuer/token-ID digest in D1 before publication.
The atomic unique insert permits one publication attempt, including under
concurrent requests or different JWT encodings with the same token ID. The database
clock checks expiration at insert time. Cleanup deletes only expired
`refresh-used:` authorization markers; it does not delete forecasts, model data or
rating caches. Raw bearer tokens are not stored. A rejected publication still
uses that authorization: a retry needs a fresh GitHub token. The existing refresh
script obtains tokens for its requests.

Authenticated GET remains reusable during validity. Single-use POST does not stop
an attacker who steals a fresh token from racing its legitimate owner, or an
attacker who controls the permitted workflow from minting fresh authorizations.
Repository and Cloudflare account access remain important trust boundaries.
Snapshot identity/range/freshness checks, monotonic-source checks and atomic rating
publication still apply after authentication; authentication does not make an
arbitrary payload trustworthy.

Signing-key fetch attempts have a one-minute per-isolate cooldown, including failed
and concurrent attempts. Known cached keys remain usable until their cache expires;
a cold or unsuccessful refresh fails closed. A newly rotated key may require a
retry after the cooldown. This limits key-fetch amplification, not all API abuse.

## Abuse limits and the zero-dollar constraint

The Worker provides a bounded, in-memory fixed-window throttle: 180 public API
requests and 20 automation requests per client key per minute per isolate. It uses
Cloudflare's connecting-IP header, or a shared fallback bucket where unavailable.
Counters use at most 2,048 entries. They are not logged or persisted in D1; an entry
can remain in memory until replacement or isolate shutdown after its window ends.

**This throttle is best effort.** Multiple isolates, distributed clients, counter
eviction or restarts can exceed it. Shared IP addresses can also cause false
positives. It is not a distributed rate limit, a spend cap or DDoS protection.
429 responses include `Retry-After`. See [Cloudflare's IP-header semantics](https://developers.cloudflare.com/fundamentals/reference/http-request-headers/#cf-connecting-ip).

No paid WAF rule, durable counter service or native rate-limiting binding was added.
A stronger edge policy needs a separate account/plan check; it has not been
silently enabled. Public requests can still exhaust Worker/D1 free quotas and make
the service unavailable. Cloudflare's platform protection does not guarantee app
availability. Keep this project on its approved free plan; do not enable billing
or paid add-ons as a response to quota pressure.
[Worker limits](https://developers.cloudflare.com/workers/platform/limits/),
[pricing](https://developers.cloudflare.com/workers/platform/pricing/),
[native rate-limit scope](https://developers.cloudflare.com/workers/runtime-apis/bindings/rate-limit/).

## Browser protections

Static pages/assets use `cloudflare/public/_headers`; Worker JSON responses set
headers themselves because static `_headers` does not cover generated responses.
[Cloudflare header behavior](https://developers.cloudflare.com/workers/static-assets/headers/).

- CSP restricts page scripts and connections to this origin, and images to this
  origin and ESPN's image CDN; it blocks plugins, base-URL changes, framing and
  HTML form submission. JSON responses use a stricter `default-src 'none'` policy.
- `frame-ancestors 'none'` and `X-Frame-Options: DENY` prevent framing.
- HSTS requests HTTPS for one year on the served hostname, without preload or
  `includeSubDomains`; browsers ignore this on ordinary HTTP development URLs.
- `nosniff`, referrer policy, restricted browser permissions, same-origin resource
  policy and same-origin opener policy reduce unintended browser exposure.
- External text is escaped before HTML insertion. Picks source links now allow
  only the exact expected HTTPS ESPN/FanDuel paths; other source links and team
  logos retain their existing allowlists. Blank-tab links use `noopener`.

Inline styles remain allowed because the probability bars use inline widths.
Inline scripts and `eval` are not allowed. CSP supplements escaping and URL
validation; it does not replace them. Do not remove the style allowance without
changing and checking those bars. These controls do not create encrypted end-user
storage or protect against an authorized publisher supplying plausible false data.

## Maintenance and incident response

- Keep `package-lock.json` and pinned workflow action SHAs under review. The
  workflow uses minimum GitHub permissions, a timeout, serialized runs,
  non-persisted checkout credentials and `npm ci --ignore-scripts`.
- Do not commit environment credentials, private keys, raw caches, local databases
  or bearer tokens. Local environment variants and key files are ignored. Treat
  ignore rules as accident prevention, not a secret scanner or access control.
- Run the existing tests, deployment dry run, browser regressions and dependency
  advisory audit after relevant changes. Audit the lockfile again when updating it;
  today's advisory result does not prove future safety. R package installation in
  CI still has a reproducibility/supply-chain limitation described in the research.
- If publication is suspected compromised, stop the refresh workflow and revoke
  affected account/workflow access first; inspect changes, restore trusted code
  and source snapshots, then resume. Use D1 recovery only after checking the
  account's actual recovery window. Do not overwrite immutable prediction history
  to disguise an incident.
- Before future accounts/private data, reassess authentication, ownership checks,
  cookie/session/CSRF controls, data minimization and retention. They are not
  claimed as implemented features of this account-free site.

Report vulnerabilities privately to **[happybuddha1008@gmail.com](mailto:happybuddha1008@gmail.com)**.
Include the affected URL or revision, steps to reproduce, and the expected and
actual behavior. Do not post credentials or exploit details in public issues.
This contact was supplied by the owner; no response-time commitment is implied.

## Verification and limits

Tests cover method/query rejection before database access, SQL-injection-shaped
input, header consistency, safe links, upload format/size/time boundaries, OIDC
identity/signature, token-ID replay/concurrency, expiry, scoped marker cleanup and
key-refresh throttling. Existing tests cover model/data integrity and immutable
forecasts. Browser checks exercise the dashboard under the new headers.

This is source hardening, documented research and regression testing. It is not a
full penetration test, historical secret audit, Cloudflare/GitHub account/MFA
verification or a guarantee against unknown vulnerabilities. No native RLS,
private-user isolation, guaranteed distributed throttling or paid security product
is claimed. See the [primary-source research](docs/research/WEBSITE_SECURITY.md).

Verification record for this change: 148 automated tests passed, deployment dry
run passed, and Picks/Upset/Archive desktop/mobile browser checks passed. The npm
advisory service reported zero known vulnerabilities for the existing lockfile at
check time. A limited scan of 222 current tracked text files found no high-confidence
private-key or GitHub-token patterns; it did not inspect full Git history or
constitute a comprehensive secret audit. An independent source reviewer found no
material bypass in the implemented changes. Live deployment and refresh verification
are recorded separately when performed.

Live checks after publication confirmed the page/API headers, 405 on visitor writes,
401 on unauthenticated rating-cache access, and 400 on duplicate query parameters.
The real GitHub DARKO workflow completed its authenticated publication step under
the new controls: [verification run](https://github.com/nanu731/nba-match-predictor/actions/runs/42515513945).
