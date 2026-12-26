# Scaffold documentation

`.scaffold/docs` holds the source of getscaffold.dev, the site that documents the Scaffold template. The site is built with [Docusaurus](https://docusaurus.io/). Follow this page to run the site locally and build it. Run every command from the `.scaffold/docs` directory of the repository.

## Install the dependencies

To install the dependencies, run the following command:

```bash
$ npm ci --ignore-scripts
```

## Start a local server

To start a local development server and open the site in a browser, run the following command:

```bash
$ npm start
```

Most changes appear in the browser without a server restart.

## Build the site

To generate the static site into the `build` directory, run the following command:

```bash
$ npm run build
```

Any static hosting service can serve the `build` directory.

`npm start` and `npm run build` first run `scripts/copy-installer.js`, which manages the git-ignored `static/install.sh` and `static/init.sh`. What it does depends on the build:

| Build | `static/install.sh` and `static/init.sh` | What `/install.sh` serves |
|---|---|---|
| `RELEASE_VERSION` unset, such as a local server or the development site | Copies of the repository-root `install.sh` | The install script of the built commit |
| `RELEASE_VERSION` set, as in the release workflow | Removed | On getscaffold.dev, the `install.sh` attached to the latest GitHub release |

## Build both versions

The site serves 2 major versions, at `/v1` and `/v2`. Every address without a version forwards to the default one. Your checkout supplies the pages of its own major version. To add the other one, run the following commands:

```bash
$ npm run versions
$ npm run build
```

`npm run versions` fetches the pages, images and imported files of the other major version from its latest release. In a test build, a major version without a release comes from its branch. A release build takes pages from tags only, pre-releases included, and leaves out a major version with no tag. The files it writes are git-ignored, and `npm run versions-clean` removes them.

Set the same variables for both commands:

| Variable | Sets | Default |
|---|---|---|
| `DOCS_DEFAULT_MAJOR` | The major version that `/` forwards to | `1` |
| `DOCS_BRANCH` | The branch the checkout belongs to. On a branch off `1.x`, set it to `1.x`. | 2.x |
| `RELEASE_VERSION` | The released version. Its major version replaces `DOCS_BRANCH`. | None |

Before you commit, run `npm test`. It runs the Jest tests and the CSpell spell check. CI runs the same command after it builds the site.
