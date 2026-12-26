# Contributing

Contributions to Scaffold are welcome. Follow this guide to run the checks that cover your change and open a pull request. To release a version, follow [`RELEASING.md`](RELEASING.md).

Scaffold is a multi-stack project template. The `.scaffold/` directory holds the template's own infrastructure, and [`install.sh`](install.sh) removes it from generated projects. Before you change template files, read the maintenance guide in [`.scaffold/CLAUDE.md`](.scaffold/CLAUDE.md). It documents the template architecture, the `install.sh` token system and the test and fixture workflow.

## Before you begin

Make sure you have the following:

- PHP 8.3 or later with the `pcov` extension
- Composer 2.11.0 or later
- Node.js and npm at the versions that the `engines` field of [`package.json`](package.json) sets
- Optional: [zizmor](https://docs.zizmor.sh), which audits the workflows of a generated project. Without it, the template suite skips that test.

## Local development

Scaffold has 2 test suites. The root suite tests the example app: the code at the repository root that `install.sh` turns into a generated project. The template suite runs `install.sh` and compares its output with fixtures of the generated example app. The root suite can pass while the template is broken, so run both suites for every change.

1. From the repository root, lint and test the example app:

   ```bash
   composer install
   composer lint
   composer test
   ```

   The example app also holds NodeJS and shell code. [`CONTRIBUTING.dist.md`](CONTRIBUTING.dist.md) lists the lint and test commands for every stack.

2. From the repository root, lint and test the template:

   ```bash
   cd .scaffold/tests/phpunit
   composer install
   composer lint
   composer test
   ```

Some changes need 1 more suite:

- For a change to `install.sh`, `.scaffold/installer/verify-release.sh` or `.scaffold/actions`, run the BATS unit tests from the repository root:

  ```bash
  npm --prefix=.scaffold/tests/bats ci
  ./.scaffold/tests/bats/node_modules/.bin/bats .scaffold/tests/bats
  ```

- For a change to the getscaffold.dev pages in `.scaffold/docs`, follow [`.scaffold/docs/README.md`](.scaffold/docs/README.md) to build the site and run its tests.

### Update the fixtures

The fixtures live in `.scaffold/tests/phpunit/fixtures/install`. When a change alters the `install.sh` output, the template suite fails with `Differences between directories`. To update the fixtures:

1. Review the differences, and confirm that each one comes from your change.
2. Unstage any other work. `composer update-snapshots` commits everything staged, together with the regenerated fixtures.
3. From the repository root, regenerate the fixtures:

   ```bash
   cd .scaffold/tests/phpunit
   composer update-snapshots -- --timeout=180
   ```

4. In `.scaffold/tests/phpunit`, run `composer test` again. Confirm that every test passes.

## Submit a change

Every change reaches `main` through a pull request. The pull request merges after its required checks pass and its branch is up to date with `main`.

1. Fork the repository, or create a branch if you have write access.
2. Make your change. Add or update tests for every new feature and every bug fix, in the suite that covers the code you changed.
3. Run the lint and test commands of both suites in [Local development](#local-development), and of any other suite your change touches. Confirm that each command exits with code `0`.
4. Open a pull request against `main`, and fill in the pull request template.
5. Confirm that the required checks pass.

<details>
<summary>Checks that the <code>main</code> ruleset requires</summary>

In each check name, `VERSION` stands for every version listed in its row.

| Area | Checks |
|---|---|
| PHP | `PHP VERSION, Deps lowest, ubuntu-latest` and `PHP VERSION, Deps normal, ubuntu-latest` for PHP 8.3, 8.4, 8.5 and 8.6, plus `PHP 8.4, Deps normal, windows-latest` |
| PHAR | `Build PHAR` |
| Shell | `Shell, ubuntu-latest`, `Shell, ubuntu-24.04`, `Shell, macos-latest` and `Shell, windows-latest` |
| Node.js | `Node.js VERSION, ubuntu-latest` for Node.js 22, 24 and 26, plus `Node.js 24, windows-latest` |
| Docker | `Docker` |
| Documentation | `Test documentation` and `Test Scaffold documentation` |
| Workflows | `Test Actions` |
| Template | `Test Scaffold` |
| Security | `Security`, `CodeQL`, `Semgrep OSS` and `zizmor` |
| Coverage | `codecov/patch` and `codecov/project` |

</details>
