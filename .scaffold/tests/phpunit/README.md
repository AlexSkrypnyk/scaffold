# PHPUnit tests for Scaffold

This suite tests the Scaffold template itself. Run it after every change to the repository, including the example app. It has 6 test classes:

- `InstallTest` runs `install.sh` in each configuration and compares the result with the fixtures in `fixtures/install`.
- `ComposerScriptsTest` runs the Composer scripts of the root `composer.json`.
- `ReleaseWorkflowTest` checks the release workflows.
- `WorkflowPolicyTest` checks every workflow against the security policy, such as pinned actions and limited permissions.
- `ShellCoverageTest` checks that the coverage exclusion markers in the shell files are ones that kcov recognizes.
- `UpdateAssetsTest` covers the terminal recorder script in `.scaffold/assets`.

The suite needs PHP 8.3 or later with the `pcov` extension, because it runs the root `composer test-coverage` script in a copy of the template.

## Setup

To install the suite's dependencies, run the following commands from the repository root:

```bash
cd .scaffold/tests/phpunit
composer install
```

## Run the tests

To run every test, run the following command in `.scaffold/tests/phpunit`:

```bash
composer test
```

In the same directory, `composer lint` checks the suite's own code with PHP_CodeSniffer, PHPStan and Rector. To update the fixtures after a change, see [Update the fixtures](../../../CONTRIBUTING.md#update-the-fixtures).
