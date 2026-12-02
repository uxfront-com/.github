#!/usr/bin/env bash
# Decides whether a change touches a repository's source, for the changes
# action. Everything comes in through the environment, so the script runs
# unchanged outside Actions, as test/changes/test.sh runs it:
#
# - PATHS: the caller's globs, one per line.
# - IGNORE: the globs, one per line, of files inside PATHS that aren't source.
# - GITHUB_EVENT_NAME and GITHUB_EVENT_PATH: the event and its payload.
# - GITHUB_OUTPUT and GITHUB_STEP_SUMMARY: where the decision goes.
#
# It runs in the caller's checkout, which needs the history between the two
# commits it compares, like `fetch-depth: 0`. Every error sets `source` to
# true, with a warning that says why, so a mistake here never skips a check.
set -euo pipefail

# The branch changesets/action opens the Version Packages pull request from.
RELEASE_BRANCH=changeset-release/main
# The `before` of a push that creates a branch.
ZERO_SHA=0000000000000000000000000000000000000000

matched=()

# Writes the decision to the output, the log and the step summary, then exits.
finish() {
	local source=$1 reason=$2
	echo "source=$source" >> "$GITHUB_OUTPUT"
	echo "source=$source: $reason"
	{
		echo "### Changes"
		echo
		if [ "$source" = true ]; then
			echo "**source: \`true\`**, so the gated jobs run. $reason"
		else
			echo "**source: \`false\`**, so the gated jobs skip. $reason"
		fi
		if [ ${#matched[@]} -gt 0 ]; then
			echo
			echo "<details><summary>${#matched[@]} matched file(s)</summary>"
			echo
			# shellcheck disable=SC2016 # the backticks are Markdown
			printf -- '- `%s`\n' "${matched[@]}"
			echo
			echo "</details>"
		fi
	} >> "$GITHUB_STEP_SUMMARY"
	exit 0
}

fail_open() {
	echo "::warning title=Changes::$1 The build suite runs."
	finish true "$1 The build suite runs."
}

# A backstop for an error no check below expects.
trap 'fail_open "Line $LINENO of changes.sh failed: $BASH_COMMAND."' ERR

# Prints a field of the event payload, or nothing when it's missing.
field() { jq -r "$1 // empty" "$GITHUB_EVENT_PATH"; }

# Fails open unless the commit is in the checkout.
need_commit() {
	if [ -z "$2" ]; then
		fail_open "The event has no $1."
	fi
	if ! git cat-file -e "$2^{commit}" 2> /dev/null; then
		fail_open "The $1 \`$2\` isn't in the checkout. Check out with \`fetch-depth: 0\`."
	fi
}

# Drops what a release changes in a package.json: the top-level `version`, and
# the value of each dependency on the workspace, which changesets bumps with
# its updateInternalDependencies. The key stays, so adding or removing a
# dependency, or moving one off the workspace, still shows.
# shellcheck disable=SC2016 # $field is jq's
RELEASE_FIELDS='del(.version)
	| reduce ("dependencies", "devDependencies", "peerDependencies", "optionalDependencies") as $field (.;
		if (.[$field] | type) == "object" then
			.[$field] |= map_values(if type == "string" and startswith("workspace:") then "workspace:" else . end)
		else . end)'

# Succeeds when a package.json differs between $base and $head only in what a
# release changes. A file that's new, deleted or not a JSON object fails.
release_package() {
	local before after
	before="$(git show "$base:$1" 2> /dev/null | jq -S "$RELEASE_FIELDS" 2> /dev/null)" || return 1
	after="$(git show "$head:$1" 2> /dev/null | jq -S "$RELEASE_FIELDS" 2> /dev/null)" || return 1
	[ "$before" = "$after" ]
}

# Succeeds when every line pnpm-lock.yaml changes between $base and $head is a
# `specifier: workspace:` line, and each hunk removes and adds them in pairs at
# the same indentation, so each one only moves a range. A file that's new or
# deleted fails.
release_lockfile() {
	git cat-file -e "$base:$1" 2> /dev/null && git cat-file -e "$head:$1" 2> /dev/null || return 1
	git diff -U0 --no-renames "$base" "$head" -- "$1" | awk '
		function pair(i) {
			if (removed != added) exit 1
			for (i = 1; i <= removed; i++) if (old[i] != new[i]) exit 1
			removed = added = 0
		}
		/^@@/ { pair(); hunk = 1; next }
		!hunk { next }
		!/^[-+] *specifier: workspace:[^[:space:]]+$/ { bad = 1; exit }
		/^-/ { old[++removed] = match(substr($0, 2), /[^ ]/) }
		/^\+/ { new[++added] = match(substr($0, 2), /[^ ]/) }
		END { if (bad) exit 1; pair() }
	'
}

if ! jq -e 'type == "object"' "$GITHUB_EVENT_PATH" > /dev/null 2>&1; then
	fail_open "The event payload at \$GITHUB_EVENT_PATH isn't a JSON object."
fi

# Prints each line of an input without its surrounding spaces, skipping blank
# lines.
input_lines() {
	local line
	while IFS= read -r line; do
		line="${line#"${line%%[![:space:]]*}"}"
		line="${line%"${line##*[![:space:]]}"}"
		if [ -n "$line" ]; then
			printf '%s\n' "$line"
		fi
	done <<< "$1"
}

# Each line of `paths` becomes a Git glob pathspec: `*` stays inside one
# directory, and `**` crosses any number of them, as in GitHub's `paths` filter.
# Each line of `ignore` becomes the same glob, as an exclusion, which drops the
# files it matches from what the `paths` pathspecs match.
pathspecs=()
while IFS= read -r line; do
	pathspecs+=(":(glob)$line")
done < <(input_lines "${PATHS:-}")
excludes=()
while IFS= read -r line; do
	excludes+=(":(exclude,glob)$line")
done < <(input_lines "${IGNORE:-}")
if [ ${#pathspecs[@]} -eq 0 ]; then
	fail_open "The \`paths\` input is empty, so nothing counts as source."
fi

case "$GITHUB_EVENT_NAME" in
	pull_request)
		if [ "$(field .pull_request.head.ref)" = "$RELEASE_BRANCH" ] &&
			[ "$(field .pull_request.head.repo.full_name)" = "$(field .pull_request.base.repo.full_name)" ]; then
			finish false "A pull request from \`$RELEASE_BRANCH\` is the Version Packages pull request, which changes no source."
		fi
		base="$(field .pull_request.base.sha)"
		head="$(field .pull_request.head.sha)"
		need_commit "pull request base" "$base"
		need_commit "pull request head" "$head"
		if ! base="$(git merge-base "$base" "$head")"; then
			fail_open "The pull request's base and head have no merge base."
		fi
		compared="its merge base \`${base:0:7}\` on \`$(field .pull_request.base.ref)\`"
		;;
	merge_group)
		base="$(field .merge_group.base_sha)"
		head="$(field .merge_group.head_sha)"
		need_commit "merge group base_sha" "$base"
		need_commit "merge group head_sha" "$head"
		compared="the merge group's base \`${base:0:7}\`"
		;;
	push)
		base="$(field .before)"
		head="$(field .after)"
		if [ "$base" = "$ZERO_SHA" ]; then
			fail_open "The push creates a branch, so it has no \`before\` to compare with."
		fi
		need_commit "push's before" "$base"
		need_commit "push's after" "$head"
		if ! git merge-base --is-ancestor "$base" "$head"; then
			fail_open "The push's before \`${base:0:7}\` isn't an ancestor of its after \`${head:0:7}\`, like after a force push."
		fi
		compared="the push's before \`${base:0:7}\`"
		;;
	*)
		finish true "\`$GITHUB_EVENT_NAME\` always runs the build suite."
		;;
esac
compared="Compared \`${head:0:7}\` with $compared"

# --no-renames lists both paths of a moved file, so a source file moved to a
# release path, like .changeset/, isn't release-only. core.quotepath=off keeps
# non-ASCII names as they are.
changed_files() { git -c core.quotepath=off diff --name-only --no-renames "$base" "$head" "$@"; }

if ! changed="$(changed_files)"; then
	fail_open "Git couldn't diff \`${base:0:7}\` and \`${head:0:7}\`."
fi
if [ -z "$changed" ]; then
	finish false "$compared: no file changed."
fi

# The Version Packages pull request and its merge change only these files.
release_only=true
while IFS= read -r file; do
	case "$file" in
		.changeset/* | CHANGELOG.md | */CHANGELOG.md) ;;
		package.json | */package.json)
			if ! release_package "$file"; then
				release_only=false
				break
			fi
			;;
		pnpm-lock.yaml)
			if ! release_lockfile "$file"; then
				release_only=false
				break
			fi
			;;
		*)
			release_only=false
			break
			;;
	esac
done <<< "$changed"
if [ "$release_only" = true ]; then
	finish false "$compared: it changes only changesets, changelogs, package.json versions and workspace ranges, and the lockfile's workspace specifiers, like a Version Packages pull request or its merge."
fi

matching="match \`paths\`"
if [ ${#excludes[@]} -gt 0 ]; then
	# Exclusions alone mean everything but them, so this only checks that Git
	# takes them, to name the input it rejects.
	if ! changed_files -- "${excludes[@]}" > /dev/null; then
		fail_open "Git rejected the \`ignore\` input. Each line must be a glob inside the repository."
	fi
	pathspecs+=("${excludes[@]}")
	matching="$matching and no \`ignore\` glob"
fi
if ! source_files="$(changed_files -- "${pathspecs[@]}")"; then
	fail_open "Git rejected the \`paths\` input. Each line must be a glob inside the repository."
fi
total="$(wc -l <<< "$changed" | tr -d ' ')"
if [ -z "$source_files" ]; then
	finish false "$compared: none of the $total changed file(s) $matching."
fi
while IFS= read -r file; do
	matched+=("$file")
done <<< "$source_files"
finish true "$compared: ${#matched[@]} of the $total changed file(s) $matching."
