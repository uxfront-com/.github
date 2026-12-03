# Docs structure

This file gives the docs of every UXFront project one structure. Each page is one of a few page types, and each page type has the same sections, in the same order, under the same names. That way, a reader who knows one site finds their way around the others, and a page reads the same whoever wrote it. Below are the page types and the outline of each, one name for each section the projects share, the sections we've retired and the words a heading may capitalize.

It covers the Open Components, Unframework, Styleframe and Inkline docs sites, and the README of each repository and each published package. A repository's writing guide adds only what's its own: the page types only that product has, the headings its build or tests read and a table that says which page type each page is ([Repository guides](#repository-guides)).

## At a glance

| Page type       | For                                                    | Model page                                   |
| --------------- | ------------------------------------------------------ | -------------------------------------------- |
| Introduction    | Someone who's never used the product                   | Inkline's [Introduction][introduction]       |
| Installation    | Getting the product into a project                     | Inkline's [Installation][installation]       |
| Guide           | Going from a starting point to a working result        | Inkline's [Theming][theming]                 |
| Concept         | One idea, and how to use it                            | Unframework's [Props][props]                 |
| Reference       | The facts about one thing, for looking up              | Unframework's [Targets][targets]             |
| Index           | The first page of a section, which points into it      | Open Components' [Components][components]    |
| Changelog entry | One release, or one addition like a new component page | Open Components' [Input entry][input]        |
| README          | The front page of a repository or a package            | The [`@uxfront/scene` README][scene], on npm |

[introduction]: https://github.com/uxfront-com/inkline/blob/main/apps/docs/content/docs/01.getting-started/00.index.md
[installation]: https://github.com/uxfront-com/inkline/blob/main/apps/docs/content/docs/01.getting-started/01.installation.md
[theming]: https://github.com/uxfront-com/inkline/blob/main/apps/docs/content/docs/01.getting-started/03.theming.md
[props]: https://github.com/uxfront-com/unframework/blob/main/apps/web/content/docs/2.components/01.props.md
[targets]: https://github.com/uxfront-com/unframework/blob/main/apps/web/content/docs/3.reference/1.targets.md
[components]: https://github.com/uxfront-com/open-components/blob/main/content/docs/3.components/index.md
[input]: https://github.com/uxfront-com/open-components/blob/main/content/changelog/input.md
[scene]: https://www.npmjs.com/package/@uxfront/scene

## Page types

Every page is one of the types below. Each type has an outline: how the page opens and which `##` headings it has, in order. Each outline also names a model page that already follows it. Read the model before you write a page of its type.

An outline is a code block with the language `outline`, and each of its lines is one of these:

- `model: <repository> <path>` is the model page, by its path in that `uxfront-com` repository.
- `opening: prose` means the page starts with a paragraph, after its front matter and after a README's title. A heading, a component, a table, a list, a code block or an image there doesn't count.
- `h1: none` or `h1: one` says whether the page has a `#` title. A docs page takes its title from its front matter, so it has none.
- `required: <heading>` and `optional: <heading>` give a `##` heading, with its exact text, in the order the page has it.
- `*` stands for the page's topic sections. A page has as many as it needs. It picks their order and their names.
- `one-of: <heading>, <heading>` means the page has at least one of those headings.

A page type that only one product has, like an Open Components component page or an Inkline recipe page, is set out in that repository's guide. The guide names its model page too. The page still opens with a paragraph, has none of the [retired sections](#retired-sections), writes its headings in sentence case and uses the [section names](#section-names) for the sections it shares with other pages.

### Introduction

The Introduction is the first page of a site, for someone who's never used the product. It opens with what the product lets people do, and who it's for.

```outline
model: inkline apps/docs/content/docs/01.getting-started/00.index.md
opening: prose
h1: none
optional: At a glance
*
optional: FAQ
optional: Next steps
optional: Sources
```

### Installation

An Installation page gets the product into a project. It opens with what you install and what you need first. Then each step gets a section, and its heading names the action, like "Install the package".

```outline
model: inkline apps/docs/content/docs/01.getting-started/01.installation.md
opening: prose
h1: none
*
optional: Next steps
```

### Guide

A guide takes you from a starting point to a working result. It opens with what you'll have at the end and what you need first. Each step gets a section, and the page ends on where to go next.

```outline
model: inkline apps/docs/content/docs/01.getting-started/03.theming.md
opening: prose
h1: none
*
required: Next steps
```

### Concept

A Concept page explains one idea, like props or theming, and how you use it. It opens with what the idea lets you do.

```outline
model: unframework apps/web/content/docs/2.components/01.props.md
opening: prose
h1: none
optional: At a glance
*
optional: FAQ
optional: Next steps
optional: Sources
```

### Reference

A Reference page gives the facts about one thing, like a set of options or targets, for a reader who already knows what they're looking for. It opens with what it covers, often followed by a table.

```outline
model: unframework apps/web/content/docs/3.reference/1.targets.md
opening: prose
h1: none
optional: At a glance
*
optional: FAQ
optional: Sources
```

### Index

An Index page is the first page of a section of the site. It opens with what the section covers and where to start, then lists its pages, in groups or as one list.

```outline
model: open-components content/docs/3.components/index.md
opening: prose
h1: none
*
optional: FAQ
```

### Changelog entry

A changelog entry covers one release, or one addition like a new component page. It opens with the news and what it means for you. Then it lists the changes as short points, under these headings.

```outline
model: open-components content/changelog/input.md
opening: prose
h1: none
optional: Breaking changes
optional: New
optional: Improved
optional: Fixed
optional: Notes
one-of: New, Improved, Fixed
```

### README

A README is the front page of a repository or a package, on GitHub and on npm. Its `#` title is the repository's or the package's name. It opens with what the thing is, in one sentence a stranger could repeat. When it has "Install" and "Usage", they come first, so you can copy the command and the first example straight away.

```outline
model: uxfront packages/scene/README.md
opening: prose
h1: one
optional: Install
optional: Usage
*
optional: FAQ
optional: Sources
```

## Section names

A section that several projects have goes by one name everywhere, so you find it under the same heading on every site. When a `##` heading matches a name below or a name it replaces, ignoring case, it takes the name's exact text. So "Next Steps" becomes "Next steps", and "Frequently Asked Questions" becomes "FAQ". Only a whole heading counts, so a step like "Install the package" keeps its text.

| Name             | Replaces                         | What it holds                                                                    |
| ---------------- | -------------------------------- | -------------------------------------------------------------------------------- |
| At a glance      |                                  | A table of the facts a reader checks first, like a component's role and keyboard |
| Install          | Installation, Setup, Quick start | The install command, and what you need before you run it                         |
| Usage            | Quick start                      | The smallest complete example that works, imports included                       |
| How it works     |                                  | What happens underneath, for a reader who wants the mechanism                    |
| Anatomy          |                                  | The parts of a component, each with its name                                     |
| Examples         |                                  | Worked examples, after the first one in "Usage"                                  |
| Accessibility    |                                  | How it works with a keyboard, a screen reader and other assistive technology     |
| Customization    |                                  | How to change its look or its behavior                                           |
| API reference    |                                  | Its props, slots, events and options, in tables, with each name in code format   |
| Status           |                                  | What's ready, what's not yet and what's on its way                               |
| For agents       |                                  | What coding agents can read, run or install, like an MCP server or a plugin      |
| Where this fits  |                                  | How this project or package relates to the others                                |
| Contributing     |                                  | How to report a problem and send a change                                        |
| FAQ              | Frequently Asked Questions       | Questions, each answered in its first sentence                                   |
| Next steps       | Enjoy using styleframe           | Where to go next, like the reference page or the related guide                   |
| Sources          | Resources                        | The sources the page relies on, with what each one gave it                       |
| Breaking changes | Breaking                         | In a changelog entry, what you have to change when you upgrade                   |
| New              |                                  | In a changelog entry, what's new                                                 |
| Improved         | Under the hood                   | In a changelog entry, what works better than it did                              |
| Fixed            |                                  | In a changelog entry, what was broken and works now                              |
| Notes            |                                  | In a changelog entry, anything else you should know about the release            |

"Quick start" takes the name of what it holds: "Install" when it installs the product, and "Usage" when it shows the first example.

A heading's text is also its anchor, so renaming a heading changes its URL. Links break. Change every link, test and tool that names the old heading in the same pull request.

## Retired sections

We've retired three sections. Each of them gathers points that belong in another part of the page. So a page has none of them:

| Section                                | Why we retired it                                                                                     | Where its points go                                                                             |
| -------------------------------------- | ----------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| Overview                               | The opening paragraph already says what the thing is, so an Overview says it again under a heading.   | The opening paragraph. A table of facts goes under "At a glance".                               |
| "Why use…?"                            | What a thing lets you do is the first thing you need to know, so it belongs in the opening.           | The opening. A reason that's about one feature goes in that feature's section.                  |
| "Best practices", and any list of tips | A rule kept apart from the thing it's about is missed by someone who reads only that thing's section. | The section about the thing each rule is about, with what goes wrong without it and what to do. |

## Proper nouns

Headings are in sentence case. The first word starts with a capital, and so do proper nouns. An acronym, like CSS or WCAG, keeps its capitals, and code keeps its own case. These are the proper nouns every project shares, and a repository's guide adds its own, like its component names:

| Proper noun     | What it names         |
| --------------- | --------------------- |
| UXFront         | The organization      |
| Open Components | A project             |
| Unframework     | A project             |
| Styleframe      | A project             |
| Inkline         | A project             |
| Testlane        | A project             |
| React           | A framework           |
| Vue             | A framework           |
| Svelte          | A framework           |
| Angular         | A framework           |
| Solid           | A framework           |
| Qwik            | A framework           |
| Astro           | A framework           |
| Nuxt            | A framework           |
| Vite            | A build tool          |
| TypeScript      | A language            |
| JavaScript      | A language            |
| Node.js         | A runtime             |
| GitHub          | A service             |
| Alex Grozav     | The projects' creator |

A proper noun can be more than one word, like "Open Components". The first column holds the exact text a heading uses.

## Repository guides

Each repository's writing guide says which page type each of its pages is, in a table with the header `| Path | Page type | Note |`. Each path is a glob from the repository's root, and the first row that matches a page decides its type. The type is one of these:

- A page type from this file, like `Guide` or `README`.
- `product:<Name>`, for a page type only that product has, like `product:Component`. The guide sets out its outline.
- `generated`, for a page a script writes. Change the script instead of the page, since the next run writes over the page.
- `skip`, for a page outside the docs, like a homepage, a legal page or a post someone signs.

The Note column says why a page is `generated` or `skip`.

A guide can hold two more tables. `| Proper noun |` adds the names only that product has. `| Kept heading | Read by |` lists each heading that the repository's build, tests or tools read by its exact text, with the file that reads it. A kept heading keeps its text and its case, so the code that reads it keeps working.
