# AGENTS.md

This file provides guidance to AI agents when working with
code in this repository.

[//]: # (#;< META)

> **🚀 PROJECT MODE**: This guide helps with **developing custom projects**
> created from the Scaffold template.
>
> For **maintaining the Scaffold template itself**, see the maintenance guide:
`.scaffold/CLAUDE.md`

[//]: # (#;> META)

## Project Overview

This project was created from the Scaffold template. It holds Shell, PHP or
NodeJS code with tests, code quality tools and CI/CD workflows.

[//]: # (#;< PHP)

## PHP Application Architecture

[//]: # (#;< PHP_COMMAND)

### Symfony Console Application

Multi-command CLI application structure:

- **Location:** `src/Command/` directory
- **Entry point:** `bin/php-command`
- **Use for:** Complex applications with multiple commands, shared logic, OOP
  architecture

### Adding New Commands

To add a Symfony Console command:

1. Create class in `src/Command/YourCommand.php` extending
   `Symfony\Component\Console\Command\Command`
2. Register in `bin/php-command`: `$application->add(new YourCommand());`
3. Add functional test in `tests/phpunit/Functional/YourCommandTest.php`

[//]: # (#;> PHP_COMMAND)
[//]: # (#;< PHP_SCRIPT)

### Standalone Single-File Script

Single-file CLI script structure:

- **Location:** `php-script` file (or custom name)
- **Dependencies:** None - self-contained
- **Use for:** Simple utilities, deployment scripts, one-off tasks

### Environment Variables

- `SCRIPT_QUIET=1` - Suppress output (useful in tests)
- `SCRIPT_RUN_SKIP=1` - Skip execution (useful when requiring file)

### Testing Standalone Scripts

The script uses a testable pattern:

- Business logic in `main()` function
- Output through `verbose()` with internal buffer
- Set `SCRIPT_QUIET=1` in tests, then assert on `verbose()` return value

Example test:

```php
putenv('SCRIPT_QUIET=1');
putenv('SCRIPT_RUN_SKIP=1');
require 'php-script';
main(['php-script', 'arg1'], 2);
$this->assertStringContainsString('expected', implode("\n", verbose('')));
```

[//]: # (#;> PHP_SCRIPT)
[//]: # (#;< PHP_LIBRARY)

### Class Library

This project ships classes only - there is no CLI entry point:

- **Location:** `src/` directory, autoloaded PSR-4
- **Consumed by:** other projects, through `composer require`
- **Use for:** packages such as test contexts, extensions, plugins and
  interface implementations

Add classes under `src/` and cover each one with a test in
`tests/phpunit/Unit/`. The shipped `Example` class and its unit test are a
placeholder pair to replace with the library's own code; keep at least one
class, as the linters report an error when the project holds no PHP file.

[//]: # (#;> PHP_LIBRARY)

### Namespace Structure

- Source code: `YourNamespace\YourProject\`
- Tests: `YourNamespace\YourProject\Tests\`
- Autoloading: PSR-4 through Composer

## Commands

### Code Quality

```bash
# Run all linters (PHPCS, PHPStan, Rector)
composer lint

# Auto-fix code style issues
composer lint-fix

# Individual tools
./vendor/bin/phpcs # Check coding standards
./vendor/bin/phpcbf # Fix coding standards
./vendor/bin/phpstan # Static analysis (level 9)
./vendor/bin/rector --dry-run # Check Rector suggestions
```

### Testing

```bash
# Run all PHPUnit tests (fast, no coverage)
composer test

# Run with coverage reports
composer test-coverage
# Coverage reports: .logs/.coverage-html/index.html, .logs/cobertura.xml

# Run specific test file
./vendor/bin/phpunit tests/phpunit/Functional/RollDiceCommandTest.php

# Run specific test method
./vendor/bin/phpunit --filter testMethodName
```

[//]: # (#;< PHP_MUTATION)
### Mutation testing

```bash
# Change the code in src/ and check that the tests fail for each change
composer test-mutation
```

[Infection](https://infection.github.io/) makes the changes and reports each one
that no test catches. It needs the PCOV or Xdebug extension; Xdebug also needs
`XDEBUG_MODE=coverage`. The command fails when the score is below `minMsi` in
`infection.json5`. The main job of `test-php.yml` runs it too, and the
`CI_MUTATION_SCORE_THRESHOLD` repository variable overrides the minimum there.
When a change survives, add or tighten a test instead of lowering the minimum.

[//]: # (#;> PHP_MUTATION)
[//]: # (#;> PHP)
[//]: # (#;< NODEJS)

## NodeJS Application Architecture

### Standalone Single-File Script

Single-file CLI script structure:

[//]: # (#;< !TYPESCRIPT)
- **Location:** `nodejs-script` file (or custom name)
[//]: # (#;> !TYPESCRIPT)
[//]: # (#;< TYPESCRIPT)
- **Location:** `nodejs-script.ts` file (or custom name), compiled to
  `dist/nodejs-script.js`
[//]: # (#;> TYPESCRIPT)
- **Modules:** ES modules - use `import` and `export`, not `require()`
- **Dependencies:** None - self-contained
- **Use for:** Simple utilities, deployment scripts, one-off tasks

### Environment Variables

- `SCRIPT_QUIET=1` - Suppress output (useful in tests)
- `SCRIPT_RUN_SKIP=1` - Skip execution (useful when importing file)

### Testing Standalone Scripts

The script uses a testable pattern:

- Business logic in `main()` function
- Output through `verbose()` with internal buffer
- Set `SCRIPT_QUIET=1` in tests, then assert on `verbose()` return value
[//]: # (#;< TYPESCRIPT)
- Tests are JavaScript and import the compiled `dist/nodejs-script.js`, which
  `npm run test` builds first
[//]: # (#;> TYPESCRIPT)

Example test:

```js
import assert from 'node:assert';
import { runMain } from './_helper.js';

const output = await runMain('arg1');
assert.ok(output.some((line) => line.includes('expected')));
```

### Commands

```bash
[//]: # (#;< TYPESCRIPT)
# Compile the script into dist/
npm run build

# Check the types and run all linters (TypeScript, ESLint, Prettier)
[//]: # (#;> TYPESCRIPT)
[//]: # (#;< !TYPESCRIPT)
# Run all linters (ESLint, Prettier)
[//]: # (#;> !TYPESCRIPT)
npm run lint

# Auto-fix code style issues
npm run lint-fix

# Run all tests
npm run test

# Run tests with coverage (reports in .logs/)
npm run test-coverage
```

[//]: # (#;> NODEJS)
[//]: # (#;< SHELL)

```bash
# Shell script tests
./tests/bats/node_modules/bats/bin/bats tests/bats/
```

[//]: # (#;> SHELL)
[//]: # (#;< PHP)

### Building

[//]: # (#;< PHP_PHAR)

```bash
# Build PHAR executable into dist/ (installs Box first)
composer build
```

Box compiles the same `bin/` launcher that Composer links into `vendor/bin`.
The `dist/` directory is git-ignored; the PHAR ships only as a release asset.

[//]: # (#;> PHP_PHAR)

```bash
# Clean and reinstall dependencies
composer reset # removes installed dependencies and composer.lock
composer install
```

## Code Quality Standards

### Three-Layer Quality Stack

1. **PHP_CodeSniffer** - Drupal coding standards + strict types requirement
  - Config: `phpcs.xml`
  - Rules: Drupal standard, DrevOps standard, Generic.PHP.RequireStrictTypes
  - Relaxed rules in test files (long arrays, missing function docs)

2. **PHPStan** - Level 9 static analysis
  - Config: `phpstan.neon`
  - Ignores: Untyped iterables in tests/data providers

3. **Rector** - PHP 8.3 modernization + code quality
  - Config: `rector.php`
  - Sets: PHP 8.3, dead code, code quality, coding style, type declarations
    and PHPUnit

### Coding Conventions

- All PHP files must declare `strict_types=1`
- Use single quotes for strings (double quotes if containing single quote)
- All files must end with a newline character
- Local variables/method arguments: `snake_case`
- Method names/class properties: `camelCase`

## Testing Patterns

### PHPUnit Structure

- `tests/phpunit/Unit/` - Unit tests with mocks, no I/O
- `tests/phpunit/Functional/` - Integration tests, real file system
- `tests/phpunit/Fixtures/` - Test fixtures

### Writing Tests

Tests should use PHPUnit 12 features:

- Coverage attributes: `#[CoversClass(ClassName::class)]`
- Test attributes: `#[Test]` (optional, using `test` prefix is also fine)
- Data providers: `#[DataProvider('providerMethodName')]`

[//]: # (#;> PHP)
[//]: # (#;< SHELL)

### Shell Script Testing with BATS

Shell script tests use BATS:

- Tests in `tests/bats/` with `.bats` extension
- Helper functions in `tests/bats/_helper.bash`
- Coverage exclusions: `# LCOV_EXCL_START` / `# LCOV_EXCL_STOP`

[//]: # (#;> SHELL)
[//]: # (#;< PHP)

## CI/CD

On every event, `test-php.yml` runs 1 main job: PHP 8.6 with `normal`
dependencies on Ubuntu. That job also lints the code and uploads the coverage to
Codecov. PHP 8.3, 8.4 and 8.5 and the `lowest` dependencies run only on a manual
run and on a pull request from a `release/*` branch. To run a matrix entry on
every event, set its `on-push` value to `true`.

Key workflows:

- `.github/workflows/test-php.yml` - PHP testing
[//]: # (#;< PHP_RELEASE)
- `.github/workflows/release-php.yml` - Runs on a pushed version tag: checks it, then attaches the asset, its checksum and its provenance attestation to the draft release before the release is published
[//]: # (#;< PHP_PHAR)
  - Builds the PHAR to attach
[//]: # (#;> PHP_PHAR)
[//]: # (#;> PHP_RELEASE)

[//]: # (#;> PHP)
[//]: # (#;< SHELL)

- `.github/workflows/test-shell.yml` - Shell script testing
- `.github/workflows/release-shell.yml` - Runs on a pushed version tag: checks it, then attaches the script, its checksum and its provenance attestation to the draft release before the release is published

[//]: # (#;> SHELL)
[//]: # (#;< NODEJS)

- `.github/workflows/test-nodejs.yml` - NodeJS testing
- `.github/workflows/release-nodejs.yml` - Runs on the tag that `npm version` creates: checks it matches `package.json`, publishes to npm with provenance, then attaches the script, its checksum and its provenance attestation to the release and publishes it

[//]: # (#;> NODEJS)
## Releasing

`RELEASING.md` describes how to release the project: where a release starts,
what each release workflow publishes and the setup it needs. When asked to
release a version, follow it. Update it in the same change as any release
workflow.

[//]: # (#;< RELEASE_APPROVAL)
Every job that publishes a release uses the `release` environment, which only
version tags can deploy to and a reviewer must approve. Keep it that way in any
new or changed release workflow.

[//]: # (#;> RELEASE_APPROVAL)

[//]: # (#;< AUDIT)

## Security audit

`.github/workflows/audit.yml` runs OpenSSF Scorecard, CodeQL and, on PHP
projects, Semgrep. The results appear under **Security > Code scanning** in the
GitHub repository.

[//]: # (#;> AUDIT)
[//]: # (#;< DOCKER)

## Docker

### Building

```bash
# Build the Docker image
docker build -t yournamespace/yourdockerimage .

# Run the container
docker run --rm yournamespace/yourdockerimage
```

### Linting

```bash
# Lint Dockerfile with hadolint
docker run --rm -i hadolint/hadolint:v2.15.1@sha256:32dac94127fd60b7b7e3fbfc65e1383b9b5e25c9bfd7b8536de7a539fe68a12d < Dockerfile
```

### CI/CD

- `.github/workflows/test-docker.yml` - Build and lint the Docker image, and push a `canary`-tagged image on merge to `main`
- `.github/workflows/release-docker.yml` - Build and push multi-arch image on tag, with provenance, an SBOM and an attestation

[//]: # (#;< REGISTRY_GHCR)
Both workflows push to GitHub Container Registry and sign in with the workflow's `GITHUB_TOKEN`, so they need no secrets.

[//]: # (#;> REGISTRY_GHCR)
[//]: # (#;< REGISTRY_DOCKERHUB)
Both workflows push to Docker Hub, and only jobs of 2 environments may read the Docker Hub credentials. `release-docker.yml` uses `release`, which only version tags can deploy to. The canary push of `test-docker.yml` uses `canary`, which only `main` can deploy to. Store both secrets in both environments, and keep no repository copy:
- `DOCKER_USER` - Docker Hub username
- `DOCKER_PASS` - Docker Hub access token

[//]: # (#;> REGISTRY_DOCKERHUB)
Override the published image name (release and canary) by setting the `DOCKER_IMAGE` repository or organization variable; it defaults to `yournamespace/yourdockerimage`.

[//]: # (#;> DOCKER)

## Documentation

If using the documentation site (Docusaurus):

```bash
cd docs
npm ci --ignore-scripts
npm start # Local dev server
npm run build # Production build
npm run spellcheck # CSpell validation
```

Documentation deploys automatically on releases through GitHub Actions.

Every build writes `docs/build/llms.txt` and `docs/build/llms-full.txt` in the
[llms.txt](https://llmstxt.org/) format, through `docusaurus-plugin-llms`. Its
`docsDir` option in `docs/docusaurus.config.js` must match the docs preset's
`path` and `routeBasePath`.

## Updating from the template

This project was generated from a template and can pull the template's latest
infrastructure (CI workflows, linting and test configuration, Docker and docs)
at any time. The `install.sh update` command does the merge, and the updater
skill covers the steps around it. When you are asked to "update scaffold", fetch
the skill from the template repository into the local `.claude/skills/`
directory, then invoke it:

1. Create the target directory if it doesn't exist:

   ```bash
   mkdir -p .claude/skills/update-consumer-scaffold
   ```

2. Find the tag of the latest template release:

   ```bash
   gh release view --repo AlexSkrypnyk/scaffold --json tagName --jq .tagName
   ```

3. Download the skill of that release, with `TAG` replaced by the tag from
   step 2. A published release can't change, so the skill is the one that
   release shipped:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/AlexSkrypnyk/scaffold/refs/tags/TAG/.scaffold/skills/update-consumer-scaffold/SKILL.md -o .claude/skills/update-consumer-scaffold/SKILL.md
   ```

4. Invoke the `update-consumer-scaffold` skill and follow its steps.

The skill directory is fetched on demand and is git-ignored, so it isn't
committed to the project.

`.scaffold.json` holds the template version and the answers this project was
created with. The `update` command reads it, so keep it committed and don't edit
or delete it.

## Configure the GitHub repository

When you are asked to configure the project's GitHub repository (settings,
labels or branch protection), run the following command in the project root:

```bash
curl -fsSL https://getscaffold.dev/install.sh | bash -s -- github
```

It needs GitHub CLI (`gh`) and a token in `SCAFFOLD_GITHUB_TOKEN`; it never
uses the logged-in `gh` account. It leaves the project files untouched. Add
`--dry-run` to print the changes without making them, and run with `--help`
for the section options.
