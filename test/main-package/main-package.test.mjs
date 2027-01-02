// Tests the main-package action's script. Each test builds a small workspace in a temporary folder,
// runs the script there, then the real `changeset version`, and compares the versions.
//
//   pnpm -C test/main-package install --frozen-lockfile
//   node --test test/main-package/main-package.test.mjs
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
	existsSync,
	mkdirSync,
	mkdtempSync,
	readFileSync,
	rmSync,
	symlinkSync,
	writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const script = join(here, "../../.github/actions/main-package/main-package.mjs");
const modules = join(here, "node_modules");
const changesetBin = join(modules, "@changesets/cli/bin.js");

const write = (path, content) => {
	mkdirSync(dirname(path), { recursive: true });
	writeFileSync(path, content);
};

/**
 * Builds a workspace. `packages` maps a name to its version, or to the fields and the folder it
 * sets, and `changesets` lists the bumps of each pending changeset.
 */
function workspace(t, { packages, changesets = [], config = {}, install = true }) {
	const root = mkdtempSync(join(tmpdir(), "main-package-"));
	t.after(() => rmSync(root, { recursive: true, force: true }));

	write(join(root, "package.json"), JSON.stringify({ name: "root", private: true }));
	write(join(root, "pnpm-workspace.yaml"), "packages: [packages/*, tools/*]\n");
	write(join(root, ".changeset/config.json"), JSON.stringify(config));
	if (install) symlinkSync(modules, join(root, "node_modules"));

	const folders = {};
	for (const [name, value] of Object.entries(packages)) {
		const { folder = "packages", ...fields } =
			typeof value === "string" ? { version: value } : value;
		folders[name] = join(root, folder, name.replace("/", "-"));
		write(join(folders[name], "package.json"), JSON.stringify({ name, ...fields }));
	}
	let count = 0;
	const add = (bumps) => {
		const lines = Object.entries(bumps).map(([name, bump]) => `"${name}": ${bump}\n`);
		const content = `---\n${lines.join("")}---\n\nChange ${count}.\n`;
		write(join(root, `.changeset/change-${count}.md`), content);
		count += 1;
	};
	changesets.forEach(add);

	const added = join(root, ".changeset/main-package.md");
	return {
		/** Adds a pending changeset with these bumps. */
		add,
		/** Runs the script with only these settings in its environment. */
		step: (env) =>
			spawnSync(process.execPath, [script], { cwd: root, env, encoding: "utf8" }),
		added: () => (existsSync(added) ? readFileSync(added, "utf8") : undefined),
		changelog: (name) => readFileSync(join(folders[name], "CHANGELOG.md"), "utf8"),
		/** Runs `changeset version` and returns each package's version. */
		version() {
			const run = spawnSync(process.execPath, [changesetBin, "version"], {
				cwd: root,
				encoding: "utf8",
			});
			assert.equal(run.status, 0, run.stdout + run.stderr);
			return Object.fromEntries(
				Object.entries(folders).map(([name, folder]) => [
					name,
					JSON.parse(readFileSync(join(folder, "package.json"), "utf8")).version,
				]),
			);
		},
	};
}

/** Runs the step for `main`, checks that it passed, and returns the workspace. */
function stepped(t, { env = {}, ...options }) {
	const built = workspace(t, options);
	const run = built.step({ PACKAGE: "main", ...env });
	assert.equal(run.status, 0, run.stdout + run.stderr);
	return built;
}

const packages = { main: "1.1.0", a: "1.0.0", b: "1.0.0" };

for (const bump of ["patch", "minor"]) {
	test(`1. a ${bump} to another package gives the main package a minor`, (t) => {
		const run = stepped(t, { packages, changesets: [{ a: bump }] });
		assert.equal(run.version().main, "1.2.0");
	});
}

