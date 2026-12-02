#!/usr/bin/env bash
# Tests the changes action's script on fixtures. Each case builds a small Git
# repository, writes the event payload GitHub would send, runs
# .github/actions/changes/changes.sh in it and checks the `source` output, the
# warning and the step summary. It needs only bash, git and jq, so it runs the
# same here and in changes-test.yml.
#
# A case sets the action's inputs, PATHS and IGNORE, in its environment.
set -euo pipefail

script="$(cd "$(dirname "$0")/../.." && pwd)/.github/actions/changes/changes.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

export GIT_AUTHOR_NAME=fixture GIT_AUTHOR_EMAIL=fixture@example.com
export GIT_COMMITTER_NAME=fixture GIT_COMMITTER_EMAIL=fixture@example.com
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
# No case ignores anything unless it sets IGNORE.
unset IGNORE

REPO=uxfront-com/fixture
FORK=someone/fixture
ZERO=0000000000000000000000000000000000000000
MISSING=1234567890abcdef1234567890abcdef12345678
DEFAULT_PATHS=$'packages/**\npackage.json\npnpm-lock.yaml'

failures=0

# Starts a case in a new repository whose first commit holds a small pnpm
# workspace with a pending changeset, and leaves its SHA in $start.
fixture() {
	mkdir -p "$work/$1"
	cd "$work/$1"
	git init -q -b main
	mkdir -p .changeset docs packages/a
	printf '{\n\t"name": "fixture",\n\t"private": true\n}\n' > package.json
	printf '{\n\t"name": "a",\n\t"version": "1.0.0",\n\t"dependencies": {\n\t\t"ms": "2.1.2"\n\t}\n}\n' > packages/a/package.json
	echo 'export const a = 1;' > packages/a/index.js
	printf '# a\n' > packages/a/CHANGELOG.md
	printf '# fixture\n' > CHANGELOG.md
	printf -- '---\n"a": minor\n---\n\nAdd a.\n' > .changeset/brave-fox.md
	echo '# Guide' > docs/guide.md
	commit "the start"
	start="$(git rev-parse HEAD)"
}

commit() {
	git add -A
	git commit -q -m "$1"
}

# Sets the version of packages/a, and the ms dependency when given.
bump() {
	jq --tab --arg v "$1" --arg ms "${2:-2.1.2}" '.version = $v | .dependencies.ms = $ms' packages/a/package.json > package.tmp
	mv package.tmp packages/a/package.json
}

push_event() { jq -n --arg before "$1" --arg after "$2" '{before: $before, after: $after}'; }

pr_event() {
	jq -n --arg base "$1" --arg head "$2" --arg ref "$3" --arg repo "${4:-$REPO}" --arg upstream "$REPO" '{pull_request: {
		base: {sha: $base, ref: "main", repo: {full_name: $upstream}},
		head: {sha: $head, ref: $ref, repo: {full_name: $repo}}
	}}'
}

