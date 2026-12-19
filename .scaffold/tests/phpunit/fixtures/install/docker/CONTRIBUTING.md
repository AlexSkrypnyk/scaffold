@@ -2,43 +2,18 @@
 
 Thank you for considering a contribution to this project. Follow this guide to install the dependencies and run the same linters and tests that CI runs on your pull request. Run the section for each stack your change touches, from the repository root. To release a version, follow [`RELEASING.md`](RELEASING.md).
 
-## PHP
+## Docker
 
-Install the dependencies, then run the linters and the tests:
+Lint the `Dockerfile`, build the image and run a container from it:
 
 ```bash
-composer install
-composer lint
-composer test
+docker run --rm -i hadolint/hadolint:__VERSION__@__HASH__ < Dockerfile
+docker build -t ghcr.io/yodashut/force-crystal .
+docker run --rm ghcr.io/yodashut/force-crystal
 ```
 
-To fix the PHP_CodeSniffer and Rector issues that the linters report, run `composer lint-fix`. To write a coverage report to `.logs/`, enable the PCOV or Xdebug extension and run `composer test-coverage`. Xdebug also needs `XDEBUG_MODE=coverage`.
+The container prints `force-crystal is running`.
 
-## Node.js
-
-Install the dependencies, then run the linters and the tests:
-
-```bash
-npm ci
-npm run lint
-npm run test
-```
-
-To fix the ESLint and Prettier issues that the linters report, run `npm run lint-fix`. To write a coverage report to `.logs/`, run `npm run test-coverage`.
-
-## Shell
-
-The linters need [ShellCheck](https://www.shellcheck.net/) and [shfmt](https://github.com/mvdan/sh) on your `PATH`. Install the BATS test dependencies, then run the linters and the tests:
-
-```bash
-npm ci --prefix tests/bats
-shellcheck force-crystal.sh tests/bats/*.bash tests/bats/*.bats
-shfmt -i 2 -ci -s -d force-crystal.sh tests/bats/*.bash tests/bats/*.bats
-./tests/bats/node_modules/.bin/bats tests/bats
-```
-
-To apply the formatting that shfmt reports, run the shfmt command with `-w` in place of `-d`.
-
 ## Documentation site
 
 Install the documentation site's dependencies, build the site, then run its Jest tests and spell check:
@@ -61,9 +36,7 @@
 
 The checks come from these workflows:
 
-- `Test PHP`
-- `Test Node.js`
-- `Test shell`
+- `Test Docker`
 - `Test Docs`
 - `Audit`, which scans the code with CodeQL
 
