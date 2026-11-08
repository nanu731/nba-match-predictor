# Website copy review · November 8, 2026

Three independent AI reviewers assessed all seven website tabs and their menus,
using the reader perspectives requested by the user. They applied editorial
standards to clarity and unnatural phrasing; these are not human user studies,
professional credentials, reliable AI-authorship detection, or forecast-accuracy
scores. Each reviewer kept the same rubric between rounds. No target score was
requested for this copy review.

## Scores and reviewer summaries

| Perspective | First pass | Revised copy |
| --- | ---: | ---: |
| High-school education, no statistics background | 79 | 87 |
| Basketball fan and sports bettor | 73 | 86 |
| Basketball analytics reader | 84 | 94 |
| Average | 78.7 | 89.0 |

### High-school reader

Rubric: comprehension 30; explanations beside numbers 25; labels and instructions
20; natural, economical prose 15; consistent terminology 10.
First-round breakdown: 23, 19, 16, 13, 8. Revised: 26, 22, 17, 13, 9.

**First-round summary:** The site usually explains what its predictions mean and
handles missing records honestly, but several labels and explanations assume
knowledge of statistics, betting, or the underlying software. Repeated technical
qualifications and generic factor descriptions make some sections harder to read
than their basketball content requires.

**Revised-copy summary:** The revised copy explains the model choices, injury
labels, missing forecasts and chart measures substantially better, and most
everyday tasks now read clearly for someone without statistics training. Remaining
deductions concern dense technical explanations, a few vague labels and wording
that still makes readers translate software terminology into ordinary language.

### Basketball fan and sports bettor

Rubric: natural, direct prose 30; basketball/betting clarity 30; navigation and
scanning 25; useful explanations and empty states 15.

**First-round summary:** The site generally explains probabilities honestly and
makes games easy to find, but too much copy sounds like a research implementation
explaining itself to its developer. Unexplained player statuses, ambiguous betting
labels, repetitive disclosures and generic matchup explanations make ordinary fan
questions harder to answer than they should be.

**Revised-copy summary:** The revised site answers ordinary fan questions more
directly, defines injury labels, distinguishes model estimates from betting lines,
and clearly identifies which model each section uses. Remaining friction comes
mainly from dense research disclosures, a few ambiguous labels and summaries, and
older saved error messages that still expose internal terminology.

### Basketball analytics reader

Rubric: clarity and naturalness 30; statistical precision 30; navigation and
labeling 20; consistency across sections 20.
First-round breakdown: 25, 25, 17, 17. Revised: 28, 28, 19, 19.

**First-round summary:** The writing generally uses direct basketball language,
explains uncertainty honestly, and distinguishes saved predictions from
retrospective estimates. It loses points for several descriptions that blur model
differences, administrative wording in failure states, and repeated qualifications
that make the deeper sections harder to read.

**Revised-copy summary:** The revised copy reads naturally, gives readers clearer
model boundaries, and resolves the material inconsistencies around injuries,
score disagreements, archive errors, and comparison totals. Remaining deductions
concern minor repetition, dense methodology passages, and a few labels that still
require readers to infer their statistical meaning.

## Findings and corrections

| Section | Reported difficulty or unnatural wording | Correction |
| --- | --- | --- |
| Today | Generic DARKO reason promised a matchup explanation; all-caps status; incomplete report-source label | Named the disclosure “What DARKO uses,” clarified player ratings/playing time, used sentence-case status and identified sources by model |
| Players | DTD/IR unexplained; “Injury / Not Injury Related”; repeated “matching”; team abbreviations | Expanded the status badges, used “Report details,” shortened checkbox text and used full team names where metadata is available |
| Compare | Model unnamed; implied injuries applied; Yes (1)/No (0); repeated disclosure | Named the Team model and injury exclusion, removed internal encodings, clarified recorded/chosen rest and shortened the disclosure |
| Archive | Spread sign confused betting lines; over/under implied an offered line; unexplained chart order | Used Home scoring margin and Combined points, defined them near the charts and explained that each dot is a game in game order |
| Archive | Saved win/replayed score descriptions appeared contradictory; duplicate missing reasons | Labeled win and score separately, clarified that only the replay estimate is excluded and combined identical missing reasons |
| Vegas | Zero disagreements produced awkward prose; summary scope unclear; tag and percentages could refer to different teams | Added a same-pick sentence and date-range scope note; aligned percentages with the highlighted underdog |
| Vegas | Difference direction and probability-error terms required inference | Added a difference caption and a plain-language introduction to Brier error |
| Upset Watch | Advantage implied an edge; signed sort ambiguous; percentage column said Actual wins | Used “DARKO most above sportsbooks” and “Actual win rate” |
| Upset Watch | Internal collection/expiry language and old stored errors; research terms hard to follow | Rewrote current errors, translated known older saved errors on display, simplified study/context labels and added an expected-wins example |
| Upset Watch | Long disclosure difficult to scan | Grouped it under game inclusion, saving time and results headings |
| Guide | Accuracy tables preceded basics; undefined injury evidence; score disagreement warning applied to both models | Put basic explanations first, added a model-by-section explanation, connected the injury coefficient to z and limited the disagreement warning to Team |
| Guide | Jargon and mixed subjects | Defined possessions and regression, split training/injury subjects, removed filler while retaining equations and evidence limits |

The reviewers examined the copy while edits were in progress, then reloaded the
revised site. Small follow-up corrections from their second reports were applied
after those scores: signed-sort wording, Actual win rate, stored-error translation,
chart terminology, full team names, Vegas subject alignment and disclosure grouping.
The scores above are their actual second-round scores, not inferred grades for
those final touch-ups.

## Coverage and remaining limits

All three checked the seven tabs, select options and disclosures, plus source
copy for unavailable conditional states. Team/Compare success states and populated
saved Upset Watch cards were unavailable in the live local data during review;
the reviewers inspected those states in source. Browser-only fixtures separately
exercise saved/preview/missing Upset states and Archive charts, filters and details;
these fixtures never enter the prediction database.

The Guide's optional methodology remains dense, coefficients retain their existing
display precision, and date ticks can repeat when several games share a day.
These remain presentation limits, not evidence of a prediction defect. The Vegas
tab name remains the user's requested name. External ESPN headlines and report
text are source material and were not rewritten.

Skills: Stop Slop for prose; Find Skills for skill discovery; existing ECC
accessibility guidance for clear labels and understandable controls. No dependency
was added. Model coefficients, selection evidence and historical predictions were
not changed. No production deployment or push is part of this local preview.

## Verification

- All 125 Cloudflare tests passed after the final copy changes.
- Deployment dry run passed; nothing was deployed.
- Archive browser checks passed, including filters, replay charts, pagination and mobile layout.
- Upset Watch browser checks passed, including saved context, missing records,
  failed refresh, expiry, keyboard navigation and mobile layout.
- A separate browser-only example confirmed that the Vegas summary and underdog
  tag refer to the same team, the difference caption gives its direction, and
  zero disagreements produce a readable sentence.
- Diff inspection confirmed backend changes are explanatory strings only; model
  calculations and saved data were not altered.