# check <case> <event name> <payload> <expected source> [warn] [matched file...]
check() {
	local name=$1 event=$2 payload=$3 expected=$4
	shift 4
	local warn=false
	if [ "${1:-}" = warn ]; then
		warn=true
		shift
	fi
	local dir="$work/out-$name"
	mkdir -p "$dir"
	printf '%s\n' "$payload" > "$dir/event.json"
	: > "$dir/output"
	: > "$dir/summary"

	local log errors=()
	log="$(GITHUB_EVENT_NAME="$event" GITHUB_EVENT_PATH="$dir/event.json" GITHUB_OUTPUT="$dir/output" \
		GITHUB_STEP_SUMMARY="$dir/summary" PATHS="${PATHS-$DEFAULT_PATHS}" bash "$script" 2>&1)" ||
		errors+=("the script exited with $?")

	local output
	output="$(cat "$dir/output")"
	[ "$output" = "source=$expected" ] || errors+=("the output is '$output', not 'source=$expected'")
	if [ "$warn" = true ]; then
		grep -q '^::warning' <<< "$log" || errors+=("no ::warning:: in the log")
	else
		! grep -q '^::warning' <<< "$log" || errors+=("an unexpected warning in the log")
	fi
	grep -q "source: \`$expected\`\*\*" "$dir/summary" || errors+=("the summary doesn't give the decision")
	local file
	for file in "$@"; do
		grep -qF -- "- \`$file\`" "$dir/summary" || errors+=("the summary doesn't list $file")
	done

	if [ ${#errors[@]} -eq 0 ]; then
		echo "ok - $name"
	else
		failures=$((failures + 1))
		echo "not ok - $name"
		printf '  # %s\n' "${errors[@]}"
		while IFS= read -r line; do echo "  # log: $line"; done <<< "$log"
		while IFS= read -r line; do echo "  # summary: $line"; done < "$dir/summary"
	fi
}

# Fails a case whose summary doesn't hold a text, like the reason it gives.
summary_has() {
	if ! grep -qF -- "$2" "$work/out-$1/summary"; then
		failures=$((failures + 1))
		echo "not ok - $1: the summary doesn't hold '$2'"
	fi
}

# Fails a case whose summary holds a text, like a file it must not list.
summary_lacks() {
	if grep -qF -- "$2" "$work/out-$1/summary"; then
		failures=$((failures + 1))
		echo "not ok - $1: the summary holds '$2'"
	fi
}

# Rule 2: these events always run the build suite.
fixture dispatch
check workflow_dispatch workflow_dispatch '{}' true
check schedule schedule '{}' true
check unknown-event release '{}' true

# Rule 3: the Version Packages pull request, whatever it changes.
fixture release-pr
git switch -q -c changeset-release/main
echo 'export const a = 2;' > packages/a/index.js
commit "a source change on the release branch"
check release-pr pull_request "$(pr_event "$start" "$(git rev-parse HEAD)" changeset-release/main)" false

# A fork's branch of the same name isn't the release pull request.
check release-branch-from-fork pull_request "$(pr_event "$start" "$(git rev-parse HEAD)" changeset-release/main "$FORK")" true packages/a/index.js

# Rule 3: a Version Packages diff, as its merge pushes it to main.
fixture version-packages
bump 1.1.0
printf '# a\n\n## 1.1.0\n\n- Add a.\n' > packages/a/CHANGELOG.md
printf '# fixture\n\n## 1.1.0\n' > CHANGELOG.md
git rm -q .changeset/brave-fox.md
commit "chore(release): version packages"
check version-packages push "$(push_event "$start" "$(git rev-parse HEAD)")" false
# The release rule decides before `ignore` can.
IGNORE='docs/**' check ignore-release push "$(push_event "$start" "$(git rev-parse HEAD)")" false

# Rule 3: a dependency bump beside a version bump isn't version-only.
fixture dependency-bump
bump 1.1.0 2.1.3
commit "bump ms"
check dependency-bump push "$(push_event "$start" "$(git rev-parse HEAD)")" true packages/a/package.json

# Rule 3: a new package.json has no version to compare, so it isn't version-only.
fixture new-package
mkdir -p packages/b
printf '{\n\t"name": "b",\n\t"version": "1.0.0"\n}\n' > packages/b/package.json
commit "add b"
check new-package push "$(push_event "$start" "$(git rev-parse HEAD)")" true packages/b/package.json

# Starts a case like fixture, adding a package b that depends on a through a
# workspace range, and the lockfile that pins it. Leaves the new SHA in $start.
workspace_fixture() {
	fixture "$1"
	mkdir -p packages/b
	printf '{\n\t"name": "b",\n\t"version": "1.0.0",\n\t"dependencies": {\n\t\t"a": "workspace:^1.0.0"\n\t}\n}\n' > packages/b/package.json
	cat > pnpm-lock.yaml <<-'LOCK'
		lockfileVersion: '9.0'

		importers:

		  packages/a:
		    dependencies:
		      ms:
		        specifier: 2.1.2
		        version: 2.1.2

		  packages/b:
		    dependencies:
		      a:
		        specifier: workspace:^1.0.0
		        version: link:../a
	LOCK
	commit "add b"
	start="$(git rev-parse HEAD)"
}

# Sets the version of packages/b and the range it depends on a with, in its
# package.json and in the lockfile.
bump_b() {
	jq --tab --arg v "$1" --arg range "$2" '.version = $v | .dependencies.a = $range' packages/b/package.json > package.tmp
	mv package.tmp packages/b/package.json
	sed -i.bak "s/specifier: workspace:.*/specifier: $2/" pnpm-lock.yaml
	rm pnpm-lock.yaml.bak
}

# Rule 3: a release that also moves a workspace range, in package.json and in
# the lockfile's specifier, like changesets' updateInternalDependencies.
workspace_fixture workspace-range
bump 1.1.0
bump_b 1.0.1 workspace:^1.1.0
printf '# a\n\n## 1.1.0\n\n- Add a.\n' > packages/a/CHANGELOG.md
git rm -q .changeset/brave-fox.md
commit "chore(release): version packages"
check workspace-range push "$(push_event "$start" "$(git rev-parse HEAD)")" false

# Rule 3: any other lockfile change, like a resolved version, isn't release-only.
workspace_fixture lockfile-version
bump 1.1.0
bump_b 1.0.1 workspace:^1.1.0
sed -i.bak 's/version: 2.1.2/version: 2.1.3/' pnpm-lock.yaml
rm pnpm-lock.yaml.bak
commit "a release and a resolved version"
check lockfile-version push "$(push_event "$start" "$(git rev-parse HEAD)")" true pnpm-lock.yaml

# Rule 3: a specifier that moves to another indentation isn't the same entry.
workspace_fixture lockfile-indent
bump_b 1.0.1 workspace:^1.1.0
sed -i.bak 's/^        specifier: workspace:/      specifier: workspace:/' pnpm-lock.yaml
rm pnpm-lock.yaml.bak
commit "a specifier at another indentation"
check lockfile-indent push "$(push_event "$start" "$(git rev-parse HEAD)")" true pnpm-lock.yaml

# Rule 3: a specifier added without one removed isn't a moved range.
workspace_fixture lockfile-unpaired
sed -i.bak 's/^\( *specifier: workspace:.*\)$/\1\
\1/' pnpm-lock.yaml
rm pnpm-lock.yaml.bak
commit "a second specifier"
check lockfile-unpaired push "$(push_event "$start" "$(git rev-parse HEAD)")" true pnpm-lock.yaml

# Rule 3: a workspace range that leaves the workspace isn't release-only. Only
# package.json changes, so the lockfile can't decide.
workspace_fixture range-to-registry
jq --tab '.version = "1.0.1" | .dependencies.a = "^1.1.0"' packages/b/package.json > package.tmp
mv package.tmp packages/b/package.json
commit "b takes a from the registry"
check range-to-registry push "$(push_event "$start" "$(git rev-parse HEAD)")" true packages/b/package.json

# Rule 3: a new dependency isn't release-only, even on the workspace.
workspace_fixture added-dependency
jq --tab '.version = "1.0.1" | .dependencies.c = "workspace:^1.0.0"' packages/b/package.json > package.tmp
mv package.tmp packages/b/package.json
commit "b adds a dependency"
check added-dependency push "$(push_event "$start" "$(git rev-parse HEAD)")" true packages/b/package.json

# Rule 3: a field outside the dependencies isn't release-only.
workspace_fixture other-field
bump_b 1.0.1 workspace:^1.1.0
jq --tab '.description = "b"' packages/b/package.json > package.tmp
mv package.tmp packages/b/package.json
commit "a release and a description"
check other-field push "$(push_event "$start" "$(git rev-parse HEAD)")" true packages/b/package.json

# Rule 5: a docs-only pull request matches none of the paths.
fixture docs-only
git switch -q -c docs
echo 'More.' >> docs/guide.md
commit "docs"
check docs-only pull_request "$(pr_event "$start" "$(git rev-parse HEAD)" docs)" false

# Rule 5: a source change runs, and the summary lists the files that matched.
fixture source
echo 'export const b = 2;' >> packages/a/index.js
echo 'More.' >> docs/guide.md
commit "source and docs"
check source push "$(push_event "$start" "$(git rev-parse HEAD)")" true packages/a/index.js
# `*` stays inside one directory, so `packages/*` doesn't reach packages/a/.
PATHS='packages/*' check single-star push "$(push_event "$start" "$(git rev-parse HEAD)")" false

# Rules 3 and 5: a file moved out of the paths still counts, by its old path,
# even into a release path like .changeset/.
fixture rename
git mv packages/a/index.js .changeset/index.js
commit "move a source file"
check rename push "$(push_event "$start" "$(git rev-parse HEAD)")" true packages/a/index.js

# Rule 5 with `ignore`: a file counts only when it matches `paths` and no
# `ignore` glob, so `paths: **` with `ignore: docs/**` is everything but docs.
fixture ignore
git switch -q -c docs
echo 'More.' >> docs/guide.md
commit "docs"
docs="$(git rev-parse HEAD)"
PATHS='**' IGNORE='docs/**' check ignore-guides pull_request "$(pr_event "$start" "$docs" docs)" false
summary_has ignore-guides "match \`paths\` and no \`ignore\` glob"
# `*` stays inside one directory, so `*.md` doesn't reach docs/guide.md.
PATHS='**' IGNORE='*.md' check ignore-star pull_request "$(pr_event "$start" "$docs" docs)" true docs/guide.md
# A line starting with `!` is read as a path, so it ignores nothing.
PATHS='**' IGNORE='!docs/**' check ignore-bang pull_request "$(pr_event "$start" "$docs" docs)" true docs/guide.md
# Blank lines and surrounding spaces are dropped, and the summary lists only
# the files that count as source.
echo 'export const b = 2;' >> packages/a/index.js
commit "source"
PATHS='**' IGNORE=$'\n  docs/**  \n' check ignore-mixed pull_request "$(pr_event "$start" "$(git rev-parse HEAD)" docs)" true packages/a/index.js
summary_lacks ignore-mixed docs/guide.md
# A file in a folder no list names yet counts.
before="$(git rev-parse HEAD)"
mkdir -p tools
echo 'export const t = 1;' > tools/index.js
commit "a new top-level folder"
PATHS='**' IGNORE='docs/**' check ignore-new-folder push "$(push_event "$before" "$(git rev-parse HEAD)")" true tools/index.js

# A source file moved into an ignored folder counts, by its old path.
fixture ignore-rename
git mv packages/a/index.js docs/index.js
commit "move a source file into docs"
PATHS='**' IGNORE='docs/**' check ignore-rename push "$(push_event "$start" "$(git rev-parse HEAD)")" true packages/a/index.js

# Rule 4: a pull request diffs against its merge base, so source changes that
# reached main after the branch started don't count.
fixture merge-base
git switch -q -c docs
echo 'More.' >> docs/guide.md
commit "docs"
head="$(git rev-parse HEAD)"
git switch -q main
echo 'export const b = 2;' >> packages/a/index.js
commit "source on main"
check merge-base pull_request "$(pr_event "$(git rev-parse HEAD)" "$head" docs)" false

# Rule 4: a merge group diffs against its base_sha.
fixture merge-group
echo 'export const b = 2;' >> packages/a/index.js
commit "source already on main"
base="$(git rev-parse HEAD)"
echo 'More.' >> docs/guide.md
commit "docs in the queue"
check merge-group merge_group "$(jq -n --arg base "$base" --arg head "$(git rev-parse HEAD)" '{merge_group: {base_sha: $base, head_sha: $head}}')" false

# Rule 4: a push diffs against its before.
fixture push-before
echo 'export const b = 2;' >> packages/a/index.js
commit "source"
before="$(git rev-parse HEAD)"
echo 'More.' >> docs/guide.md
commit "docs"
check push-before push "$(push_event "$before" "$(git rev-parse HEAD)")" false

# Rule 6: errors fail open, with a warning.
fixture errors
echo 'More.' >> docs/guide.md
commit "docs"
head="$(git rev-parse HEAD)"
check new-branch push "$(push_event "$ZERO" "$head")" true warn
check missing-base push "$(push_event "$MISSING" "$head")" true warn
check missing-base-pr pull_request "$(pr_event "$MISSING" "$head" docs)" true warn
check no-payload-sha merge_group '{"merge_group": {}}' true warn
check bad-payload pull_request '{"pull_request": "not an object"}' true warn
check not-json push 'not json' true warn
PATHS='../outside/**' check bad-pathspec push "$(push_event "$start" "$head")" true warn
IGNORE='../outside/**' check bad-ignore push "$(push_event "$start" "$head")" true warn
summary_has bad-ignore "Git rejected the \`ignore\` input."

fixture force-push
echo 'export const b = 2;' >> packages/a/index.js
commit "source, later dropped"
dropped="$(git rev-parse HEAD)"
git reset -q --hard "$start"
echo 'More.' >> docs/guide.md
commit "docs"
check force-push push "$(push_event "$dropped" "$(git rev-parse HEAD)")" true warn

PATHS='' check empty-paths push "$(push_event "$start" "$(git rev-parse HEAD)")" true warn
# Exclusions alone would mean everything but them, so an empty `paths` still
# fails open when `ignore` is set.
PATHS='' IGNORE='docs/**' check empty-paths-ignore push "$(push_event "$start" "$(git rev-parse HEAD)")" true warn

if [ "$failures" -gt 0 ]; then
	echo "::error::$failures changes fixture(s) failed."
	exit 1
fi
echo "Every changes fixture passed."
