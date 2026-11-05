# GitHub publication and historical commit references

The first full-project push was rejected by GitHub's enabled email-privacy
protection (`GH007`). That protection was kept enabled. A publication copy of the
58 previously unpublished commits uses the authenticated owner's GitHub no-reply
address for author/committer metadata. Names, original timestamps, messages,
parent order, and every commit's file tree were preserved.

The original local history is retained on
`codex/local-history-before-publication`; it was not deleted or pushed with the
private address. The existing remote initial commit is unchanged. Publication is
a fast-forward from that initial commit, without a forced remote update.

## Finding a historical revision

Frozen evidence and AI reviews retain the original commit identifiers recorded
when their studies were executed. Those scientific records were not rewritten to
pretend they were produced later. Use
[publication-commit-map.json](publication-commit-map.json) to translate an original
identifier to its corresponding GitHub revision. Each row contains:

- `original`: the original local commit ID;
- `published`: its privacy-safe equivalent;
- `tree`: the identical file-tree ID shared by both revisions.

Short IDs in review prose can be matched against the beginning of `original`.
The map covers the development/organization commits copied before this publication
note; subsequent documentation commits use their ordinary published IDs.

File hashes, model weights, settings, normalized inputs, predictions, grades, and
results are unchanged. The original paths in historical citations describe their
evaluated revision. The organized current layout is indexed in
[docs/README.md](../README.md).

GitHub documents its [no-reply address format](https://docs.github.com/en/account-and-profile/reference/email-addresses-reference)
and [private-email push protection](https://docs.github.com/en/account-and-profile/how-tos/email-preferences/blocking-command-line-pushes-that-expose-your-personal-email-address).
