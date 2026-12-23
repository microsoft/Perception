# Maintaining this contribution

This dashboard is published as source under
`dashboards/perception-user-dashboard` in `microsoft/Perception`. Follow the
repository's [contribution instructions](../../CONTRIBUTING.md), [MIT
license](../../LICENSE), and [folder-scope policy](../../docs/repository-safeguards.md).
The repository root is the Git checkout; do not initialize another repository
inside this folder.

## Source-only updates

- Start from reviewed source, not a live installation or its Git history.
- Keep `manifest.json`, the README, source, public npm lockfile, and tests
  together. Update input documentation when behavior changes.
- Keep `data`, authentication records, SDK caches, `.env`, `.npmrc`, keys,
  installed dependencies, logs, screenshots with identities, and live exports
  out of the pull request. The synthetic demo needs none of these.
- Do not commit the standalone ZIP. Reviewable source is the contribution;
  GitHub can provide repository source downloads.
- Keep examples synthetic and dependency URLs on the public npm registry.
  Ignore rules do not protect private files already tracked or force-added.

## Validate and submit

Run this folder's [development checks](README.md#development-and-validation),
then the repository-root checks in `CONTRIBUTING.md`. Review `git status
--short`, stage only the intended contribution files, and inspect
`git diff --cached --name-only`, `git diff --cached --check`, and
`git diff --cached` before committing.

Use a fork and pull request. Maintainers must assign the author's login to the
permitted folders in the base branch's contributor-access policy; do not modify
that policy in a dashboard update to grant yourself access. CLA, dependency
review, and maintainer approval remain part of the repository's process.
Do not add production credentials or automatic live-tenant tests to PR CI.

## Updating a local installation

Disable its schedule before moving the folder, stop the server, and wait for any
pull to finish. Review and copy the updated source without replacing its local
`data` directory or authentication records. Restart the server and refresh the
browser. Keep different tenant/account installations in separate folders.

This version includes per-session 404 skip/reporting and saved-versus-complete
checkpoints. Resumable reconciliation, parallel detail fetching, and a combined
SDK/collector retry budget are not implemented.
