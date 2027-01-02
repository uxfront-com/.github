# uxfront-com/.github

This repository holds the public defaults for every repository in the uxfront-com organization. It gives each repository a security policy, a code of conduct, a contributing guide and issue and pull request templates, unless the repository has its own. It's also the one place that says which repository takes which file from here, and it holds the [vision](#vision) of how the UXFront projects connect.

GitHub applies these defaults because this repository is named `.github`. Read [GitHub's guide to default community health files](https://docs.github.com/en/communities/setting-up-your-project-for-healthy-contributions/creating-a-default-community-health-file) for the full rules.

## Provided

| File                                                                   | What it does                                                                                                                                                                                                                                                                              |
| ---------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [`SECURITY.md`](SECURITY.md)                                           | Tells people how to report a vulnerability privately, and what happens next.                                                                                                                                                                                                              |
| [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md)                             | Contributor Covenant 3.0, with reports to `support@uxfront.com`.                                                                                                                                                                                                                          |
| [`CONTRIBUTING.md`](CONTRIBUTING.md)                                   | Walks contributors from an issue to a pull request, and points to each repository's own checks.                                                                                                                                                                                           |
| [`pull_request_template.md`](pull_request_template.md)                 | Fills in a new pull request with what changed, how it was checked and a short checklist.                                                                                                                                                                                                  |
| [`.github/ISSUE_TEMPLATE/`](.github/ISSUE_TEMPLATE/)                   | A bug report form, a feature request form and a link to the contributing guide.                                                                                                                                                                                                           |
| [`.github/workflows/release.yml`](.github/workflows/release.yml)       | Versions and publishes a repository's packages with Changesets and npm trusted publishing. Read [Release workflow](#release-workflow).                                                                                                                                                    |
| [`.github/workflows/lighthouse.yml`](.github/workflows/lighthouse.yml) | Runs Lighthouse on a repository's site each night, and only when `main` has moved since the last audit. Read [Lighthouse workflow](#lighthouse-workflow).                                                                                                                                 |
| [`.github/actions/setup/`](.github/actions/setup/)                     | Sets up pnpm and Node.js, restores the pnpm store and installs a repository's dependencies in one CI step. Read [Setup action](#setup-action).                                                                                                                                            |
| [`.github/actions/changes/`](.github/actions/changes/)                 | Decides whether a change touches a repository's source, so its CI runs the build and test jobs only when it does. Read [Changes action](#changes-action).                                                                                                                                 |
| [`.github/actions/main-package/`](.github/actions/main-package/)       | Gives a repository's main package at least a minor in every release, by adding a changeset when the pending ones give it less. Read [Main package action](#main-package-action).                                                                                                          |
| [`.editorconfig`](.editorconfig)                                       | Sets the whitespace rules editors follow: tabs with no fixed width, so each reader picks their own, and two spaces for YAML. Also LF, UTF-8 and a final newline. It matches `@uxfront/oxfmt-config` 0.2 and later. EditorConfig has no `extends`, so each repository keeps an exact copy. |

## Vision

[`VISION.md`](VISION.md) says how UXFront, Open Components, Unframework, Styleframe and Inkline fit together: the question each project answers, the order a component travels through them and what each project's docs keep, link to and embed. It lives here so that every project's README and agent guide can link to one public copy. GitHub doesn't apply it to other repositories, since it isn't a community health file.

[`DOCS.md`](DOCS.md) gives every project's docs one structure: the page types and the outline of each, one name for each section the projects share and the sections we've retired. It sits beside the vision for the same reason, so each project's writing guide can link to one public copy.

## Release workflow

The release workflow lets a repository version and publish its packages to npm without an npm token. On a push to `main`, it opens or updates the "Version Packages" pull request while changesets are pending. Once that pull request merges, it builds, packs and publishes the new versions, then tags them and creates GitHub releases. Only its `publish` job gets `id-token: write`, the permission npm's [trusted publishing](https://docs.npmjs.com/trusted-publishers) needs, so the build never runs next to the publish credential.

A repository calls it from its own `.github/workflows/changesets.yml`:

```yaml
name: Changesets
on:
  push:
    branches: [main]
  workflow_dispatch:
concurrency:
  group: changesets-${{ github.ref }}
  cancel-in-progress: false
permissions: {}
jobs:
  release:
    permissions:
      contents: write
      pull-requests: write
      id-token: write
    uses: uxfront-com/.github/.github/workflows/release.yml@<40-char SHA> # main
    with:
      build: <the repository's build command>
```

The calling job must grant all three permissions, since a called workflow can only lower the permissions it gets, and npm needs `id-token: write` in both workflows. Keep `concurrency` in the caller too: a called workflow that uses the caller's group waits on itself.

| Input                              | Type    | Default                            | What it does                                                                                                                     |
| ---------------------------------- | ------- | ---------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| `build`                            | string  | required                           | The command that builds the packages, like `pnpm turbo run build --filter='./packages/*'`.                                       |
| `node-version`                     | string  | `''`                               | The Node.js version. When set, it wins over `node-version-file`.                                                                 |
| `node-version-file`                | string  | `.node-version`                    | The file to read the Node.js version from when `node-version` is empty.                                                          |
| `pnpm-version`                     | string  | `''`                               | The pnpm version. Empty reads `packageManager` from `package.json`, and setting both fails the job.                              |
| `version-script`                   | string  | `''`                               | The command that versions packages. Empty runs `changeset version`.                                                              |
| `main-package`                     | string  | `''`                               | The package that gets at least a minor in every release, by the [main package action](#main-package-action). Empty turns it off. |
| `main-package-ignore`              | string  | `''`                               | The public packages that don't count toward the main package's bump, one name per line.                                          |
| `main-package-zero-major-as-minor` | boolean | `false`                            | With `true`, a major in another package gives the main package a minor while it's at 0.x.                                        |
| `commit-message`                   | string  | `chore(release): version packages` | The commit message of the "Version Packages" pull request.                                                                       |
| `pr-title`                         | string  | `chore(release): version packages` | The title of the "Version Packages" pull request.                                                                                |
| `publish`                          | boolean | `true`                             | With `false`, the workflow only opens or updates the "Version Packages" pull request and publishes nothing.                      |

Two rules keep releases working:

- **Keep the filename.** npm's trusted publisher checks the calling workflow's filename, not this one, so keep `changesets.yml` as it is. Renaming or moving it revokes the publish credential, and the release then fails with a misleading E404.
- **Pin the full SHA.** Point `uses:` at the full 40-character SHA of a commit on this repository's `main`, with a `# main` comment, never at a branch or a tag. That way a change here reaches a repository only when it moves its pin.

The publish job also checks that npm is 11.5.1 or later, which trusted publishing needs. It installs nothing, so if the check fails, move the repository to a Node.js release that bundles a newer npm.

## Lighthouse workflow

The Lighthouse workflow audits a repository's site once a night, and only when `main` has moved since the last audit. Running Lighthouse on every pull request slows each one down, while a nightly run that skips an unchanged branch costs almost nothing on a quiet day. When it audits, it installs, builds and runs the repository's own Lighthouse command, then uploads the reports as the `lighthouse-reports` artifact for 14 days. A failed audit fails the run.

A repository calls it from its own `.github/workflows/lighthouse.yml`:

```yaml
name: Lighthouse

on:
  schedule:
    - cron: "<minute> <hour> * * *"
  workflow_dispatch:
  # Tests the caller itself, and each later pin bump, before it merges.
  pull_request:
    paths: [.github/workflows/lighthouse.yml]

concurrency:
  group: lighthouse-${{ github.ref }}
  cancel-in-progress: false

permissions: {}

jobs:
  lighthouse:
    name: Lighthouse
    permissions:
      actions: read # the change check reads earlier runs
      contents: read
    uses: uxfront-com/.github/.github/workflows/lighthouse.yml@<40-char SHA> # main
    with:
      build: <the repository's build command>
      audit: <the repository's audit command>
      reports: <the report directory>
```

The `pull_request` trigger only fires for a pull request that changes the caller itself, like the one that adds it or moves its pin, so each change to it runs once before it merges. No other pull request runs Lighthouse. Pin the full SHA with a `# main` comment, as for the release workflow.

The calling job must grant `actions: read`, since the change check reads the workflow's earlier runs, and `contents: read`, since the audit checks out the code. A called workflow can only lower the permissions it gets. Keep `concurrency` in the caller too, for the same reason as the release workflow.

| Input               | Type   | Default                          | What it does                                                                                                         |
| ------------------- | ------ | -------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| `install`           | string | `pnpm install --frozen-lockfile` | The command that installs dependencies. Empty skips the step.                                                        |
| `build`             | string | `''`                             | The command that builds the site. Empty skips the step.                                                              |
| `audit`             | string | required                         | The command that runs Lighthouse and exits non-zero when it fails. It runs from the repository root, so it can `cd`. |
| `reports`           | string | `.lighthouseci`                  | The path to upload as the `lighthouse-reports` artifact.                                                             |
| `node-version`      | string | `''`                             | The Node.js version. When set, it wins over `node-version-file`.                                                     |
| `node-version-file` | string | `.node-version`                  | The file to read the Node.js version from when `node-version` is empty.                                              |
| `pnpm-version`      | string | `''`                             | The pnpm version. Empty reads `packageManager` from `package.json`, and setting both fails the job.                  |
| `timeout-minutes`   | number | `30`                             | The timeout of the `Audit` job, in minutes. Raise it for a site whose build takes longer.                            |

Each command runs in Bash, from an environment variable rather than the script text, so the caller's input is never expanded into the script.

The `Changes` job decides whether the `Audit` job runs, and writes its decision and the reason to the run's summary:

- **A scheduled run audits only when the branch moved.** It looks back through the workflow's completed runs on the same branch, newest first, for the last one whose `Audit` job passed, failed or timed out. When the branch is still at that run's commit, it skips the audit and the run stays green.
- **Every other run audits.** A manual run from the **Actions** tab, or a pull request run, always audits.
- **A skipped or canceled audit doesn't count**, so a canceled audit runs again the next night.
- **A failed lookup fails the run.** When the history can't be read, like without `actions: read`, the run goes red instead of skipping.

The check looks back at most 100 completed runs, so after 100 skipped nights in a row it audits the same commit again. GitHub can delay or drop a scheduled run when it's busy, and the next night catches up, since the check compares against the last audit rather than the last night.

Keep in mind who hears about a failed night: GitHub sends the [notification for a scheduled run](https://docs.github.com/en/actions/using-workflows/events-that-trigger-workflows#schedule) to whoever last changed the cron line in the caller. To receive them yourself, be the last one to change it.

`lighthouse-test.yml` tests this workflow on each pull request that changes it. It calls the pull request's own copy against the fixture page in `test/lighthouse/`, which must score at least 0.9 in every category. This repository has no `package.json` or `.node-version`, so the self-test also passes the Node.js and pnpm versions and an empty `install`.

## Setup action

The setup action gives every CI job one step that sets up pnpm and Node.js, restores the pnpm store and installs the dependencies. Without it, each job repeats the same three or four steps, and their pins and options drift apart between jobs and repositories. It reads the pnpm version from `packageManager` in `package.json` and the Node.js version from `.node-version`, so a repository keeps both in one place.

A job calls it right after its own checkout:

```yaml
steps:
  - name: Checkout
    uses: actions/checkout@<40-char SHA> # vX
  - name: Setup
    uses: uxfront-com/.github/.github/actions/setup@<40-char SHA> # main
    # with:                      # only where the job needs it
    #   filter: "@uxfront/testlane"
    #   node-version: ${{ matrix.node-version }}
```

Keep the checkout first and in the job, since the action reads `.node-version`, `package.json` and `pnpm-lock.yaml` from it, and each job picks its own checkout options, like `fetch-depth: 0`. Pin the full SHA with a `# main` comment, as for the release workflow. The action is read from here at run time, so this repository must stay public, or every caller's `Setup` step fails.

| Input               | Default         | What it does                                                                                                                      |
| ------------------- | --------------- | --------------------------------------------------------------------------------------------------------------------------------- |
| `filter`            | `''`            | One pnpm filter selector, like `@uxfront/testlane`. When set, the install runs with `--filter` and only installs what it selects. |
| `node-version`      | `''`            | The Node.js version, like `22` for a matrix leg. When set, it wins over `node-version-file`.                                      |
| `node-version-file` | `.node-version` | The file to read the Node.js version from when `node-version` is empty.                                                           |

The install always runs `pnpm install --frozen-lockfile`, so a lockfile that doesn't match `package.json` fails the job. The filter comes in through an environment variable rather than the script text, so the caller's input is never expanded into the script.

The pnpm store is cached once a week, per runner OS and architecture and per filter. A job restores its own store when the lockfile matches, and otherwise the newest store from the same week, so pnpm downloads only the difference. Each week starts from a cold install, which keeps old packages from piling up in the store.

`setup-test.yml` tests the action on each pull request that changes it. It copies the pnpm workspace in `test/setup/` to the repository root and calls the pull request's own copy three times: with no inputs, with a `filter` and with a `node-version`, each followed by a check of the Node.js and pnpm versions and the installed packages. Dependabot keeps the action's pins current, since `.github/dependabot.yml` covers `.github/actions/*`.

## Changes action

The changes action lets a repository's CI skip its build and test jobs when a change touches none of its source. Without it, every pull request pays for the whole suite, whatever it changes. Think of the "Version Packages" pull request, which only bumps `version` fields and rewrites changelogs, a pull request that only fixes a typo in the docs, or the push to `main` when either merges. The action keeps the rules for when the suite runs in one place, so they don't drift apart between repositories.

A repository adds a `changes` job that calls it right after its own checkout, then gates each build or test job on its `source` output:

```yaml
jobs:
  changes:
    name: Changes
    runs-on: ubuntu-latest
    permissions:
      contents: read
    outputs:
      source: ${{ steps.changes.outputs.source }}
    steps:
      - name: Checkout
        uses: actions/checkout@<40-char SHA> # vX
        with:
          persist-credentials: false
          fetch-depth: 0
      - name: Changes
        id: changes
        uses: uxfront-com/.github/.github/actions/changes@<40-char SHA> # main
        with:
          paths: |
            packages/**
            pnpm-lock.yaml
            .github/workflows/ci.yml

  test:
    needs: changes
    if: needs.changes.outputs.source != 'false'
    # ...
```

Check out with `fetch-depth: 0`, since the action compares two commits and reads both from the checkout. A shallow checkout doesn't have the base, so the action can't compare and the suite runs, with a warning.

Gate on `!= 'false'` rather than `== 'true'`, so an empty output runs the suite instead of skipping it. Pin the full SHA with a `# main` comment, as for the release workflow. The action is read from here at run time, so this repository must stay public.

Keep in mind how a skipped job reports. GitHub counts a job skipped by `if:` as passing, even when a ruleset requires it, but a skipped matrix job reports once under its unexpanded name, so a required check for each leg waits for ever. A job that `needs:` a failed `changes` job is skipped too. So it's best to require one aggregate job, like `CI Success`, that stays in the repository's own workflow, `needs:` `changes` and every gated job, runs with `if: always()` and fails when any of them failed or was canceled.

| Input    | Default  | What it does                                                                                                                                                                                                                                                                                                                                                                    |
| -------- | -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `paths`  | required | The repository's source, one glob per line, like `packages/**`. `*` stays inside one directory and `**` crosses any number of them, as in GitHub's `paths` filter. A line without a wildcard also matches everything inside a directory of that name. A line starting with `!` isn't an exclusion: it's read as a path, so it matches nothing. Use `ignore` to leave files out. |
| `ignore` | `''`     | Files inside `paths` that aren't source, one glob per line, like `docs/**/*.md`, with the same rules as `paths`. A changed file counts as source only when it matches `paths` and no `ignore` line. A line starting with `!` is read as a path too, so it ignores nothing.                                                                                                      |

| Output   | Value                                                                                     |
| -------- | ----------------------------------------------------------------------------------------- |
| `source` | `true` when the build suite runs, and `false` when the change touches none of its source. |

`ignore` lets a repository say "everything but these". We recommend it over listing each source folder in `paths`, since a folder added later then counts as source without anyone updating the list. For example, to run the suite on every change except one that touches only guides:

```yaml
- name: Changes
  id: changes
  uses: uxfront-com/.github/.github/actions/changes@<40-char SHA> # main
  with:
    paths: "**"
    ignore: |
      *.md
      docs/**/*.md
```

Keep in mind that the action can't tell whether `ignore` is too wide. An `ignore` that covers everything in `paths` skips the suite on every change, with no warning.

The action applies these rules in order, and the first that fits decides:

- **Manual and scheduled runs always run.** `workflow_dispatch`, `schedule` and any event the action doesn't know, like `release`, give `true`.
- **The Version Packages pull request never runs.** A pull request from this repository's own `changeset-release/main` branch gives `false`, whatever it changes. A fork's branch of the same name doesn't count.
- **Each event compares its own two commits.** A `pull_request` compares its head with its merge base, so changes that reached the base branch after the branch started don't count. A `merge_group` compares its head with its `base_sha`, and a `push` compares `after` with `before`.
- **Release files alone don't run.** A change that touches only `.changeset/**`, `CHANGELOG.md` files, what a release changes in `package.json` files and the root `pnpm-lock.yaml` gives `false`. That's the Version Packages pull request's merge. In a `package.json`, a release changes the top-level `version` and the workspace ranges that changesets bumps with `updateInternalDependencies`: values in `dependencies`, `devDependencies`, `peerDependencies` or `optionalDependencies` that start with `workspace:` both before and after. In the lockfile, it changes only `specifier: workspace:` lines, each replacing one at the same indentation. Anything else, like a new dependency, a range that leaves the workspace, a resolved version or a new `package.json`, doesn't count as release-only.
- **Otherwise, source runs.** The output is `true` when a changed file matches `paths` and no `ignore` glob, and `false` when none does. `ignore` applies only here, so the rules above still decide first: a release-only change gives `false` whatever `ignore` says. A moved file counts by both its old and its new path, so moving a file out of the source, or into an ignored folder, still runs the suite. With `ignore` set, the reason in the summary says so.
- **Every error runs.** When the action can't decide, it gives `true` and writes a `::warning::` that says why. That covers a base commit missing from the checkout, a push that creates a branch, whose `before` is all zeros, a force push, whose `before` isn't an ancestor of `after`, an empty `paths` input or a glob Git rejects, where the warning names the input it's in.

The job's summary gives the decision, the reason and the files that matched, so a skipped run explains itself.

`changes-test.yml` tests the action on each pull request that changes it. Its fixtures leg runs `test/changes/test.sh`, which builds a small Git repository for each rule above, writes the event payload GitHub would send and checks the output, the warning and the summary. It runs anywhere with bash, git and jq: `bash test/changes/test.sh`. Its action leg calls the pull request's own copy three times: with paths the pull request changes, with paths it doesn't, and with paths it changes that `ignore` drops. It checks for `true`, `false` and `false`.

## Main package action

The main package action gives a repository's main package at least a minor in every release, so its version moves each time the product does. It looks at the pending changesets, and when they give the main package less than it needs, it adds one more, `.changeset/main-package.md`. `changeset version` then uses that changeset up like any other, so no extra file is ever committed.

With the [release workflow](#release-workflow), name the main package and nothing else changes:

```yaml
uses: uxfront-com/.github/.github/workflows/release.yml@<40-char SHA> # main
with:
  build: <the repository's build command>
  main-package: <the main package>
```

The workflow runs the action from the same commit as itself, so one pin covers both. A repository that calls `changesets/action` itself adds the action as a step, after it installs the dependencies and before `changesets/action`:

```yaml
- name: Install dependencies
  run: pnpm install --frozen-lockfile

- name: Give the main package at least a minor
  uses: uxfront-com/.github/.github/actions/main-package@<40-char SHA> # main
  with:
    package: <the main package>

- name: Version or publish
  uses: changesets/action@<40-char SHA>
```

Pin the full SHA with a `# main` comment, as for the release workflow. The repository needs `@changesets/cli` 3 in its root `package.json`, since the action reads packages and changesets through it.

| Input                 | Release workflow input             | Default  | What it does                                                                                                       |
| --------------------- | ---------------------------------- | -------- | ------------------------------------------------------------------------------------------------------------------ |
| `package`             | `main-package`                     | required | The main package's name. In the release workflow it's optional, and empty turns the rule off.                      |
| `ignore`              | `main-package-ignore`              | `''`     | The public packages that don't count, one name per line. A release of only these doesn't bump the main package.    |
| `zero-major-as-minor` | `main-package-zero-major-as-minor` | `false`  | With `true`, a major in another package gives the main package a minor while it's at 0.x, and a major from 1.0 on. |

These rules decide the bump:

- **Only a release of a public package counts.** A `none` bump, a private package and a package that `.changeset/config.json` ignores never count. Neither does a package in `ignore`. With nothing left that counts, the action adds nothing.
- **The main package gets a minor, or a major when a package that counts gets one.** Its own changesets count too, so a patch to the main package becomes a minor.
- **A bump that's already enough stays.** When a pending changeset gives the main package as much or more, the action adds nothing. A major you write by hand still takes a 0.x package to 1.0.0, whatever `zero-major-as-minor` says.
- **The changelog entry names what changed.** It reads ``Packages changed in this release: `a`, `b`.`` in every repository, and includes the public packages in `ignore`, since they changed too.

Never name a changeset of your own `main-package.md`: the action treats that file as its own, so it skips it and can overwrite it.

A wrong setting stops the release with an error that names the value, since a typo would otherwise turn the rule off with no sign. That covers a `package` or an `ignore` line that matches no public package, the main package in `ignore`, a `zero-major-as-minor` that's neither `true` nor `false`, an invalid `.changeset/config.json` and a missing `@changesets/cli`.

`main-package-test.yml` tests the action on each pull request that changes it or the release workflow. Its rules leg builds a small workspace for each rule above, runs the action's script and then the real `changeset version`, and compares the versions. Its action leg calls the pull request's own copy and checks the changeset it writes. To run the rules on your machine:

```bash
pnpm -C test/main-package install --frozen-lockfile
node --test test/main-package/main-package.test.mjs
```

## How defaults apply

A repository's own file always wins, so a default only fills a gap:

- **One file at a time.** A repository with its own `SECURITY.md` keeps it and still gets every other default it has no file for.
- **Issue templates are all or nothing.** A repository with any issue template or `config.yml` of its own in `.github/ISSUE_TEMPLATE/` uses none of the defaults from that folder.
- **This repository must stay public.** GitHub only applies the defaults from a public `.github` repository.

## What each repository takes from where

This table is as of this README's last update. "Default" means the file comes from here, and "own" means the repository has its own.

| Repository      | Security policy | Code of conduct | Contributing guide | Issue templates | Pull request template |
| --------------- | --------------- | --------------- | ------------------ | --------------- | --------------------- |
| uxfront         | default         | own             | own                | own             | own                   |
| Unframework     | default         | own             | own                | own             | own                   |
| Styleframe      | own             | own             | own                | own             | own                   |
| Inkline         | own             | own             | own                | own             | own                   |
| Open Components | default         | own             | own                | own             | own                   |
| Testlane        | default         | default         | default            | default         | default               |

Every other repository in the organization gets each default it has no file of its own for.
