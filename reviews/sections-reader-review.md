# Picks, Upset Watch and Archive reader review

The same three AI reviewers from [the earlier copy review](copy-review.md) resumed
with their original reader perspectives and unchanged criteria. They assessed the
three updated sections, including menus, calendars, disclosures, missing data and
populated results. No target score was supplied for this round. These are copy and
usability assessments, not human studies, authorship detection, forecast-accuracy
tests or evidence of profitable betting.

## Actual scores

| Reader perspective | Initial | After main fixes | Final |
| --- | ---: | ---: | ---: |
| High-school education, no statistics background | 81 | 90 | 93 |
| Basketball fan and sports bettor | 83 | 92 | 95 |
| Basketball analytics reader | 91 | 96 | 98 |
| Average | 85.0 | 92.7 | 95.3 |

### High-school reader

Criteria: comprehension 30; explanations beside numbers 25; labels/instructions
20; natural prose 15; consistent terminology 10.

Breakdowns: initial 24/19/17/13/8; main fixes 27/23/18/13/9;
final 28/24/18/14/9.

**Final two-sentence summary:** The three sections now explain selections,
scoring conditions, missing records and filters clearly enough for the requested
beginner reader. Remaining deductions concern the density of optional statistical
details and minor wording polish, with no material issue from my six findings
still open.

### Basketball fan and sports bettor

Criteria: natural, direct prose 30; basketball/betting clarity 30; navigation and
scanning 25; useful explanations and empty states 15.

Breakdowns: initial 26/24/21/12; main fixes 28/28/23/13;
final 29/29/24/13.

**Final two-sentence summary:** The revised sections explain selection rules,
betting outcomes, model differences and filter scope clearly, with the remaining
six findings resolved. Minor deductions remain for the volume of optional
methodology and repeated qualifications, but no material copy or navigation issue
remains open from this review.

### Basketball analytics reader

Criteria: clarity and naturalness 30; statistical precision 30; navigation and
labeling 20; consistency across sections 20.

Breakdowns: initial 27/27/18/19; main fixes 29/29/19/19;
final 29/29/20/20.

**Final two-sentence summary:** The listed corrections resolve my remaining
findings, with clear spread conditions, an explicit sorting rule, and
probability-error wording that cannot be confused with expected wins. No material
copy issue remains open in Picks of the Day, Upset Watch, or Archive; the detailed
methodological disclosures still require attentive reading.

## Initial findings and corrections

| Section | Findings | Implemented corrections |
| --- | --- | --- |
| Picks | Over/Under, positive/negative spreads, covering and pushes required betting knowledge | Generated exact correctness conditions beside selections, including positive, negative, integer and half-point spreads; integer-line push explanations and a plain Push result |
| Picks | Team projected total could mean one team's score | Named the Team model and identified both teams' combined points, including the sportsbook line |
| Picks | Margin advantage implied a demonstrated betting edge; sign conventions were unclear | Used projected cushion vs. spread, added the game-specific cushion explanation and kept the distinction from a verified correctness probability |
| Picks | Strongest winner could be mistaken for best betting value | Stated that sportsbook prices and payouts are not compared |
| Picks | Empty categories gave no saving guidance | Visible saving rule, launch-day exception, and separate current/historical empty wording, without inventing the reason a forecast is missing |
| Picks | One long paragraph mixed saving, sources, history and grading | Short paragraphs under When picks are saved, Where lines come from and How results are graded |
| Upset Watch | Summary totals appeared inconsistent with searched/filtered lists | Date-range scope beside the counters; explicit cue that outcome filters use saved comparisons |
| Upset Watch | Market/Sportsbook inconsistency and administrative source wording | Sportsbook labels, simpler saved-time/source phrasing, plain stored deadline message and historical-study labels |
| Upset Watch | Probability-error terminology was difficult | Plain explanation before the existing definitions; retained the legitimate Brier/log-loss measures |
| Archive | Date icon lacked a visible label; reset was ambiguous | Date text beside the icon, Game date caption and Clear date filter |
| Archive | Generic error text, ambiguous average error label, repeated date ticks and plural error | Metric-specific actual-minus-projection descriptions and examples, Average absolute error with an average-miss gloss, unique date labels and singular final |

## Follow-up findings and corrections

