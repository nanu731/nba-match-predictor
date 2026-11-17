# Evidence implementation council — November 16, 2026

Decision: build tasks 6–12 from retained records without changing forecasting or betting rules. Five independent advisors reviewed the decision, followed by five independent anonymous peer reviews. These are implementation opinions, not model-performance grades.

## Chairman verdict

Preserve each target’s model identity, game identity, issuance and horizon. Compare common games while disclosing unequal observation times. Paired sportsbook evidence must use the model probability saved with that quote; a closing quote cannot become an entry price. Missing records stay missing. Expose allowlisted aggregates and timestamps, not private rating snapshots or raw trial payloads. Begin revision history with the immutable early/final120 checkpoints; do not claim a complete history. No new dependency or database table is needed for these retained-data views.

## Retention audit

- Forecasts: first eligible win/score record per deployment, game and early/final120 horizon; immutable prediction and source JSON.
- Observed games: first identity and observation; latest status/result. Identity checks include teams and tipoff.
- Forecast observations: last attempt reason per horizon; previous failure attempts are overwritten.
- Cache: daily schedules and rotations may be overwritten; no complete historical rotation ledger.
- Results: latest verified final can replace an earlier result. Saved betting settlements remain immutable.
- Recovered Team estimates: verified original pregame ledger. Replays: generated later from prior game dates. Rebuilt DARKO: calculated using retained pregame inputs, separately labeled.
- Betting: one saved capture per game, fixed candidate trials and immutable settlements. Its eligibility/price coverage is a different cohort from Archive forecasts.
- Market close: retained named DraftKings closing reference from ESPN; cannot imply same-book fills or guaranteed profit.

## Advisors

### risk

The main risk is producing attractive comparisons from records that answer different questions. `readArchive()` can combine saved forecasts, recovered estimates, replay and reconstructed DARKO; its compact output also drops forecast identity and much source provenance. Do not build new evaluation summaries from that mixed shape without carrying an explicit evidence kind and immutable forecast key.

Require one declared date scope, target, evidence kind and horizon policy per aggregate. Count unique games, separately show each model's coverage, and calculate superiority comparisons only on their intersection. Win and score coverage need separate denominators. Prefer matched capture horizons; otherwise expose issuance-time differences rather than calling the comparison timing-equivalent. Freeze calibration bins and probability clipping conventions before inspecting results; show counts, no fitted calibration curve or unsupported certainty.

The coverage funnel must not imply nationwide schedule completeness: `observed_games` contains enrolled pregame games, while archive results can recover games missed entirely. Label the universe “known scheduled games,” reconcile missing captures against that universe, and retain “unknown reason” when observations were overwritten or absent. Last successful collection is not last attempt.

Betting snapshots retain contemporaneous quotes, enabling same-side shopping comparisons now. They do not establish a named closing reference: current quotes cannot backfill CLV. Show missing coverage and start prospective close capture only with an explicit time window. Profit/drawdown requires actual frozen paper selections; compare reference-book returns on identical sides and identical covered games, with voids excluded and pending distinct.

Existing forecast rows preserve first early/final120 records, not every revision; observations are overwritten. Display these as retained checkpoints, never a full change history. Attribute changes only from retained inputs. Public game details need an allowlist of safe derived fields, never raw source payloads.

Skipped runtime/database verification; actual retained coverage remains unverified.

### principles

The actual need is to revisit a game and understand what was known beforehand, what happened, and which comparisons are justified. Build every summary from that same saved game record; presentation should never supply missing evidence.

