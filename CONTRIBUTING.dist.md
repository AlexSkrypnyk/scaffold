# Contributing

Thank you for considering a contribution to this project. Follow this guide to install the dependencies and run the same linters and tests that CI runs on your pull request. Run the section for each stack your change touches, from the repository root. To release a version, follow [`RELEASING.md`](RELEASING.md).

[//]: # (#;< PHP)
## PHP

Install the dependencies, then run the linters and the tests:

```bash
composer install
composer lint
composer test
```

To fix the PHP_CodeSniffer and Rector issues that the linters report, run `composer lint-fix`. To write a coverage report to `.logs/`, enable the PCOV or Xdebug extension and run `composer test-coverage`. Xdebug also needs `XDEBUG_MODE=coverage`.

[//]: # (#;< PHP_MUTATION)
To check that the tests catch bugs, run `composer test-mutation` with the same extension. It makes small changes to the code in `src` and fails when the tests miss too many of them.

[//]: # (#;> PHP_MUTATION)
[//]: # (#;> PHP)
[//]: # (#;< NODEJS)
## Node.js

Install the dependencies, then run the linters and the tests:

```bash
npm ci
npm run lint
npm run test
```

[//]: # (#;< TYPESCRIPT)
`npm run lint` also checks the types, and `npm run test` compiles the script into `dist/` before it runs the tests. To compile the script alone, run `npm run build`.

[//]: # (#;> TYPESCRIPT)
To fix the ESLint and Prettier issues that the linters report, run `npm run lint-fix`. To write a coverage report to `.logs/`, run `npm run test-coverage`.

[//]: # (#;> NODEJS)
[//]: # (#;< SHELL)
## Shell

The linters need [ShellCheck](https://www.shellcheck.net/) and [shfmt](https://github.com/mvdan/sh) on your `PATH`. Install the BATS test dependencies, then run the linters and the tests:

```bash
npm ci --prefix tests/bats
shellcheck shell-command.sh tests/bats/*.bash tests/bats/*.bats
shfmt -i 2 -ci -s -d shell-command.sh tests/bats/*.bash tests/bats/*.bats
./tests/bats/node_modules/.bin/bats tests/bats
```

To apply the formatting that shfmt reports, run the shfmt command with `-w` in place of `-d`.

[//]: # (#;> SHELL)
[//]: # (#;< DOCKER)
## Docker

Lint the `Dockerfile`, build the image and run a container from it:

```bash
docker run --rm -i hadolint/hadolint:v2.15.1@sha256:32dac94127fd60b7b7e3fbfc65e1383b9b5e25c9bfd7b8536de7a539fe68a12d < Dockerfile
docker build -t yournamespace/yourdockerimage .
docker run --rm yournamespace/yourdockerimage
```

The container prints `yourproject is running`.

[//]: # (#;> DOCKER)
[//]: # (#;< DOCS)
## Documentation site

Install the documentation site's dependencies, build the site, then run its Jest tests and spell check:

```bash
npm --prefix docs ci --ignore-scripts
npm --prefix docs run build
npm --prefix docs test
```

[`docs/README.md`](docs/README.md) shows how to preview the site locally.

[//]: # (#;> DOCS)
## Submit a change

Follow these rules for every pull request:

- Open the pull request against `main`.
- Add tests with every feature and every bug fix. A test for a bug fix fails without the fix.
- Make every check on the pull request pass. The `main` branch ruleset blocks the merge until they do.

The checks come from these workflows:

[//]: # (#;< PHP)
- `Test PHP`
[//]: # (#;> PHP)
[//]: # (#;< NODEJS)
- `Test Node.js`
[//]: # (#;> NODEJS)
[//]: # (#;< SHELL)
- `Test shell`
[//]: # (#;> SHELL)
[//]: # (#;< DOCKER)
- `Test Docker`
[//]: # (#;> DOCKER)
[//]: # (#;< DOCS)
- `Test Docs`
[//]: # (#;> DOCS)
[//]: # (#;< AUDIT)
- `Audit`, which scans the code with CodeQL
[//]: # (#;> AUDIT)

To report a security issue, follow [`SECURITY.md`](SECURITY.md) instead of opening a pull request.

## Maintain the project

Only the project's maintainers need the steps in this section.

### Update from the template

To merge the changes of the latest Scaffold release into this project, run the following command in the project's root directory, on a new branch with no uncommitted changes:

```bash
curl -fsSL https://getscaffold.dev/install.sh | bash -s -- update --from=VERSION
```

Replace `VERSION` with the Scaffold version that the project was created with or last updated to. The command never commits. It marks a clash with a local edit with git conflict markers, and its summary lists the files to compare by hand. [Update a project](https://getscaffold.dev/update) describes the steps after it.

[//]: # (#;< AI)
Or ask your AI agent to "update scaffold". The agent follows the instructions in [`AGENTS.md`](AGENTS.md).

[//]: # (#;> AI)
### Configure the GitHub repository

To apply the Scaffold repository settings, labels, security settings and rulesets to this project's GitHub repository, run the following command in the project's root directory:

```bash
curl -fsSL https://getscaffold.dev/install.sh | bash -s -- github
```

The command needs [GitHub CLI](https://cli.github.com) and a GitHub token in `SCAFFOLD_GITHUB_TOKEN`. The [GitHub repository setup](https://getscaffold.dev/github) page lists the permissions the token needs.

After the repository is configured, follow [Harden your project](https://getscaffold.dev/harden) for the security steps that only the project's owner can take, such as earning the OpenSSF Best Practices badge.
