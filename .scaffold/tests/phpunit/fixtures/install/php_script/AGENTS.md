@@ -13,25 +13,38 @@
 ## PHP Application Architecture
 
 
-### Symfony Console Application
+### Standalone Single-File Script
 
-Multi-command CLI application structure:
+Single-file CLI script structure:
 
-- **Location:** `src/Command/` directory
-- **Entry point:** `bin/force-crystal`
-- **Use for:** Complex applications with multiple commands, shared logic, OOP
-  architecture
+- **Location:** `force-crystal` file (or custom name)
+- **Dependencies:** None - self-contained
+- **Use for:** Simple utilities, deployment scripts, one-off tasks
 
-### Adding New Commands
+### Environment Variables
 
-To add a Symfony Console command:
+- `SCRIPT_QUIET=1` - Suppress output (useful in tests)
+- `SCRIPT_RUN_SKIP=1` - Skip execution (useful when requiring file)
 
-1. Create class in `src/Command/YourCommand.php` extending
-   `Symfony\Component\Console\Command\Command`
-2. Register in `bin/force-crystal`: `$application->add(new YourCommand());`
-3. Add functional test in `tests/phpunit/Functional/YourCommandTest.php`
+### Testing Standalone Scripts
 
+The script uses a testable pattern:
 
+- Business logic in `main()` function
+- Output through `verbose()` with internal buffer
+- Set `SCRIPT_QUIET=1` in tests, then assert on `verbose()` return value
+
+Example test:
+
+```php
+putenv('SCRIPT_QUIET=1');
+putenv('SCRIPT_RUN_SKIP=1');
+require 'force-crystal';
+$output = main(['force-crystal', 'arg1'], 2);
+$this->assertStringContainsString('expected', implode("\n", $output));
+```
+
+
 ### Namespace Structure
 
 - Source code: `YodasHut\App\`
@@ -74,77 +87,10 @@
 ```
 
 
-## NodeJS Application Architecture
-
-### Standalone Single-File Script
-
-Single-file CLI script structure:
-
-- **Location:** `nodejs-script` file (or custom name)
-- **Dependencies:** None - self-contained
-- **Use for:** Simple utilities, deployment scripts, one-off tasks
-
-### Environment Variables
-
-- `SCRIPT_QUIET=1` - Suppress output (useful in tests)
-- `SCRIPT_RUN_SKIP=1` - Skip execution (useful when requiring file)
-
-### Testing Standalone Scripts
-
-The script uses a testable pattern:
-
-- Business logic in `main()` function
-- Output through `verbose()` with internal buffer
-- Set `SCRIPT_QUIET=1` in tests, then assert on `verbose()` return value
-
-Example test:
-
-```js
-const assert = require('node:assert');
-
-process.env.SCRIPT_QUIET = '1';
-process.env.SCRIPT_RUN_SKIP = '1';
-const { main, verbose } = require('./nodejs-script');
-main(['nodejs-script', 'arg1'], 2);
-assert.ok(verbose('').some((line) => line.includes('expected')));
-```
-
-### Commands
-
-```bash
-# Run all linters (ESLint, Prettier)
-npm run lint
-
-# Auto-fix code style issues
-npm run lint-fix
-
-# Run all tests
-npm run test
-
-# Run tests with coverage (reports in .logs/)
-npm run test-coverage
-```
-
-
-```bash
-# Shell script tests
-./tests/bats/node_modules/bats/bin/bats tests/bats/
-```
-
-
 ### Building
 
 
 ```bash
-# Build PHAR executable into dist/ (installs Box first)
-composer build
-```
-
-Box compiles the same `bin/` launcher that Composer links into `vendor/bin`.
-The `dist/` directory is git-ignored; the PHAR ships only as a release asset.
-
-
-```bash
 # Clean and reinstall dependencies
 composer reset # removes installed dependencies and composer.lock
 composer install
@@ -193,15 +139,6 @@
 - Data providers: `#[DataProvider('providerMethodName')]`
 
 
-### Shell Script Testing with BATS
-
-Shell script tests use BATS:
-
-- Tests in `tests/bats/` with `.bats` extension
-- Helper functions in `tests/bats/_helper.bash`
-- Coverage exclusions: `# LCOV_EXCL_START` / `# LCOV_EXCL_STOP`
-
-
 ## CI/CD
 
 `test-php.yml` runs the tests on PHP 8.3, 8.4, 8.5 and 8.6, with `normal` and
@@ -212,15 +149,6 @@
 
 - `.github/workflows/test-php.yml` - PHP testing
 - `.github/workflows/release-php.yml` - Runs on a pushed version tag: checks it, then attaches the asset, its checksum and its provenance attestation to the draft release before the release is published
-  - Builds the PHAR to attach
-
-
-- `.github/workflows/test-shell.yml` - Shell script testing
-- `.github/workflows/release-shell.yml` - Runs on a pushed version tag: checks it, then attaches the script, its checksum and its provenance attestation to the draft release before the release is published
-
-
-- `.github/workflows/test-nodejs.yml` - NodeJS testing
-- `.github/workflows/release-nodejs.yml` - Runs on the tag that `npm version` creates: checks it matches `package.json`, publishes to npm with provenance, then attaches the script, its checksum and its provenance attestation to the release and publishes it
 
 ## Releasing
 