1. Give each displayed estimate an explicit family, provenance, issue time and grading identity. `readArchive()` currently selects targets independently and strips model IDs/horizons; preserve those identifiers before presenting one apparently unified forecast or comparing revisions. Label historical Team replay and reconstructed DARKO as separate evidence classes everywhere, including counts.
2. Derive coverage from unique scheduled game IDs within a declared collection period. Count on-time capture, valid forecast, valid quote, settlement and training eligibility separately; these are not automatically one nested funnel. A missing observation means unknown, not a diagnosed collection failure. Keep last successful retrieval distinct from latest attempt.
3. Daily recaps can ship now from verified finals plus saved pregame estimates. Grade win, margin and total on their own available subsets and show each denominator. Compare models on the intersection of genuine pregame records with compatible timing; disclose timing differences rather than implying identical information. Use fixed calibration bins and counts, with no inferred basketball causes or confidence claims.
4. Publish retained trial payloads/evaluations, original decisions and prices before adding analytics. Best-price scenarios use the same side and contemporaneously valid quotes. CLV requires a named retained closing reference linked to that frozen decision; absent references remain unavailable. Profit/drawdown require settled actual paper selections and chronological ordering, with missing quote coverage visible.
5. Existing horizon forecasts are sparse saved observations, not complete revision history. Show their actual timestamps; persist future meaningful changes only with bounded retention. Current reports cannot explain historical changes. Expose allowlisted derived fields, never raw private DARKO CSVs.

Skipped live database inspection and implementation; retained historical coverage remains unverified.

### upside

The biggest useful opportunity is one auditable game record reused by Archive, Today links, recap and calibration. Existing forecasts preserve first eligible early/final120 records, while Archive already identifies reconstructed DARKO and Team replays. Expose those identities and timestamps explicitly; do not create a second grading rule in each screen.

Build coverage from unique scheduled game IDs, with separate model/target and price stages. Observed games are only the enrolled slate, not proof of complete league coverage; label missing collection reasons unknown when no retained observation explains them. Preserve postponed/void outcomes outside the graded denominator. This makes the coverage view useful immediately without promising complete history.

A compact date recap can ship now from saved final games: graded/available counts, margin and total absolute errors, and linked largest misses. Make model comparison use the intersection of genuinely saved pregame records at a declared horizon; show each model's full coverage beside that intersection. Fixed probability bins should retain counts and raw expected versus observed wins without fitted curves or confidence claims. Replays and reconstructions remain separately selectable evidence.

Betting already stores original paired quotes, eligible passes, immutable decisions and trial evaluations. Publish that full trial ledger and observed best-price/minimum-price arithmetic now. Price-shopping comparisons must hold selected sides and stakes fixed and disclose missing reference quotes. Closing-line analysis requires prospectively retained named-book quotes with a fixed pre-tipoff cutoff; existing capture quotes cannot become fictional closes. Profit/drawdown appears only for actual saved paper selections.

Revision history should initially show retained early/final120 records, explicitly noting these are first captures rather than every revision. Future bounded snapshots can add changes prospectively; never infer historical causes from today's reports. Shared game detail should whitelist derived inputs, preserve unknown availability, and never serialize private DARKO CSV payloads.

Skipped: new research, dependencies, and database mutations. Risk: deployed D1 coverage was not inspected; retained-field availability must be verified before displaying aggregates.

### outsider

From a first-time reader’s perspective, the smallest trustworthy design is one linked game record and a few plainly scoped summaries, using the existing sections. Every number should answer “which games, which forecast, saved when?” without opening methodology.

- Coverage must count unique scheduled games for a named date range, then disclose capture, forecast, price and settlement availability separately. These sets are not necessarily a single shrinking funnel: a final can exist without a valid forecast. “Training eligible” is policy-specific. A missing record proves absence, not a collector failure; use “reason unknown” unless retained evidence identifies the cause.
- A game link should default to the immutable record used for grading and clearly separate current estimates. Pin model family, target, horizon, issuance time and evidence type. Never substitute today’s player reports for historical assumptions. Show unknown report coverage explicitly; expose approved summaries, never private CSVs.
- Daily recap denominators must follow its date/team filter. Compare models only on the same games and compatible capture horizons, while showing each model’s excluded-game count. Keep replay and reconstructed evidence separately selectable. Prespecify probability bins; show their counts, expected wins and actual wins without smooth curves or unsupported certainty.
- Existing betting tables retain trials and decisions: display all completed evaluations and their boundaries. Price shopping and closing comparisons require the exact frozen side, named book/source and observable timestamp; missing quotes stay missing. Report paper profit only from settled official selections, with pending/void counts and a declared chronological ordering for drawdown. Positive closing movement is not profit evidence.
- Revision history starts where retained versions start. Distinguish a model fallback from a revised estimate; explain causes only from saved inputs. Begin prospective bounded snapshots instead of reconstructing a curve.

