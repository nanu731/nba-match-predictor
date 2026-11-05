# Independent UI finish review

**Disposition: Ship — screenshot and static-source scope. Ungraded.**

Reviewed commit `46723d5` without reading other review grades or targets. No material visual defect found in the supplied final captures. The interface has a coherent cream/navy/rust editorial scoreboard identity and does not need a visual rebuild.

## Evidence inspected

- Current `app.R`, `www/styles.css`, `DESIGN.md` and project instructions.
- Final `artifacts/appearance-r7-desktop.jpg`, `appearance-r7-slate-full.jpg` and `appearance-r7-mobile.jpg`.
- Final `artifacts/appearance-r7-compare.jpg`, `appearance-r7-context.jpg`, `appearance-r7-mobile-compare.jpg` and `appearance-r7-mobile-context.jpg`.
- `artifacts/appearance-r6-players.jpg`, `appearance-r6-guide.jpg`, `appearance-r6-mobile-players.jpg` and `appearance-r6-mobile-guide.jpg` for the unchanged Players/Guide bodies. Current source confirms the relevant subsequent global changes are the smaller masthead mark and longer-abbreviation badge sizing.

## Finish assessment

The masthead, serif headings, restrained rules and flat warm surfaces read as one designed system. The small court mark supports the basketball identity without competing with the title. Navigation and Refresh remain distinct, and the mobile title/mark/Refresh combination fits the supplied capture.

Today prioritizes the actual decision: team identity, home/away role, favored status and paired win chances. Team colors are small identity accents rather than a competing page palette. The nine upcoming cards form a continuous, scannable chronological grid; compact unavailable-game rows prevent empty probability areas from dominating the page. The lone last card follows naturally from the odd count. The 50% reference is legible on both desktop and mobile. The corrected UTAH abbreviation fits its tile, and longer team names wrap without colliding with percentages in the supplied views.

Compare has a clear progression from explanation to controls to result. Its bounded result width, compact date metadata and large paired values feel deliberate. On mobile the controls retain clear labels and the result preserves full team names. Expanded context keeps the input date and approximate-frequency interpretation ahead of the factors. Factor rows align signed quantities and units with their own labels; the complete provenance note remains visible below them. The photographed focus outline has space before the expanded contents.

Players separates attributed report material from league news with a useful desktop column relationship. The lead news headline has enough typographic distinction to establish hierarchy. The mobile report view retains the unknown-availability caveat, original-status badge, team, report age, source-comment qualifier and source link. Guide’s historical paired figures retain aligned labels and values at narrow width, with historical and live-record cautions visible. These are presentation observations, not an endorsement of statistical validity.

## Optional polish, not release blockers

1. The secondary Today rows expose `IN_PROGRESS` as an all-caps token with an underscore. Use a presentation label such as “In progress” while retaining the underlying status value. The current label remains understandable, so this does not justify holding the finish.
2. In `appearance-r7-mobile-compare.jpg`, the focused Compare action has a charcoal background, while its default state is rust in the adjacent context capture. Explicitly carrying the rust family through the button’s focus state would make its interaction styling more consistent with the documented palette. The visible focus outline and button label remain clear.

## Limits

This reviewer did not operate the browser, run behavioral/accessibility tests, use a detector, change application source or commit changes. Screenshot inspection cannot establish dropdown behavior, keyboard order, refresh/invalidation behavior, all viewport sizes or physical-device usability. Root owns the actual-browser checks and tests. No human testing, credentials, probability-quality judgment or model-validity grade is claimed.
