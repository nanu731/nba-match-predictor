# Launch status

The visitor-copy cleanup is complete locally. Public deployment and an address
are **not created**. Preferred address label: `nbapredictions`; availability is
not checked or reserved. Keep the project at $0 and preserve the private repository.

## What the current app needs

- An R/Shiny process, HTTP/WebSocket connections, and the existing R dependencies.
- Outbound access to the existing ESPN and Sleeper feeds.
- Writable storage for caches, plus **durable storage** for the SQLite forecast
  ledger and prospective collection. A disposable filesystem cannot preserve those records.
- The recorded model artifacts and history; deployment must not retrain or
  reselect the prediction models.

## Hosting choice still needed

| Route | Fit and remaining work |
| --- | --- |
| Free R hosting | Keeps the current app, but provider limits and durable database storage must be resolved. Posit Connect Cloud supports R/Shiny; its Free plan specifies public GitHub repositories. Runtime-written files reset, so it is not a drop-in home for this private app and its SQLite records. |
| Cloudflare Free | Provides a provider address, but Pages/Workers do not directly run the current R/Shiny server. Adapt the serving layer and storage, preserve the fixed models, and verify parity against the R predictions before launching. |

Cloudflare Containers require a paid Workers plan. A temporary laptop tunnel is
not the proposed production launch. A provider subdomain can avoid purchasing a
domain; a new standalone registered domain is outside the $0 budget. No new
accounts, dependencies, purchases, public-source changes or deployment placeholders
have been created for this launch.

## Before publishing the chosen route

Confirm account access and address availability, verify predictions against the
R reference, exercise feeds and stale/error states on the hosted app, then test
that a restart preserves saved records. Check mobile navigation and public HTTPS.
Publish only the application assets and required data, excluding credentials,
local caches and private working files. Record the verified public URL here.

## Sources checked November 5, 2026

- [Cloudflare Workers languages](https://developers.cloudflare.com/workers/languages/)
- [Cloudflare Workers and Containers pricing](https://developers.cloudflare.com/workers/platform/pricing/)
- [Posit Connect Cloud plans](https://docs.posit.co/connect-cloud/user/account/plans.html)
- [R/Shiny support](https://docs.posit.co/connect-cloud/user/content/shiny.html)
- [Posit runtime data persistence](https://docs.posit.co/connect-cloud/user/platform/system.html#data-persistence)