Not checked: production database completeness or live browser behavior. Main risk: apparently comparable percentages can describe different evidence cohorts.

### executor

Implement read-only projections over existing records before adding storage. The durable tables already support useful coverage, recap, and trial history; `readArchive()` currently discards model/horizon/source detail needed for trustworthy comparisons.

1. Retain explicit evidence kind, target, horizon, model ID, issuance time, and source provenance in public allowlisted summaries. Keep win and score availability independent. Define coverage from unique enrolled/scheduled game IDs, not forecast rows; distinguish outside-collection games, missing records, known withheld reasons, and unknown causes. `forecast_observations` is overwritten, so it cannot establish every historical failure.
2. Reuse Archive game details as the shared destination. Link by verified game identity and saved-record identity; show live forecasts separately. Historical player exclusions and score decomposition appear only when retained inputs reproduce them. Never substitute current reports or expose raw DARKO CSVs.
3. Derive recap and calibration from the same explicit cohort function. Require verified finals and genuine pregame records; show denominators per target. Compare models on intersecting game IDs with declared horizon/timing, then show each model’s broader coverage separately. Fix probability bins before inspecting results; display counts and unsmoothed rates without significance claims. Replays and reconstructed DARKO remain separate.
4. Expose all `betting_trials` and evaluations, with frozen training/test boundaries. Price shopping uses original decision quotes and the same selected side; missing reference-book quotes remain missing. Join named `market-close` records directly after identity/tipoff checks: `readVegas()` merges closing fields into presentation quotes and is unsuitable as the immutable entry-price source. Label source-reported closes and paper returns. Plot profit/drawdown only for actual saved selections, ordered consistently, with pending/void counts.
5. Existing early/final120 forecasts are sparse checkpoints, not full revision history; daily winner revisions cover only that selection. Show retained checkpoints honestly; collect bounded meaningful future changes through scheduled writers only.

Skipped live database/browser verification. Risk: historical storage cannot support fabricated timing, lineup causality, or complete revision curves.

## Anonymous peer reviews

Mapping after review: A outsider, B upside, C risk, D executor, E principles.

### Peer 1

Strongest: D. It connects the evidence rules to concrete implementation hazards: information lost by `readArchive()`, overwritten observations, and closing fields merged into presentation quotes. Its read-only-first approach and shared cohort logic offer a small, coherent delivery path without manufacturing history.

Biggest blindspot: B’s claim that recap and price-shopping views can “ship now” outruns its admitted lack of database inspection. Stored fields do not establish usable coverage, quote contemporaneity, or trustworthy joins. Conversely, C’s insistence on prospective closing capture may overlook the retained `market-close` records D identifies. That disagreement needs direct schema/data verification before storage work is justified.

What all missed: an explicit acceptance gate for each view. Before publication, select a few real games and trace displayed values to immutable forecast, quote, and result identities; check duplicate joins, postponed tipoffs, revised results, and target-specific missingness. Specify which timestamp establishes pregame eligibility and whether corrected final scores update grades or preserve a prior version. Their policies are sensible, but none defines the smallest executable proof that the resulting display honors them.

Not checked: repository or live data. Risk: response-specific implementation claims remain unverified.

### Peer 2

Strongest: D. It connects evidence requirements to concrete read paths and storage behavior, especially the distinction between original entry quotes and presentation quotes containing closing fields. Its recommendation to inspect retained `market-close` records is more useful than assuming closing-line analysis must wait for new collection. It gives an implementable sequence without new storage.

