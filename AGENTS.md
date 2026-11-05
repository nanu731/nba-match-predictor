# Working preferences

- Execute authorized work directly; do not hand the user shell commands to run.
- Occam's razor: use the smallest complete solution. Explain a non-obvious choice
  in one sentence. Add complexity only after a measured need.
- Commit each completed step with a clear message. Brain coordinates commits when
  multiple project chats share this checkout; respect assigned file ownership.
- Ask before adding dependencies, moving/renaming/reorganizing existing files, or
  deleting work. RSQLite, Shiny, and renv have been explicitly approved.
- Keep additional project spending at zero. No paid feeds, API billing, paid hosting,
  account-cookie extraction, or automatic purchases.
- Never invent results, user content, grades, successful checks, or source coverage.
- The user is learning R and uses tidyverse/ggplot2. Avoid new programming idioms
  when existing ones work; explain meaningful departures briefly.

# Statistical evidence

- docs/product/PRODUCT.md describes the requirements; README explains the implemented protocol
  and its limitations. Preserve data/model_selection.json and the frozen experiment.
- Never use final-test outcomes or review grades to tune/reselect models. A corrected
  method that changes historical predictions requires separately labelled evidence.
- Current injury/news reports are context, not historical model features.
- Historical replay uses prior game dates, not verified midnight completion times.
- Review scores assess an artifact, not future forecast accuracy.
- Public tests target data parsing/cache, chronological features, inference, artifact
  integrity, and meaningful interface behavior. Do not add mirrored tests or sweeps.

# Local operation

- Keep the web server on 127.0.0.1. Preserve successful caches on failures.
- Dependencies live in .R-library; renv.lock records package versions.
- Do not commit raw caches, local databases, account credentials, or dependency files.
- Fresh reviewers choose their own criteria and must inspect evidence independently.
