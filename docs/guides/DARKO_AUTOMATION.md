# DARKO automation research

Checked November 7, 2026 against official documentation. Account and hosted verification are recorded in the operation sections below.

## Private Actions and zero spending

- GitHub Free currently includes **$12/month shared compute** and 500 MB artifact storage. At the documented Linux 2-core rate of $0.006/minute, that equals 2,000 minutes if nothing else consumes the shared compute allowance. Private Actions, cloud sandboxes, and applicable Copilot review execution share compute. Cache storage has a separate 10 GB/repository allowance. [Included usage](https://docs.github.com/en/billing/reference/product-usage-included), [Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions)
- GitHub documents blocking compute after the included allowance is exhausted when there is no valid payment method. With a payment method, verify an applicable Actions budget with `prevent_further_usage=true` or the UI's stop-usage option. Alert-only budgets permit overages. A newly created budget excludes earlier usage in that billing cycle. Account payment, existing usage, and actual stop settings remain unverified. [Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions), [Budget controls](https://docs.github.com/en/billing/how-tos/set-up-budgets), [First-cycle limitation](https://docs.github.com/en/billing/concepts/budgets-and-alerts)
- The documented organization REST interface supports `GET/POST /organizations/{org}/settings/billing/budgets` and `GET/PATCH /organizations/{org}/settings/billing/budgets/{budget_id}`. Relevant fields are `budget_amount`, `prevent_further_usage`, `budget_type="ProductPricing"`, `budget_product_sku="actions"`, and organization/repository scope. Read/write require organization Administration permissions accordingly. A GET example represents a zero-dollar blocking budget. Its creation/enforcement here is untested. The documented `user` scope applies to organization AI-credit/premium-request budgets, so it does not establish a personal-account Actions budget endpoint. [Budget API](https://docs.github.com/en/rest/billing/budgets)

## Trusted workflow upload

GitHub provides `iss`, customizable `aud`, `repository_id`, `ref`, `workflow_ref`, `event_name`, `exp`, `nbf`, and `jti`. The upload job needs `id-token: write`, plus `contents: read` when checking out code. Request an explicit upload audience through `core.getIDToken(audience)` or GitHub's documented token-request environment interface. `job_workflow_ref` identifies a reusable workflow and has different semantics. [OIDC reference](https://docs.github.com/en/actions/reference/security/oidc)

Recommended trust policy, inferred from these claims and Worker capabilities

1. Verify signature with an allowed algorithm and GitHub JWKS, selecting the trusted key by `kid`. Pin issuer `https://token.actions.githubusercontent.com` and an exact application-specific audience. Validate token times.
2. Require the configured immutable `repository_id`, `ref="refs/heads/main"`, and exact `workflow_ref="OWNER/REPO/.github/workflows/FILE.yml@refs/heads/main"`. Resolve those placeholders before implementation.
3. Allow only intended `schedule`/`workflow_dispatch` events, validate the uploaded data, and make writes idempotent. A bearer JWT can be reused within its validity window, so claim validation alone does not prevent replay.

GitHub publishes its JWKS location through discovery. Workers supports JWK import and RSA signature verification through native Web Crypto. This supports custom Worker ingress authentication with short-lived workflow tokens. [GitHub discovery](https://token.actions.githubusercontent.com/.well-known/openid-configuration), [Worker Web Crypto](https://developers.cloudflare.com/workers/runtime-apis/web-crypto/)

## Minimal implementation comparison

| Option | Implementation and authority |
|---|---|
| Cloudflare API-token secret | Shorter uploader using D1 REST SQL and a stored Cloudflare token with write authority. Requires secret provisioning and rotation. The documented API authenticates with Cloudflare credentials. [D1 query API](https://developers.cloudflare.com/api/resources/d1/subresources/database/methods/query/) |
| OIDC-validated Worker | More verification code for JWKS, claims and expiry. The workflow sends a short-lived GitHub JWT to a narrow Worker upload route, which writes through its existing D1 binding. Native Web Crypto supplies cryptography, while application code supplies trust policy. [D1 binding](https://developers.cloudflare.com/d1/worker-api/), [Web Crypto](https://developers.cloudflare.com/workers/runtime-apis/web-crypto/) |

For the requested upload without a stored Cloudflare secret, the second option fits the existing Worker architecture. Remaining decisions are the repository ID, exact workflow path, audience, replay/idempotency policy, account billing stop verification, and live authentication tests. DARKO snapshot licensing and collection permissions require their own established authorization.

## Implemented operation

The scheduled workflow runs hourly at minute 17. GitHub Free and an existing
account-level $0 Actions budget marked Usage blocked were verified in the signed-in
billing UI on November 7. The meter showed no usage for the current month. This
keeps paid overage blocked; other projects can still consume the shared allowance.
The hourly cadence leaves more included runtime than a private workflow every
15 minutes. A manual dispatch can force a CSV download.

The job checks for remaining games before installing tools. When games remain,
it reuses private normalized player inputs, checks the official source edition,
and downloads through the ordinary CSV control when the edition advances or its
last acquisition is over 24 hours old. It then rebuilds current rotations through
the existing R implementation. Anonymous callers cannot read the private source
or publish updates. GitHub authenticates the main workflow using a short-lived
OIDC token; the repository holds no Cloudflare account token.

Publication validates the whole candidate and matches games to the fresh ESPN
schedule. A single guarded database statement publishes source and slate together.
Good individual games retain their own source timestamps if another matchup fails.
Predictions still expire at source limits and tipoff. The immutable forecast ledger
records each estimate's actual input timestamps. Failed runs appear in GitHub
Actions, and daily source failures fail the job after any valid cached-data recovery.

Operational limits include GitHub scheduling delays, shared free compute capacity,
changes to DARKO's export control, and publisher delays. These are monitored through
workflow failures and the source dates returned with live DARKO estimates.


## Hosted verification on November 7

The [first hosted run](https://github.com/nanu731/nba-match-predictor/actions/runs/42346583519)
completed in 72 seconds. It downloaded the official source, prepared all seven
scheduled games, and saved fourteen DARKO win/score forecasts before tipoff.
The live API returned all seven estimates with ratings through November 5.

The [repeat hosted run](https://github.com/nanu731/nba-match-predictor/actions/runs/42346777785)
completed in 67 seconds. The source acquisition timestamp and content hash were
unchanged, confirming source reuse. The source and rotation refresh succeeded,
and the original fourteen forecast records remained intact. Anonymous access to
the private automation endpoint returned HTTP 401. Sixty-nine Node tests and the
five R preparation test groups passed, including malformed input, source/date
regression, partial-game retention, and concurrent-publication checks.