test("2. a patch to the main package becomes a minor, and its own entry stays", (t) => {
	const run = stepped(t, { packages, changesets: [{ main: "patch" }] });
	assert.equal(run.version().main, "1.2.0");
	assert.match(run.changelog("main"), /### Patch Changes\n\n- Change 0\./);
});

test("3. a major to another package gives the main package a major, over its own minor", (t) => {
	const run = stepped(t, { packages, changesets: [{ main: "minor" }, { a: "major" }] });
	assert.equal(run.version().main, "2.0.0");
});

test("4. zero-major-as-minor holds a 0.x main package at a minor, and only then", (t) => {
	const main = (version, setting) =>
		stepped(t, {
			packages: { ...packages, main: version },
			changesets: [{ a: "major" }],
			env: setting === undefined ? {} : { ZERO_MAJOR_AS_MINOR: setting },
		}).version().main;
	assert.equal(main("0.4.0", "true"), "0.5.0");
	assert.equal(main("1.1.0", "true"), "2.0.0");
	assert.equal(main("0.4.0", "false"), "1.0.0");
	assert.equal(main("0.4.0"), "1.0.0");
});

test("5. an ignored package doesn't count alone, and its major doesn't count beside another", (t) => {
	const env = { IGNORE: "\n  a  \n" };
	const alone = stepped(t, { packages, changesets: [{ a: "major" }], env });
	assert.equal(alone.added(), undefined);
	assert.equal(alone.version().main, "1.1.0");

	const beside = stepped(t, { packages, changesets: [{ a: "major" }, { b: "patch" }], env });
	assert.equal(beside.version().main, "1.2.0");
});

test("6. packages in different workspace folders are all found", (t) => {
	const run = stepped(t, {
		packages: { ...packages, tool: { version: "1.0.0", folder: "tools" } },
		changesets: [{ tool: "major" }],
	});
	assert.equal(run.version().main, "2.0.0");
});

for (const [pending, other, version] of [
	["minor", "patch", "1.2.0"],
	["major", "major", "2.0.0"],
	["major", "patch", "2.0.0"],
]) {
	test(`7. a pending ${pending} for the main package is enough beside a ${other}`, (t) => {
		const run = stepped(t, { packages, changesets: [{ main: pending }, { a: other }] });
		assert.equal(run.added(), undefined);
		assert.equal(run.version().main, version);
	});
}

test("8. zero-major-as-minor keeps a hand-written major for a 0.x main package", (t) => {
	const run = stepped(t, {
		packages: { ...packages, main: "0.4.0" },
		changesets: [{ main: "major" }, { a: "major" }],
		env: { ZERO_MAJOR_AS_MINOR: "true" },
	});
	assert.equal(run.added(), undefined);
	assert.equal(run.version().main, "1.0.0");
});

test("9. no changeset adds nothing", (t) => {
	assert.equal(stepped(t, { packages }).added(), undefined);
});

for (const [what, options] of [
	["a none bump", { packages, changesets: [{ a: "none" }] }],
	[
		"a private package",
		{
			packages: { ...packages, a: { version: "1.0.0", private: true } },
			changesets: [{ a: "major" }],
		},
	],
	[
		"a package the Changesets config ignores",
		{ packages, changesets: [{ a: "major" }], config: { ignore: ["a"] } },
	],
]) {
	test(`10. ${what} adds nothing`, (t) => {
		const run = stepped(t, options);
		assert.equal(run.added(), undefined);
		assert.equal(run.version().main, "1.1.0");
	});
}

test("11. running the step twice leaves the same file and the same versions", (t) => {
	const options = { packages, changesets: [{ a: "major" }] };
	const once = stepped(t, options);
	const twice = stepped(t, options);
	assert.equal(twice.step({ PACKAGE: "main" }).status, 0);
	assert.ok(once.added());
	assert.equal(twice.added(), once.added());
	assert.deepEqual(twice.version(), once.version());
});

test("11. running the step again after another changeset names both packages", (t) => {
	const run = stepped(t, { packages, changesets: [{ a: "patch" }] });
	run.add({ b: "patch" });
	assert.equal(run.step({ PACKAGE: "main" }).status, 0);
	assert.match(run.added(), /: `a`, `b`\.$/m);
});

test("12. a package that doesn't depend on the main one keeps its version", (t) => {
	const options = {
		packages: {
			...packages,
			b: { version: "1.0.0", dependencies: { a: "workspace:^" } },
			c: "1.0.0",
		},
		changesets: [{ a: "major" }, { c: "patch" }],
	};
	const { main: withStep, ...others } = stepped(t, options).version();
	const { main: without, ...expected } = workspace(t, options).version();
	assert.notEqual(withStep, without);
	assert.deepEqual(others, expected);
});

test("13. the changelog entry names each changed package once, in order, ignored ones too", (t) => {
	const run = stepped(t, {
		packages: { ...packages, "@scope/c": "1.0.0" },
		changesets: [{ b: "patch", a: "patch" }, { b: "minor" }, { "@scope/c": "patch" }],
		env: { IGNORE: "a" },
	});
	run.version();
	assert.match(
		run.changelog("main"),
		/^- Packages changed in this release: `@scope\/c`, `a`, `b`\.$/m,
	);
});

for (const [what, { named, ...options }] of Object.entries({
	"a main package that doesn't exist": { env: { PACKAGE: "mian" }, named: '"mian"' },
	"a main package that's private": { env: { PACKAGE: "hidden" }, named: '"hidden"' },
	"no main package": { env: { PACKAGE: "" }, named: '""' },
	"an ignore line that matches nothing": { env: { IGNORE: "a\nbb" }, named: '"bb"' },
	"the main package in ignore": { env: { IGNORE: "main" }, named: '"main"' },
	"a zero-major-as-minor that isn't a boolean": {
		env: { ZERO_MAJOR_AS_MINOR: "yes" },
		named: '"yes"',
	},
	"no @changesets/cli": { install: false, named: "@changesets/cli" },
	"an invalid Changesets config": { config: { ignore: 1 }, named: ".changeset/config.json" },
})) {
	test(`14. ${what} stops the step`, (t) => {
		const built = workspace(t, {
			packages: { ...packages, hidden: { version: "1.0.0", private: true } },
			changesets: [{ a: "patch" }],
			...options,
		});
		const run = built.step({ PACKAGE: "main", ...options.env });
		assert.notEqual(run.status, 0);
		assert.match(run.stdout, /^::error title=Main package::/m);
		assert.ok(run.stdout.includes(named), run.stdout);
		assert.equal(built.added(), undefined);
	});
}
