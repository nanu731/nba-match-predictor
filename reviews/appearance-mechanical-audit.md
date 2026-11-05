# Ungraded mechanical appearance audit

Reviewed `app.R` and `www/styles.css` at `1fd2dab`, plus the r5 desktop, mobile, mobile Players, mobile Compare, mobile Guide, and mobile context JPGs. This is an independent mechanical review; no other review results or grades were read.

## Actionable findings

1. **Normal-size link hover text falls below 4.5:1 on the page background.** `www/styles.css:148` applies `--accent` (`#bd530e`) to hovered links. Against `--paper` (`#f7f5f0`) the calculated contrast is **4.373:1**. Player source links and league-news links are on this background and are normal-size text. Use a darker link-hover color, such as the existing `#963f08` (6.401:1 against paper), while preserving the button treatment. This affects WCAG 1.4.3 in the hovered state.

2. **Input outlines do not have sufficient contrast to identify their boundaries.** `www/styles.css:135` uses `--line` (`#cbd0d5`) for `.form-control`, `.form-select`, and `.selectize-input`. Its contrast is **1.425:1 against the surrounding paper**, and **1.539:1 against the input surface**. The near-white input fill also does not provide a contrasting boundary. The filter, team, and date controls visible in the supplied captures use these faint outlines. Give interactive controls a separate border color reaching 3:1 against the adjacent backgrounds; keep the light divider token for noninteractive separators. This concerns WCAG 1.4.11.

3. **The checkbox label target rule cannot match Shiny's markup.** `www/styles.css:142` selects `.shiny-input-checkbox label`, but `shiny::checkboxInput()` renders a label containing an input with class `shiny-input-checkbox`. An input cannot contain a label. Consequently the rule's intended 44px label height and alignment are absent from the “Show all … matching player reports” and “Show all … headlines” controls (`app.R:532`, `app.R:548`). Target their wrapping labels instead. This is a missed 44px touch-target intention, not a claim that every checkbox fails WCAG 2.5.8's smaller AA minimum.

## Intentional exceptions and verified bounds

- The **Compare button's white text passes**: 4.765:1 against `#bd530e`; its `#963f08` hover passes at 6.974:1. Do not treat the rust button as the link-hover failure.
- The **focus outline passes** against paper (6.272:1) and surface (6.771:1). Its 3px offset places it against the surrounding background, including around the rust button.
- Muted text `#526174` passes on paper (5.804:1) and surface (6.266:1). Team colors are decorative badge underlines; full team names, roles, favored labels, and numerical probabilities carry the meaning.
- Narrow Compare controls intentionally truncate long selected team labels within their controls (`www/styles.css:195`); result headings and scorecard names remain available in full. Narrow availability headings remain in the accessibility tree through visual clipping (`www/styles.css:199`). Neither is an unreported disappearance of information.
- Native disclosure summaries and primary controls have declared minimum 44px heights. Existing reduced-motion and increased-contrast preferences are present. The supplied r5 captures show no material overlapping or clipped content in the reviewed states.
- The appearance-series diff from `92bcfd0` through `1fd2dab` changes presentation, display helpers, refresh invalidation, and interface tests/documentation. It does not modify `R/`, frozen data/model files, or the selection artifact. This is a source-scope observation, not a fresh verification of the frozen experiment.

## Detector and limits

Ran exactly once: `/Users/narayanlekhi/.codex/skills/impeccable/scripts/impeccable detect --json app.R www/styles.css`. Exit status **0**, output **`[]`**. No detector findings.

Contrast values were calculated from the literal sRGB CSS colors using relative luminance. The checkbox finding was checked against locally rendered `shiny::checkboxInput()` markup. No browser actions, physical-device tests, assistive-technology tests, human tests, package installation, context rerun, full test-suite rerun, or source edits were performed. Intermediate widths, zoom, native date-popup behavior, and keyboard focus movement remain untested by this reviewer. Appearance judgment is separate and unscored.

## Bounded verification of fixes

This addendum checks only the three findings above and the newly requested cosmetic badge contrast calculation. It supersedes the original observations about their old CSS values and badge underlines; it makes no new whole-surface judgment.

- **Link-hover finding resolved at the literal CSS-color level.** Current `www/styles.css:145` uses `#963f08`. Contrast is **6.401:1 against paper** and **6.910:1 against surface**, above 4.5:1 for normal text.
- **Input-border finding resolved at the literal CSS-color level.** Current `www/styles.css:3` defines `--control-line: #758394`, consumed by input/select/selectize borders at `www/styles.css:131`. Contrast is **3.549:1 against paper** and **3.832:1 against surface**, above 3:1.
- **Checkbox selector defect resolved statically; rendered target measurement pending with the root reviewer.** Current `www/styles.css:138` targets `.checkbox label`, which matches the actual locally rendered `shiny::checkboxInput()` markup: `<div class="checkbox"><label><input class="shiny-input-checkbox"/>…</label></div>`. The label declares `min-height: 44px`; its nested checkbox remains associated with the entire label. `www/styles.css:139` gives the checkbox static positioning and a 1rem square without enlarging the input independently. This confirms the intended rule now matches; it does not establish the final computed label box at 375px or 768px.
- **Badge foreground calculation passes for every possible relative luminance.** `app.R:105–109` validates six hexadecimal digits, decodes the RGB channels, applies the sRGB transfer function at `.04045`, and uses the standard `.2126/.7152/.0722` luminance weights. For luminance `L <= .179`, white contrast is `1.05 / (L + .05)`, whose minimum over that interval is **4.585:1** at `.179`. For `L > .179`, black contrast is `(L + .05) / .05`, whose lower bound is **4.580:1** as `L` approaches `.179` from above. Both exceed 4.5:1. This covers all valid RGB colors without an exhaustive color sweep. The CSS fallback at `www/styles.css:39` is white on navy `#15283f`, **14.923:1**. Missing/invalid colors leave the fallback in place. The full team identity remains outside the decorative `aria-hidden` badge (`app.R:111`, `app.R:117–119`). A near-white badge fill is not an unreadable abbreviation under this selection rule.

Verification limits: recalculated contrast from current literal CSS values, inspected current source, and rendered one checkbox markup sample locally. Did not rerun the detector, access other reviews or grades, perform browser actions, measure live targets, test assistive technology, rerun the full suite, or change application source. Root owns any live target measurements. No additional whole-surface review was performed.

## Coordinator browser observations

The coordinating chat separately measured actual rendered controls during the
appearance pass. At requested 375px and 768px viewports, document client/scroll
widths matched (364/364 and 757/757; scrollbars consume the remaining width).
Player-report checkbox labels measured 44px high at both sizes. At 768px,
Compare's four controls measured 44px high, with matching tops within each paired
row. The final four-letter badge measured client/scroll width 40/40px with 12px
text. Keyboard Enter activated tabs, calculated a comparison, and toggled context.
The browser reported no captured console errors at the reviewed state.

These are coordinator observations, separate from the independent review above.
They do not establish physical-phone comfort, a screen-reader journey, every
browser/zoom setting, or future predictive accuracy. The existing full verification
suite passed earlier in the appearance pass; targeted Shiny checks passed after
subsequent logic changes, including shared versus mixed withholding reasons.
The frozen-artifact manifest was verified without rerunning model selection.
