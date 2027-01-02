// Gives a repository's main package at least a minor in every release, and a major when a package
// that counts gets one, for the main-package action. Everything comes in through the environment,
// so the script runs unchanged outside Actions, as test/main-package/ runs it:
//
// - PACKAGE: the main package's name.
// - IGNORE: the public packages that don't count, one name per line.
// - ZERO_MAJOR_AS_MINOR: `true` gives a 0.x main package a minor for another package's major.
//
// It runs from the repository's root, before `changeset version`, which uses up the changeset it
// writes. It reads packages and changesets through the repository's own @changesets/cli, so it sees
// what that command will see. Every error stops the release, since a typo would otherwise switch
// the rule off with no sign.
import { writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const CHANGESET_ID = "main-package";
const CHANGESET_PATH = `.changeset/${CHANGESET_ID}.md`;
const BUMPS = ["none", "patch", "minor", "major"];

/** Returns the largest of these bumps, or `none` without any. */
const largest = (bumps) => BUMPS[Math.max(0, ...bumps.map((bump) => BUMPS.indexOf(bump)))];

/** Returns the bump the main package needs beyond its pending ones, or `none`. */
function missingBump({ releases, mainPackage, ignored, holdAtMinor }) {
	const counted = releases.filter(({ name }) => !ignored.includes(name));
	if (counted.length === 0) return "none";

	const needed = holdAtMinor ? "minor" : largest(["minor", ...counted.map(({ type }) => type)]);
	const pending = largest(
		counted.filter(({ name }) => name === mainPackage).map(({ type }) => type),
	);
	return BUMPS.indexOf(pending) >= BUMPS.indexOf(needed) ? "none" : needed;
}

/** Loads the packages the repository's @changesets/cli itself uses. */
async function loadChangesets(root) {
	let cli;
	try {
		cli = createRequire(join(root, "package.json")).resolve("@changesets/cli/package.json");
	} catch (cause) {
		throw new Error(`Can't find @changesets/cli in ${root}. Install the dependencies first.`, {
			cause,
		});
	}
	const load = (name) => import(pathToFileURL(createRequire(cli).resolve(name)).href);
	const [{ getPackages }, { readConfig }, { readChangesets }] = await Promise.all(
		["@manypkg/get-packages", "@changesets/config", "@changesets/read"].map(load),
	);
	return { getPackages, readConfig, readChangesets };
}

/** Reads the settings, and throws on one that can't be right. */
function readSettings(env, publicPackages) {
	const mainPackage = (env.PACKAGE ?? "").trim();
	const ignored = (env.IGNORE ?? "")
		.split("\n")
		.map((line) => line.trim())
		.filter(Boolean);
	const zeroMajorAsMinor = env.ZERO_MAJOR_AS_MINOR || "false";

	if (!publicPackages.has(mainPackage)) {
		throw new Error(`The main package "${mainPackage}" isn't a public package of this repository.`);
	}
	for (const name of ignored) {
		if (!publicPackages.has(name)) {
			throw new Error(`"${name}" in ignore isn't a public package of this repository.`);
		}
	}
	if (ignored.includes(mainPackage)) {
		throw new Error(`ignore holds the main package, "${mainPackage}", which always counts.`);
	}
	if (!["true", "false"].includes(zeroMajorAsMinor)) {
		throw new Error(`zero-major-as-minor is "${zeroMajorAsMinor}", not true or false.`);
	}

	const isZero = publicPackages.get(mainPackage).version.startsWith("0.");
	return { mainPackage, ignored, holdAtMinor: zeroMajorAsMinor === "true" && isZero };
}

async function main() {
	const root = process.cwd();
	const { getPackages, readConfig, readChangesets } = await loadChangesets(root);

	const workspace = await getPackages(root);
	const publicPackages = new Map(
		workspace.packages
			.filter(({ packageJson }) => !packageJson.private)
			.map(({ packageJson }) => [packageJson.name, packageJson]),
	);
	const settings = readSettings(process.env, publicPackages);

	const { config, errors } = await readConfig(root, workspace);
	if (errors) throw new Error(`.changeset/config.json is invalid: ${errors.join(" ")}`);

	// Changesets never releases a package its own config ignores, and keeps its changeset pending, so
	// counting one would bump the main package again in every release.
	const releases = (await readChangesets(root))
		.filter(({ id }) => id !== CHANGESET_ID)
		.flatMap((changeset) => changeset.releases)
		.filter(
			({ name, type }) =>
				type !== "none" && publicPackages.has(name) && !config.ignore.includes(name),
		);

	const bump = missingBump({ releases, ...settings });
	if (bump === "none") {
		console.log(`No changeset added: ${settings.mainPackage} needs no further bump.`);
		return;
	}

	const names = [...new Set(releases.map(({ name }) => `\`${name}\``))].toSorted().join(", ");
	writeFileSync(
		CHANGESET_PATH,
		`---\n"${settings.mainPackage}": ${bump}\n---\n\nPackages changed in this release: ${names}.\n`,
	);
	console.log(`Added ${CHANGESET_PATH}: a ${bump} for ${settings.mainPackage}.`);
}

try {
	await main();
} catch (error) {
	console.log(`::error title=Main package::${error.message.replaceAll("\n", " ")}`);
	process.exitCode = 1;
}
