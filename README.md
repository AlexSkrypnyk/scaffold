<p align="center">
  <a href="" rel="noopener">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".scaffold/docs/static/img/logo-dark.svg">
    <img src=".scaffold/docs/static/img/logo.svg" alt="Scaffold logo" height=100px/>
  </picture></a>
</p>

<h1 align="center">Generic project scaffold template</h1>

<div align="center">

[![GitHub Issues](https://img.shields.io/github/issues/AlexSkrypnyk/scaffold.svg)](https://github.com/AlexSkrypnyk/scaffold/issues)
[![GitHub Pull Requests](https://img.shields.io/github/issues-pr/AlexSkrypnyk/scaffold.svg)](https://github.com/AlexSkrypnyk/scaffold/pulls)
[![Test Scaffold](https://github.com/AlexSkrypnyk/scaffold/actions/workflows/scaffold-test.yml/badge.svg)](https://github.com/AlexSkrypnyk/scaffold/actions/workflows/scaffold-test.yml)
[![codecov](https://codecov.io/gh/AlexSkrypnyk/scaffold/graph/badge.svg?token=7WEB1IXBYT)](https://codecov.io/gh/AlexSkrypnyk/scaffold)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/AlexSkrypnyk/scaffold/badge)](https://scorecard.dev/viewer/?uri=github.com/AlexSkrypnyk/scaffold)
[![OpenSSF Best Practices](https://www.bestpractices.dev/projects/16713/badge)](https://www.bestpractices.dev/projects/16713)
![LICENSE](https://img.shields.io/github/license/AlexSkrypnyk/scaffold?label=License)
![Release (latest by date)](https://img.shields.io/github/v/release/AlexSkrypnyk/scaffold?label=Release)
![Renovate](https://img.shields.io/badge/renovate-enabled-green?logo=renovatebot&label=Renovate)

</div>

<div align="center">

📘 [Documentation](https://getscaffold.dev) | 🚧 [Unreleased documentation](https://scaffold-docs.netlify.app)

</div>

Scaffold is a project template for Shell, PHP, NodeJS and Docker projects. The template ships working example code with tests, linters and GitHub Actions workflows. You run `install.sh` to name your project and keep only the stacks and features you pick.

## Features

The template holds every feature, and `install.sh` removes the ones you don't select:

- **Shell**
  - [Single-file script](shell-command.sh) with [BATS tests](tests/bats) and coverage
  - CI workflows to [lint and test](.github/workflows/test-shell.yml) with coverage and to [publish](.github/workflows/release-shell.yml) a release
- **PHP**
  - [`composer.json`](composer.json)
  - [Symfony Console command app](bin/php-command) with [functional tests](tests/phpunit/Functional) and coverage
  - [Single-file script](php-script) with [unit](tests/phpunit/Unit) and [functional](tests/phpunit/Functional) tests and coverage
  - Class library with the PHP tooling and no entry point, for packages that ship only classes
  - Code quality configuration for [PHP_CodeSniffer](phpcs.xml), [PHPStan](phpstan.neon) and [Rector](rector.php)
  - Mutation testing with [Infection](infection.json5), off by default
  - CI workflows to [lint and test](.github/workflows/test-php.yml) and to [publish](.github/workflows/release-php.yml) a release, packaging the command app as a [PHAR](box.json)
- **NodeJS**
  - [`package.json`](package.json)
  - [Single-file script](nodejs-script) with [tests](tests/nodejs) and coverage, in JavaScript or TypeScript
  - CI workflows to [lint and test](.github/workflows/test-nodejs.yml) and to [publish](.github/workflows/release-nodejs.yml) a release to npm and GitHub
- **Docker**, off by default
  - [`Dockerfile`](Dockerfile) for a minimal Alpine-based image, with an [`entrypoint.sh`](entrypoint.sh)
  - CI workflow to [lint and test](.github/workflows/test-docker.yml) the image with Hadolint and a Buildx build
  - CI workflow to [publish](.github/workflows/release-docker.yml) multi-arch images (`linux/amd64`, `linux/arm64`) to GitHub Container Registry (the default) or Docker Hub
- **CI**
  - [Release drafter](.github/workflows/draft-release-notes.yml)
  - Release workflows that attach the [Shell script](.github/workflows/release-shell.yml), the [PHAR or PHP script](.github/workflows/release-php.yml) and the [Node.js script](.github/workflows/release-nodejs.yml) to each GitHub release
  - [PR auto-assign](.github/workflows/assign-author.yml)
  - [GitHub Actions linting](.github/workflows/test-actions.yml) with yamllint, actionlint and zizmor, off by default
  - [Security audit](.github/workflows/audit.yml) with OpenSSF Scorecard, CodeQL and, for PHP, Semgrep
- **Documentation**
  - [README with badges](README.dist.md), a [contributing guide](CONTRIBUTING.dist.md), a [release guide](RELEASING.dist.md), a [security policy](SECURITY.dist.md) and a [generated logo](logo.svg) with a [dark mode version](logo-dark.svg)
  - A [documentation site](docs) built with [Docusaurus](https://docusaurus.io/), with [`llms.txt` and `llms-full.txt`](https://llmstxt.org/) files for AI agents that every build generates
  - Spell check with [CSpell](https://cspell.org/)
  - An [`AsciinemaPlayer`](docs/src/components/AsciinemaPlayer) docs component, and the [terminal recorder](.scaffold/assets/update-assets.php) that renders Scaffold's `install.sh` walkthrough as an animated SVG
- **Utility files**
  - [`.editorconfig`](.editorconfig), [`.gitignore`](.gitignore), [`.gitattributes`](.gitattributes)
  - [Renovate bot configuration](renovate.json)
  - [Pull request template](.github/PULL_REQUEST_TEMPLATE.md)
  - [Funding](.github/FUNDING.yml)
  - [Code owners](.github/CODEOWNERS), which ask the owner to review every change to `.github`
  - [`install.sh`](install.sh), which applies the features you choose
- **AI agents**
  - [`AGENTS.md`](AGENTS.md) and [`CLAUDE.md`](CLAUDE.md) guidance for AI coding agents
  - An [`update-consumer-scaffold`](.scaffold/skills/update-consumer-scaffold/SKILL.md) skill that updates a generated project to the latest Scaffold release

## Create a project

`install.sh` replaces the `yournamespace`, `yourproject` and `Your Name` strings with your own values. It then keeps the features you choose and removes the rest.

To create a project, run the following command in a new **empty directory**. It runs the install script of the latest published Scaffold release, which downloads that release into the directory and then prompts you for the details:

```bash
curl -fsSL https://getscaffold.dev/install.sh | bash
```

Answer the prompts, and confirm that the script ends with `Initialization complete.`

![An interactive install.sh run, from the first prompt to the summary](.scaffold/assets/install.svg)

<details>
<summary>Verify the install script before you run it</summary>

`install.sh` runs on your machine with your permissions. It reads its options, your answers to the prompts and 3 environment variables, `SCAFFOLD_ARCHIVE_URL`, `SCAFFOLD_GITHUB_TOKEN` and `SCRIPT_DEBUG`:

- Outside a template checkout, the script needs an empty directory and stops when the directory holds any file or directory, hidden ones included. In that empty directory, it downloads the Scaffold archive over HTTPS from github.com and extracts it there. `SCAFFOLD_ARCHIVE_URL` replaces that download URL.
- After extracting, it runs the `install.sh` from the archive.
- In the project directory, it rewrites the template files and removes the features you leave out.
- The GitHub step calls the GitHub API with the token in `SCAFFOLD_GITHUB_TOKEN` only, so it ignores the account `gh` is logged in to.
- `SCRIPT_DEBUG=1` prints each command the script runs, except those that handle the token.

getscaffold.dev/install.sh serves the `install.sh` attached to the latest published release. Each release signs the checksum of that file with GPG and records a GitHub build attestation for it. Both checks cover only the install script you download. That script then runs the `install.sh` from the archive, which no check covers.

To verify the install script and run it:

1. Download the install script of the latest published release:

   ```bash
   curl -fsSLO https://getscaffold.dev/install.sh
   ```

2. Verify the install script with [GitHub CLI](https://cli.github.com) 2.102.0 or later:

   ```bash
   TAG="$(gh release view --repo AlexSkrypnyk/scaffold --json tagName --jq .tagName)"
   gh attestation verify install.sh --repo AlexSkrypnyk/scaffold --signer-workflow AlexSkrypnyk/scaffold/.github/workflows/scaffold-release-installer.yml --source-ref "refs/tags/${TAG}"
   ```

   The check passes only for a file that the release workflow built from the latest release's tag.

   Or verify it with GPG:

   ```bash
   BASE=https://github.com/AlexSkrypnyk/scaffold/releases/latest/download
   KEY=86F077A2E80667D7CF4A3320EDEAF2FCD434756C

   curl -fsSLO $BASE/SHA256SUMS
   curl -fsSLO $BASE/SHA256SUMS.asc

   curl -fsSL https://keys.openpgp.org/vks/v1/by-fingerprint/$KEY | gpg --dearmor > release-key.gpg
   gpgv --keyring ./release-key.gpg SHA256SUMS.asc SHA256SUMS
   sha256sum -c SHA256SUMS    # macOS: shasum -a 256 -c SHA256SUMS
   ```

   `gpgv` trusts only the key in `release-key.gpg`, so a signature by any other key fails. Confirm that it reports a good signature from `alex+scaffold@drevops.com`, made with the key `86F077A2E80667D7CF4A3320EDEAF2FCD434756C`.

3. In the directory that holds `install.sh`, create an empty project directory and run the verified install script from it:

   ```bash
   mkdir my-project
   cd my-project
   bash ../install.sh
   ```

[Verify the install script](https://getscaffold.dev/#verify-the-install-script) explains what each check proves. To report a vulnerability, follow the [security policy](SECURITY.md).

</details>

<details>
<summary>Run without prompts</summary>

Pass options to `install.sh` to skip the prompts, for example in automation or from an AI agent. Any option switches the script to non-interactive mode. The `--author` and `--license` options are always required. The `--namespace` and `--name` options are required unless the GitHub repository supplies them: the namespace comes from `--github-owner` and the name from `--github-repo`, and a GitHub `origin` remote supplies both. The license is `GPL-3.0-or-later`, `MIT`, `Apache-2.0`, `BSD-3-Clause` or `proprietary`. Every other choice uses its default:

```bash
curl -fsSL https://getscaffold.dev/install.sh | \
  bash -s -- --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=MIT
```

To pin a tag, branch or commit in place of the latest release, add `--ref` after `bash -s --`, for example `--ref=1.2.3`. To list every option, run `curl -fsSL https://getscaffold.dev/install.sh | bash -s -- --help`.

</details>

<details>
<summary>Start from a GitHub template</summary>

To create a project from a GitHub repository:

1. On GitHub, click **Use this template > Create a new repository**.
2. Clone your new repository.
3. In the repository root, run [`./install.sh`](install.sh) and answer the prompts. The same options work here, such as `./install.sh --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=MIT`.

</details>

<details>
<summary>Try unreleased changes</summary>

The [unreleased documentation](https://scaffold-docs.netlify.app) serves the `install.sh` of the `main` branch, and that install script downloads `main`. To create a project from unreleased changes, run the following command in a new empty directory:

```bash
curl -fsSL https://scaffold-docs.netlify.app/install.sh | bash
```

The unreleased install script has no attestation and no signature.

</details>

<details>
<summary>Set up the GitHub repository</summary>

With [GitHub CLI](https://cli.github.com) installed and a token in `SCAFFOLD_GITHUB_TOKEN`, the last prompt sets up the project's GitHub repository. In an empty directory it offers to create the repository, push the project and protect its default branch with the checks of the first CI run:

![An interactive install.sh run that creates the GitHub repository](.scaffold/assets/install-github.svg)

In a clone, the same prompt applies the settings, labels, security settings, immutable releases and ruleset to the existing repository. Both can also create a GitHub project for the repository. To set up the repository of an existing project later, run `curl -fsSL https://getscaffold.dev/install.sh | bash -s -- github` in the project's root directory:

![An interactive install.sh github run that configures an existing repository](.scaffold/assets/github.svg)

The [GitHub repository setup](https://getscaffold.dev/github) page lists the token permissions and every option.

</details>

## Update a generated project

To merge the changes of the latest Scaffold release into a generated project, create a branch with no uncommitted changes. Then run the following command in the project's root directory:

```bash
curl -fsSL https://getscaffold.dev/install.sh | bash -s -- update --from=VERSION
```

Replace `VERSION` with the Scaffold version that the project was created with or last updated to, such as `1.10.0`. For a project created from the `main` branch, use the last release before that date. [Find your project's version](https://getscaffold.dev/update#find-your-projects-version) describes where to look. The command keeps your own code and edits, and never commits. It marks a clash with git conflict markers, and its summary lists the files to compare by hand. To list the changes first, add `--dry-run`.

Or ask your AI agent to "update scaffold". The agent follows the [`update-consumer-scaffold`](.scaffold/skills/update-consumer-scaffold/SKILL.md) skill, which runs the command, resolves the conflicts and opens a pull request. [Update a project](https://getscaffold.dev/update) covers both ways.

## Contributing

To report a bug or request a feature, open an [issue](https://github.com/AlexSkrypnyk/scaffold/issues). To submit a change, follow the [contributing guide](CONTRIBUTING.md). To report a vulnerability, follow the [security policy](SECURITY.md). Maintainers release Scaffold with the [release guide](RELEASING.md).