The second pass gave 90, 92 and 96. The reviewers then checked these additional
corrections under their same criteria:

- Brier error/log loss are explicitly named in the lower-is-better statement;
  expected wins remains a separate quantity.
- Spread wording explains the probability of the pick being correct, rather than
  introducing the undefined term covering; repeated ranking prose was shortened.
- Source probability adjustment uses plain bookmaker-markup language.
- Archive empty-result text and combined-points legend match the menu; Team model
  wording is consistent.
- Precisely level projections say Finish level rather than Tie at 0.0 points.
- Sorting explicitly says DARKO minus sportsbook, highest first.
- Saving is described as the first successful update at or after noon.
- The desktop winner note stays directly below its explanation.
- The calendar's accessible label no longer repeats Game date twice.

All three returned with no material issue open from their findings. After the final
grades, a minor singular-pronoun ambiguity in the source explanation was corrected,
and pick conditions use “this team” to avoid incorrect singular verbs after plural
team names. No grade was inferred for those final wording touch-ups.

## Evidence and limits

The reviewers inspected local pages, conditional source and desktop/mobile captures.
The three existing browser-only scripts exercised populated picks, saved/preview/
missing Upset comparisons, outcome filters, historical records, date selection,
calendar boundaries, failed refreshes, keyboard controls and mobile layout. Synthetic
examples remained outside the database. Populated states missing from local data
were assessed using those isolated examples and source, not claimed as actual
historical records. Later passes checked the listed fixes and reused prior coverage;
they did not independently rerun the complete automated suite.

Root verification: all 136 automated tests and deployment dry run passed. Browser
checks for Picks, Upset Watch and Archive passed, including the new correctness
explanations and single-day chart labels. The copy and display changes preserve
model fitting, coefficients, frozen selections, sportsbook lines, outcome grading
and statistical calculations. No dependency, paid service, file move or data rewrite
was introduced. Physical-device testing was not performed; mobile verification used
Chrome emulation. Optional methodology remains dense and is not presented as suitable
for readers who want only the quick selections.

## Follow-up Stop Slop review: Picks and Upset Watch

At the user's subsequent request, the same three reviewers reassessed only Picks
of the Day and Upset Watch, retaining their original criteria. Root used Stop Slop
to shorten repeated qualifications, write complete introductory sentences, separate
expected wins from error measures, and simplify the total-gap explanation. No
numerical grade target was imposed.

| Reviewer | Before minor polish | Final | Disposition |
| --- | ---: | ---: | --- |
| High-school reader | 93 | 94 | Ready |
| Basketball fan/bettor | 95 | 95 | Ready |
| Analytics reader | 98 | 98 | Ready |
| Average | 95.3 | 95.7 | No material issues open |

Final criterion breakdowns, in the original order above:

- High-school reader: 28/24/19/14/9.
- Fan/bettor: 29/29/24/13.
- Analytics reader: 29/29/20/20.

**High-school reader:** The four remaining suggestions are resolved, with clearer
spread explanations, ordinary language for uncertainty, explicit filter scope and
a natural source-time statement. No material copy issue remains open in Picks of
the Day or Upset Watch.

**Fan/bettor:** Picks of the Day and Upset Watch remain clear and usable under the
same rubric, and all three minor suggestions are resolved. No material issue
remains open from this review.

**Analytics reader:** Picks of the Day and Upset Watch are ready, with no material
issue remaining. The final wording resolves my optional polish and preserves clear
distinctions between model projections, sportsbook comparisons, saved results, and
uncertainty.

The remaining minor suggestions prompted plain wording for spread-pick correctness,
uncertainty around grouped win rates, the exact saved-only outcome filters,
bookmaker quote times, Sleeper report checks, and empty-list recovery. The saving
note explains when categories appear; the introduction now says results are added
after games finish. Reviewers confirmed those fixes; their final confirmations
covered the listed changes rather than a new full audit.

All 136 automated tests and the deployment dry run passed. Both Picks and Upset
browser-only checks passed on desktop and mobile, including populated/missing
states, dates, failed refreshes, saved/preview comparisons, filtering, expiry and
keyboard navigation. Populated-state evidence was isolated fixtures and source;
reviewers did not assess forecast accuracy or profitability. Changes are prose only:
selection, persistence, statistical calculations and saved predictions remain intact.