Biggest blind spot: E’s instruction to publish retained trial payloads before analytics. A payload is not a public display contract: it can contain private source material, excessive detail, or fields with misleading semantics. Its later derived-field allowlist should explicitly govern trials, decisions and evaluations too. More broadly, every response leaves its “can ship now” claims conditional on unverified retained data.

What all missed: a concrete settlement and reproducibility contract. Define pushes, cancellations, reschedules, corrected finals, stake units, odds conversion and deterministic ordering of simultaneous settlements before reporting returns or drawdown. Record the cohort policy/version and the result snapshot used, so a published recap can be reproduced after data corrections. Finally, specify one small fixture containing mixed evidence, missing quotes and corrected outcomes to verify that public totals, game details and exclusions agree.

Not checked: repository or live data. Risk: the five responses’ factual implementation claims remain unverified.

### Peer 3

Strongest: D. It converts the shared evidence principles into a minimal implementation path: read-only projections, one cohort function, shared Archive detail, and scheduled writers only for future history. Its warning that readVegas() merges closing values into presentation quotes identifies a concrete way entry-price evidence could silently become contaminated. Unlike the other responses, it also recognizes potentially retained market-close records without assuming they constitute verified closes.

Biggest blind spot: E’s instruction to publish retained trial payloads. Its later allowlist requirement is good, but does not explicitly constrain those payloads; a developer could expose internal or private fields while following the earlier instruction literally. Public trial summaries need the same field-level allowlist as game details. E also assumes a scheduled-game universe more confidently than B or C, which acknowledge enrollment and recovery gaps.

What all missed: a concrete acceptance contract for joins and aggregates. They specify desirable metadata but do not define how conflicting game identities, duplicate settlements, changed tipoff times, or missing forecast keys prevent a record from entering an aggregate. Before implementation, require one small fixture demonstrating those exclusions and that displayed denominators reconcile to linked game records. None independently verifies the retained data needed to promise immediate delivery.

### Peer 4

Strongest: D. It turns the shared evidence principles into a small implementation sequence and identifies a concrete contamination hazard: presentation quotes may merge closing fields into entry prices. Its shared cohort function and saved-record links would prevent screens from silently adopting different grading rules. Its claim that usable market-close records already exist still needs verification.

Biggest blind spot: B’s recommendation to publish the “full trial ledger” and E’s “retained trial payloads” lack a public-field contract. Their private-data protection focuses on game details, while trial payloads are another possible disclosure path. All public projections need an allowlist, including experiment metadata and nested payloads.

What all missed: an explicit correction policy for changed results, rescheduled tipoffs, and mistaken game joins. Immutable forecasts alone do not make grading reproducible if settlement or identity mappings change underneath them. Preserve the original decision, expose the settlement version and correction timestamp, and recompute summaries consistently. Also specify one acceptance example tracing a displayed aggregate back to its exact included records and exclusions.

Not checked: repository or database claims. Risk: recommendations depend on unverified retained fields.

### Peer 5

Strongest: D. It turns the shared provenance concerns into an implementation boundary: read-only projections, one cohort function, immutable entry quotes, and direct closing-record joins. Its distinction between presentation quotes and original decision prices identifies a concrete way apparently sensible CLV calculations could silently use the wrong baseline. Those repository claims still require verification.

Biggest blind spot: B. Requiring prospective closing capture categorically may overlook retained named closing records, which D says already exist. The safe first step is to inventory and validate those records, then collect missing coverage prospectively. Otherwise the proposal adds storage work and unnecessarily withholds legitimate historical comparisons. B also needs an explicit public-field allowlist when publishing the trial ledger.

What all missed: a small executable acceptance contract. They describe trustworthy displays but do not specify checks demonstrating that filters preserve denominators, mixed evidence cannot enter matched comparisons, immutable decisions survive later updates, and private fields never reach public responses. Settlement corrections also need a declared policy: a corrected result can change a recap without changing its frozen forecast. One representative fixture containing missing targets, mismatched horizons, a void, and a corrected final would make these promises reviewable without a broad testing project.
