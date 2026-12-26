# CLAUDE.md - Scaffold template maintenance

This file provides guidance for **maintaining and developing the scaffold
template itself**, not for projects created from it.

> **⚠️ MAINTENANCE MODE**: This file contains guidance for **maintaining the Scaffold template itself**.
>
> For working with **custom projects created from this template**, see the main project guide: `../CLAUDE.md`

## Overview

This scaffold template provides a multi-stack project initialization system. It
contains working examples for Shell, PHP and NodeJS projects that users
customize with `./install.sh`. The `.scaffold/` directory contains template-specific
infrastructure that gets removed after initialization.

## Template architecture

### Initialization system (`install.sh`)

The initialization script performs 3 main operations:

1. **String Replacement** - Converts template placeholders:
  - `yournamespace` → User's namespace
  - `yourproject` → User's project name
  - `YourNamespace\YourProject` → PHP namespace, replaced as 1 unit in its PHP
    form and in its JSON form (`\\`). `php_namespace_default()` joins the
    namespace and the project name, or keeps the namespace alone when both
    match. `--php-namespace` overrides it, which the `update` command uses to
    keep the namespace of an existing project
  - `Your Name` → User's author name
  - `yournamespace/yourdockerimage` → Docker image reference, used only in
    Docker references (Docker workflows, `DOCKER` blocks, Claude `docker`
    rules). It is a separate placeholder because the default image name equals
    the Composer package name, and both appear in the same files. For GHCR,
    `docker_image_ref()` prefixes the name with `ghcr.io/`

2. **Feature Selection** - Enables/disables template features using token system

3. **Cleanup** - Removes `.scaffold/` directory and template-specific files

### Curl bootstrap

When `install.sh` runs without the template present (for example fetched and piped straight from `curl` into an empty directory), it downloads the Scaffold archive into the current directory, extracts it with `tar --strip-components=1` and re-executes the on-disk copy so init proceeds normally. Presence of the `.scaffold/` directory is the sentinel for "template already here". The archive URL is resolved in precedence order: the `SCAFFOLD_ARCHIVE_URL` environment variable, the `--ref=<tag|branch|commit>` option (a version-shaped ref resolves to its tag, never to a branch of the same name), then the commit in `SCAFFOLD_COMMIT` for a release installer (the tag in `SCAFFOLD_VERSION` when no commit is stamped), or the `main` branch for the `dev` installer. The release workflow stamps both values, so the signed installer downloads the tree it was built from. The re-exec reconnects stdin to `/dev/tty` in interactive mode so prompts work despite the pipe, and bootstrapping refuses a non-empty directory. It also refuses an archive that has no `install.sh`, such as a release before 1.5.0, and leaves the directory empty. The curl-bootstrap PHPUnit tests (`testInstallViaCurlBootstrapsIntoEmptyDir`, `testInstallViaCurlBootstrapRefusesNonEmptyDir`) stay off the network by pointing `SCAFFOLD_ARCHIVE_URL` at a local `file://` tarball built from the SUT.

### Saved answers

Every install ends with `write_answers()`, which saves the template version and every answer to `.scaffold.json` in the project. `--answers=FILE` reads the file back: `load_answers()` turns each key into the option of the same name, and `parse_args()` parses those options before the command-line ones, so the command line wins. The file is flat JSON with 1 key per line, because `install.sh` can't rely on `jq`.

- **Adding an `install.sh` option that changes the project means adding a row to `ANSWERS`.** The table drives the writer, the reader and the check for missing answers. Give a yes/no option both its `--x` and `--no-x` forms. An update stops and asks for the answer when the project's file has none.
- Never add a variable that holds a secret. Leave out the GitHub options, because they describe the repository. The owner also reaches links and `CODEOWNERS`, but `origin` supplies it on an update, and a saved one would stop the update of a transferred repository.
- An absent key means that the file predates the option. `require_answers()` then stops the run and asks for the option, because its default could change the project. An empty string means that the answer didn't apply.

`resolve_template_source()` finds the version. `.scaffold/archive.txt` carries git `export-subst` placeholders, set in `.scaffold/.gitattributes`, so every archive GitHub builds names its own tag and commit. A release installer overwrites the file with its stamped version after it downloads the archive. A clone of the template asks git instead. A repository made with **Use this template** has neither, so it records `dev` and no commit.

### Project updates

`install.sh update` merges the template's changes into an existing project. `update_main()` generates the project's version (the base) and the new version (the target) under `.git/scaffold-update-<pid>/`, each with its own installer and the same answers. `update_merge()` then merges every file that differs between them with `git merge-file`. The project's working tree gets only the result.

- **Project-owned files.** `update_is_project_file()` lists the files an update never touches: the example code, its tests, the docs content and `LICENSE`. Add a new example file to it, or an update brings the example back into every project.
- **Lock files.** `update_lock()` takes the template's lock file only when the project didn't change the manifest. Otherwise the summary prints the command that refreshes it.
- **Versions.** Only a release version is read from `.scaffold.json`. GitHub serves the commits of forks under the template's own URL, so a commit in that file could hold any code, and the user has to pass it as `--from`.
- **Projects without `.scaffold.json`.** `detect_answers()` reads the answers from the project's files. It covers the options of 1.x only, so a new option needs no detection.
- **Older installers.** `update_generate()` drops the options that a version's installer doesn't have. Keep the `--name)` and `--name=*)` case patterns of `parse_args()`, because `installer_supports()` looks for them.

`UpdateTest` runs updates of whole projects, 1.x tags included, and `install-update.bats` covers the functions.

#### Migrations

A merge applies every change of a file that the template owns, so those need no migration. Describe any other step in `.scaffold/migrations/<version>.md`, such as a change the project has to make in its own code. An update prints the notes of every version after the project's own, up to the new one.

Notes are text only, and an update never runs code from them. Start the file with a `Steps for Scaffold <version>` line, then write 1 bullet per step. Open each bullet with the projects it applies to, and name the exact command or edit.

### Token system for conditional content

Content blocks can be conditionally included/excluded using special tokens:

```xml
<!-- #;< TOKEN_NAME -->
  Content included when TOKEN_NAME feature is enabled
  <!-- #;> TOKEN_NAME -->

  <!-- #;< !TOKEN_NAME -->
  Content included when TOKEN_NAME feature is DISABLED (negation)
  <!-- #;> !TOKEN_NAME -->
```

**How it works:**

- `install.sh` calls `remove_tokens_with_content()` for disabled features
- Uses `sed` to delete lines between `#;< TOKEN` and `#;> TOKEN` markers
- Removal prefix-matches token names (removing `NODEJS` also removes `NODEJS_LIBRARY` blocks), so blocks of the same token family must be siblings, never nested
- Prefix `!` inverts the condition
- After removal, `remove_special_comments()` cleans up remaining `#;` markers

**Common tokens:**

- `PHP_COMMAND` - Symfony Console application features
- `PHP_SCRIPT` - Standalone script features
- `PHP_LIBRARY` - Class-library features, selected by declining both PHP entry
  points; `!PHP_SCRIPT` marks what the command app and the library share (the
  `src` directory), `!PHP_LIBRARY` what the 2 entry points share
- `PHP_PHAR` - PHAR packaging. `composer.json` can't carry markers, so
  `remove_php_command_build()` also deletes the Box `build` script, the
  `bamarni/composer-bin-plugin` requirement and its `allow-plugins` entry, and
  `vendor-bin` from the `reset` script
- `PHP_MUTATION` - Mutation testing with Infection (`--php-mutation`, off by
  default), for the 2 modes with `src/`. Infection mutates only `.php` files, so
  the script can't use it. `remove_php_mutation()` deletes `infection.json5`,
  its `.gitattributes` line and its 3 entries in `composer.json`. 2 of those are
  the last entry of their section, so it also strips the comma from the entry
  before: update both patterns when an entry is added after `ergebnis/composer-normalize`
  in `allow-plugins` or after `test-coverage` in `scripts`
- `PHP_RELEASE` - Documentation of `release-php.yml`, which exists only to attach
  an asset to a tag. `remove_php_release()` deletes the workflow, its `zizmor.yml`
  suppression entries and these blocks for the 2 modes that release no asset: a
  class library, and a command app built without a PHAR
- `RELEASE_SIGNING` - Documentation of the checksum signing in the PHP, Node.js
  and Shell release workflows, and the tag-push steps of `RELEASING.dist.md`
  that link to it. `!RELEASE_SIGNING` marks what applies only when none of those
  workflows stays, such as the **Publish release** steps of `RELEASING.dist.md`.
  `remove_unused_release_signing()` keeps 1 of the 2, after the Shell selection
  is applied
- `RELEASE_APPROVAL` - Documentation of the approval that every release job
  waits for in the `release` environment, in `RELEASING.dist.md` and
  `AGENTS.md`. `remove_unused_release_approval()` removes it, after the Docker
  selection is applied, from a project with no PHP, Node.js, Shell or Docker
  release workflow
- `TEST_MATRIX` - The pre-release test step of `RELEASING.dist.md`.
  `remove_unused_test_matrix()` removes it from a project with no PHP, Node.js
  or Shell test workflow
- `SHELL` - Shell script features; `!SHELL` marks what applies only without
  Shell, such as the `Release PHP` publish step, and `remove_non_shell()`
  removes it when Shell stays
- `NODEJS` - NodeJS features; `!NODEJS` marks what applies only without NodeJS,
  such as the publish steps of `Release PHP` and `Release Shell` and the
  tag-push steps of `RELEASING.dist.md`
- `NODEJS_LIBRARY` - The commented `/package-lock.json` rule in `.gitignore`,
  uncommented for a NodeJS library (`--nodejs-library`), and the npm install
  step of `test-nodejs.yml` and, with TypeScript, `release-nodejs.yml`. All are
  removed for an application
- `TYPESCRIPT` - What applies only to a Node.js project in TypeScript
  (`--nodejs-typescript`); `!TYPESCRIPT` marks its JavaScript counterpart.
  They aren't named `NODEJS_*`, because removing `NODEJS` would prefix-match
  them. Every block sits inside a `NODEJS` block or a Node.js file, so
  `remove_nodejs()` removes them with it
- `REGISTRY_GHCR` and `REGISTRY_DOCKERHUB` - The registry login steps, the
  `packages: write` permission and the registry notes of the Docker workflows
  and docs. `process_docker_registry()` keeps the family of the selected
  `--docker-registry` (`ghcr` by default). They aren't named `DOCKER_*`,
  because removing `DOCKER` would prefix-match them. Both families stay live
  in the template repository, which publishes through `DOCKER_IMAGE` to
  Docker Hub
- `LICENSE_BADGE` - The license badge of `README.dist.md`, removed by
  `process_license()` for a proprietary project
- `SCHEDULE` - Daily scheduled "is it buildable?" trigger in the test workflows
- `WINDOWS` - The `windows-latest` matrix entries and Windows-only steps in the
  PHP, Node.js and Shell test workflows, removed by `remove_windows()` unless
  `--windows` is passed (off by default)
- `AUDIT` - Documentation of the `audit.yml` security audit workflow, removed
  with the workflow by `remove_audit()`. When neither Node.js nor the docs
  site is selected, `process_audit()` drops `javascript-typescript` from the
  CodeQL `languages` line, because CodeQL fails on a language with no source
  files
- `META` - Content for the template repository only, such as template-only
  workflow conditions. `install.sh` always removes it
- `RELEASEDRAFTER` - Documentation of the draft release that Release Drafter
  keeps, in `RELEASING.dist.md`
- `DOCS` - Documentation-site content outside `docs/`, such as the docs section
  of `CONTRIBUTING.dist.md`, removed by `remove_docs()`
- `AI` - AI agents configuration (`CLAUDE.md`, `AGENTS.md`, `.claude/`)

**Token usage locations:**

- `phpunit.xml` - Conditional coverage sources
- `phpcs.xml` - Conditional file scanning
- `phpstan.neon` - Conditional analysis paths
- `rector.php` - Conditional entry points
- `.github/workflows/` - Conditional CI jobs

### Test matrix

`test-php.yml`, `test-nodejs.yml` and `test-shell.yml` list their jobs as
`entry` objects. A job-level `if` can't read `matrix`, so the `exclude` list
drops every entry with `on-push: false` before the matrix expands. On a manual
run and on a pull request from a `release/*` branch, the `exclude` value is
`'none'`, which matches no entry, so all of them run. `main: true` marks the
entry that also lints and reports coverage. When a new language version becomes
the main job, move both values to its entry and update the job names in
`.scaffold/docs/content/`.

### String conversion functions

`install.sh` normalizes the identity values with `convert_string()`, which
takes 1 of 2 conversion types:

- `namespace` - PascalCase for the PHP namespace
- `package_name` - kebab-case for the package name

`to_lowercase()` and `to_pascalcase()` cover the other conversions.

### Template replacement functions

- `replace_string_content()` - Global find/replace across all files
- `remove_string_content()` - Remove lines starting with token
- `remove_string_content_line()` - Remove lines containing token
- `uncomment_line()` - Activate commented configuration

### Project license

The `--license` option and the **License** prompt take a value from `LICENSES` in
`install.sh`. The option is required in a non-interactive run, so no project gets
a license by accident. `process_license()` writes the license to `LICENSE`,
`composer.json`, both `package.json` files and the project's own entry in both
`package-lock.json` files. A proprietary project gets `UNLICENSED` in the npm
files.

`.scaffold/licenses/` holds 1 text per license, named after its value. GPL-3.0
has none, because the template's own `LICENSE` is that text. `[year]` becomes the
current year, and `process_internal()` replaces `Your Name`. The fixtures hold
`__YEAR__` in place of the year.

To add a license, add its value to `LICENSES`, its text to `.scaffold/licenses/`,
a row to `dataProviderInstallLicense()`, and the value to the `--help` text and
the docs.

### Sweep scope and the `.claude` allowlist

5 helpers sweep the project for a needle and edit whatever they find:
`replace_string_content()`, `remove_string_content()`,
`remove_string_content_line()`, `remove_tokens_with_content()` and
`remove_special_comments()`. All 5 get their file list from `sweep_files()`.
(`uncomment_line()` isn't one of them - it edits the single file named in its
argument.) `sweep_files()` searches the project root recursively, skipping
`.git`, `.idea`, `.claude`, `vendor`, `node_modules` and every `composer.lock`,
then searches the only template-owned `.claude` file, `.claude/settings.json`,
explicitly.

`.claude` needs that split because it is the one directory holding both
template-owned and consumer-owned files. Sweeping the whole
of `.claude` rewrites the consumer's own skills, agents and local settings -
including the fetched copy of the update skill, which then names the consumer's
repository and makes the next update pull the wrong project. Excluding the whole
of `.claude` instead leaves the image placeholder in the `docker` rules of
`.claude/settings.json`.

**Shipping a new file under `.claude` means adding its path to `sweep_files()`.**
`testInstallProcessesShippedClaudeFiles` fails when a shipped `.claude` file keeps a
`#;` marker or an unsubstituted placeholder, and
`testInstallPreservesConsumerClaudeFiles` fails when a consumer-owned `.claude` file
is modified at all.

## PHP template features

### PHP modes

The template carries every PHP pattern at once and `install.sh` keeps the selected
one:

1. **`src/` + `bin/php-command`** - Symfony Console app
  - Multi-command structure
  - OOP architecture
  - Example commands: `RollDiceCommand`, `SayHelloCommand`

2. **`php-script`** - Standalone script
  - Zero dependencies
  - Self-contained bootstrap
  - Testable via `SCRIPT_RUN_SKIP=1`

3. **`src/Example.php`** - Class library
  - Selected by declining both entry points (`--no-php-command
    --no-php-script`, or "n" to both prompts)
  - Ships the tooling with no entry point: `process_php_library()` drops the
    `bin` section from `composer.json`
  - Disables Renovate updates to `require` in the root `composer.json`
    (`disable_renovate_runtime_updates()`), since those constraints are the
    package's public contract and there is no committed lock to refresh
  - Commits no `composer.lock`: `remove_composer_lock()` deletes it,
    uncomments `/composer.lock` in the `PHP_LIBRARY` block of `.gitignore`
    and drops the `config.platform` pin from `composer.json`
  - Keeps 1 placeholder class and its unit test, because PHPCS and PHPStan
    both error out when pointed at a project holding no PHP file
  - The other 2 modes drop that pair in `remove_php_library()`

### Lock files

The template commits the root `composer.lock` and `package-lock.json`, so the
command app, the script and the Node.js script ship with pinned dependencies
and `test-nodejs.yml` installs with `npm ci`.

The **Is it a library** prompt follows **Use NodeJS** (`--nodejs-library`,
off by default). For a Node.js library, `process_nodejs_library()` deletes
`package-lock.json`, uncomments `/package-lock.json` in the `NODEJS_LIBRARY`
block of `.gitignore`, switches the workflows to `npm install`, because
`npm ci` refuses to run without a lock, and disables Renovate updates to the
root `dependencies`. An application drops the blocks in
`remove_nodejs_library()`. The script and its tests are the same in both.

### TypeScript overlay

The **Use TypeScript** prompt follows **Use NodeJS** (`--nodejs-typescript`,
off by default). `.scaffold/nodejs-typescript/` holds the files that differ in
a TypeScript project: the script, `package.json` with its lock file,
`tsconfig.json` and `eslint.config.js`. `process_nodejs_typescript()` copies
them over the root files, deletes `nodejs-script` and points `.c8rc.json` and
`tests/nodejs/_helper.js` at `dist/nodejs-script.js`. The tests stay in
JavaScript and run the compiled script. It runs before
`process_nodejs_library()`, so the 2 options combine.

- Apply every change of the root `nodejs-script`, `package.json` or
  `eslint.config.js` to the overlay too. `NpmScriptsTest` fails when the shared
  parts of the 2 manifests differ.
- Pin `typescript` to an exact version, because a TypeScript library commits no
  lock file and its release runs the compiler. Keep the version inside the range
  that the `peerDependencies` of `typescript-eslint` allow.
- `@types/node` stays on the lowest supported Node.js major.
- Refresh the lock with `npm install --package-lock-only --ignore-scripts` and
  check it with `npm audit --package-lock-only`, both with
  `--prefix .scaffold/nodejs-typescript`. The overlay has no `.npmrc`, so add
  `--min-release-age=3` to the install.

### Library installs and dependency age

`npm install` resolves fresh on every library run, so the `NODEJS_LIBRARY`
step of `test-nodejs.yml` first installs npm at the `engines.npm` floor. The
npm bundled with Node 22 predates 11.10.0 and ignores
`min-release-age`. Renovate raises the floor only after the 3-day
`minimumReleaseAge`, so the installed npm is always outside the cooldown and
needs no version pin of its own. The step runs in the template's own CI too,
which exercises it on every leg.

`install.sh` renames the package and, without a PHAR, drops
`bamarni/composer-bin-plugin`, so the shipped `composer.lock` is stale after
init. `process_composer_lock()` runs last and refreshes it with
`COMPOSER_DISABLE_NETWORK=1 composer update php --no-install`: a partial update
of the `php` platform package keeps every locked version, prunes packages that
are no longer required and writes a fresh content hash offline. When Composer
is missing or the update fails, it deletes the lock and prints a warning, and
CI resolves the dependencies until the developer commits one.
`composer update --lock` isn't used because it needs the network.

`config.platform.php` pins resolution to PHP 8.3, the lowest supported version,
so a lock refreshed on a newer PHP still installs on the 8.3 CI jobs. The
maintenance suite has the same pin, because Renovate otherwise picks the PHP
version from the open-ended `php` constraint.

`renovate.json` enables `lockFileMaintenance` with automerge, so Renovate
regenerates every lock file outside `ignorePaths` weekly. `config:recommended`
ignores every `tests` directory, so `renovate.json` sets its own `ignorePaths`,
which replaces the preset's list. It leaves out `tests` to cover `tests/bats`,
`.scaffold/tests/bats` and `.scaffold/tests/phpunit`, and adds the fixture
directories, whose manifests only `composer update-snapshots` may change. When
`config:recommended` gains an entry, copy it over.

Lock file maintenance has no release
timestamps, so each package manager enforces the 3-day age itself. npm
enforces it through `min-release-age=3` in `.npmrc`, which needs npm 11.10.0,
so the `npm` floor in `engines` stays at 11.10.0 or later. With
`minimumReleaseAgePackageManagerSync`, Renovate skips its own wait for npm lock
file maintenance only while `engines` allows no older npm, so keep that floor.
For a `package-lock.json` with no `.npmrc` beside it, such as the docs site's or
the BATS suites',
Renovate passes the age to npm as `--before`. Composer enforces it through `config.policy.cooldown.period` in the root and
maintenance-suite `composer.json`, so a `packageRules` entry sets
`minimumReleaseAge` to `null` for Composer lock file maintenance, or the branch
would stay pending. The cooldown needs Composer 2.11, hence
`"composer": ">=2.11.0"`, and it also holds back releases younger than 3 days
during a manual `composer update`.

The Renovate app treats an unknown setting as an invalid config and stops
opening pull requests. `minimumReleaseAgePackageManagerSync` needs Renovate
44.236 and the object form of `dependencyDashboard` needs 44.232. Push a
setting that needs a newer Renovate to a `deps/reconfigure` branch before
merging it. The app validates the config there and reports a
`renovate/config-validation` status.

Keep every third-party constraint floor at a release outside the cooldown. A
floor that only a younger release satisfies fails every resolving run, such as
the `Deps lowest` jobs and lock file maintenance, until
the release ages. `composer update` and `composer bump` under the cooldown pick
such floors on their own, so never raise a floor by hand or bypass the
cooldown. `composer install` from a lock file isn't affected.

The root and maintenance-suite `composer.json` exempt `alexskrypnyk/*` from the
cooldown, so the template adopts its maintainer's packages as they ship.
`remove_composer_cooldown_exemption()` drops the exemption from a generated
project, so a floor raised to a fresh `alexskrypnyk/*` release fails that
project's resolving runs until the release is 3 days old.

Only an application keeps the cooldown. A class library commits no lock file,
so every CI run resolves its dependencies and the cooldown would fail it on a
young floor. `remove_composer_cooldown()` drops the whole `cooldown` object
from a library's `composer.json`.

After a dependency change in the root manifests, regenerate the lock files with
`composer update --no-install --no-scripts` and
`npm install --package-lock-only --ignore-scripts`, then run
`npm audit --package-lock-only`. The root `package.json` overrides `glob` and
`minimatch` under `test-exclude`, which `c8` pulls in, because the
`test-exclude` release still pins vulnerable ranges. Drop the override once
`npm audit` passes without it.

The install tests copy the repository into every test sandbox, and `install.sh`
searches every copied file. `UnitTestCase::setUp()` skips `.artifacts/`, so keep
large scratch output there, or each install run slows past the
`update-snapshots` timeout.

`php-script` and `bin/php-command` have no `.php` extension, so `phpcs.xml`,
`phpstan.neon` and `rector.php` list them by name inside `PHP_SCRIPT` and
`PHP_COMMAND` token blocks. Each tool checks a file named explicitly whatever
its extension.

## Testing the template

### Template test types

The repository holds 2 groups of test suites. The template's own suites live in
`.scaffold/tests/` and test `install.sh` and the maintenance scripts:

1. **Template PHPUnit suite** - `.scaffold/tests/phpunit/`
  - `InstallTest` runs `install.sh` and compares the result with the fixtures
  - `UpdateTest` runs `install.sh update` on generated projects. Its 1.x cases
    read the release tags, so fetch the tags first
  - `ComposerScriptsTest`, `NpmScriptsTest`, `ReleaseWorkflowTest`,
    `ShellCoverageTest`, `UpdateAssetsTest` and `WorkflowPolicyTest` cover the
    Composer scripts, the npm scripts of generated projects, the release
    workflows, the coverage exclusion markers in the shell files,
    `update-assets.php` and the workflow policy

2. **Template BATS suite** - `.scaffold/tests/bats/`
  - `install.bats` - the `install.sh` functions
  - `install-update.bats` - the `update` command of `install.sh`
  - `install-github.bats` - the GitHub repository configuration in `install.sh`
  - `verify-release.bats` - `.scaffold/installer/verify-release.sh`
  - `sign-checksums.bats` and `check-release-tag.bats` - the shared actions in
    `.scaffold/actions`
  - Required for any `install.sh` change, as `CONTRIBUTING.md` states

The example app's suites ship to generated projects:

1. **Unit tests** - `tests/phpunit/Unit/`, for the business logic

2. **Functional tests** - `tests/phpunit/Functional/`, for the CLI behavior
   and output

3. **BATS tests** - `tests/bats/`
  - Tests `shell-command.sh` and, with Docker, `entrypoint.sh`
  - Includes TUI testing helpers and a mocking system through `steps_run()`
  - In the template repo, a `META` block in the `Test shell` kcov step excludes
    `install.sh` and `.scaffold/` from the **Shell code coverage** comment

### Rules for template changes

The init/template machinery has its OWN test suite in `.scaffold/tests/phpunit/`,
separate from the repo root, with its own `composer.json`, `phpcs.xml`,
`phpstan.neon`, and `vendor/`.

- **Run the suite that matches your change.** Repo-root `composer lint` /
  `composer test` cover ONLY the example application (`src/`, `tests/`) and pass
  even when the template is broken. A green root lint isn't proof the init suite
  is green - any change to `install.sh`, template files or fixtures must be
  validated from the init suite:

```bash
cd .scaffold/tests/phpunit
composer lint    # phpcs (Drupal standard), phpstan level 9, rector
composer test    # InstallTest snapshot suite
```

- **Coding standard is Drupal.** Comment lines wrap at 80 characters
  (`Drupal.Files.LineLength.TooLong`); code lines have no length limit. Tests may
  omit parameter docblocks, but annotate any `mixed` value (for example, a
  data-provider row) with `@param list<string>` so phpstan level 9 stays clean.

- **Shell scripts must pass `shfmt`.** The `Shell` and `Test Scaffold` CI jobs
  run `shfmt -i 2 -ci -s` (through `luizm/action-sh-checker`) over `install.sh` and the
  `*.sh` / `.bats` files, and it is strict about redirect spacing (`>"$f"`, not
  `> "$f"`). Format shell edits to match before pushing.

- **Use the maintainer helper libraries, never Symfony or raw PHP.** File work
  goes through `alexskrypnyk/file` (`File::copyIfExists()`, `File::dir()`,
  `File::exists()`, `File::dump()`, `File::remove()`, ...); test scaffolding
  comes from `alexskrypnyk/phpunit-helpers` traits on `UnitTestCase`
  (`LocationsTrait` -> `locationsCopy()` / `self::$sut`; `ProcessTrait` ->
  `processRun()` / `assertProcess*()`; `TuiTrait` for interactive prompts) and
  `alexskrypnyk/snapshot` (`SnapshotTrait`, `update-snapshots`).

- **After changing template files, regenerate fixtures** with
  `composer update-snapshots` from `.scaffold/tests/phpunit` (see "Updating
  fixtures"). It auto-commits the regenerated fixtures itself, so review the diff
  before running it.

- **Gotcha: a global gitignore of `.claude` / `.artifacts` silently drops fixture
  dirs.** Fixture scenarios ship `.claude/settings.json`; an unanchored
  `~/.gitignore` `.claude` rule makes `git add` skip them with no error.
  `fixtures/.gitignore` carries a `!.claude/` negation to override it - keep it,
  and confirm staged files with `git ls-files --others --exclude-standard`.

### Running template tests

Run the template suites from the repository root:

```bash
# Template PHPUnit suite
composer --working-dir=.scaffold/tests/phpunit test

# Template BATS suite
npm --prefix=.scaffold/tests/bats ci
./.scaffold/tests/bats/node_modules/.bin/bats .scaffold/tests/bats
```

Run the example app's suites from the repository root too:

```bash
# PHP tests (runs tests in CURRENT scaffold state)
composer test
composer test-coverage

# Shell tests
./tests/bats/node_modules/bats/bin/bats tests/bats/

# Test specific BATS tests with tags
./tests/bats/node_modules/bats/bin/bats --filter-tags smoke tests/bats/
```

### BATS testing features

The scaffold includes advanced BATS testing utilities:

- **TUI Testing** - `tui_run()` function simulates interactive input
- **Command Mocking** - `steps_run()` system mocks external commands
- **Fixture Exports** - `BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED=1`

Example from `tests/bats/shell-command.bats`:

```bash
@test "Die can be rolled with user input" {
  tui_run 6 y
  assert_success
  assert_output_contains "Rolling a 6-sided die..."
  assert_output_contains "Rolled: "
}
```

The example script makes no external calls, so `shell-command.bats` has no
`steps_run()` mock. A script that calls an external command mocks it like this:

```bash
@test "Mocked endpoint" {
  declare -a STEPS=(
    '@curl -sL https://api.example.com # [{"data":"mocked"}]'
  )
  mocks="$(steps_run "setup")"

  tui_run
  assert_success
  assert_output_contains "mocked"

  steps_run "assert" "${mocks[@]}"
}
```

### Init script testing with fixtures

The `install.sh` script is tested in `.scaffold/tests/phpunit/` using a
**baseline + diff** fixture pattern similar to Vortex.

#### Fixture structure

- **`fixtures/install/_baseline/`** - Full expected state after running `install.sh`
  with default answers
- **`fixtures/install/<test-name>/`** - Contains only DIFFERENCES (patches) from
  baseline for specific test scenarios
- **`.expected/`** - Stores the baseline state for comparison

The fixtures store `.gitattributes` as `gitattributes`, because git parses every
tracked `.gitattributes` and warns about a patch in it.
`UnitTestCase::snapshotUpdateBefore()` renames the file before each comparison.

#### Test scenarios

Each test scenario in `InstallTest.php` validates a specific configuration:

- `_baseline` - Default answers. Docker, GitHub Actions linting, Windows, the
  Node.js library and TypeScript are off by default
- `name` - Custom namespace/project/author names
- `license_mit`, `license_proprietary` - Licenses other than the GPL-3.0 default
- `php_command`, `php_script`, `php_library`, `nodejs`, `nodejs_library`,
  `nodejs_typescript`, `shell` - Individual language selections
- `no_languages` - No languages selected
- `docker`, `docker_custom_image_name`, `docker_dockerhub` - Docker enabled,
  with the default and a custom image name on GHCR, and on Docker Hub
- Feature toggles: `php_mutation`, `no_release_drafter`, `no_pr_autoassign`, `no_funding`,
  `no_pr_template`, `no_renovate`, `no_docs`, `no_schedule`, `no_phar`,
  `windows`, `no_audit`, `no_ai`, `test_actions`

#### Running init tests

```bash
cd .scaffold/tests/phpunit

# Run all init tests
composer test

# Run specific test scenario
./vendor/bin/phpunit --filter testInstall
./vendor/bin/phpunit --filter 'testInstall with data set "name"'
```

#### Updating fixtures

**IMPORTANT:** Only update fixtures when you intentionally changed the
`install.sh` behavior or template files.

```bash
cd .scaffold/tests/phpunit

# Regenerate the baseline and all diff fixtures (test scenarios).
composer update-snapshots -- --timeout=180
```

**How fixture updates work:**

1. Tests run and detect differences between actual output and expected fixtures
2. The `UPDATE_SNAPSHOTS=1` environment variable triggers automatic fixture updates
3. For baseline tests: syncs entire result to `_baseline/` directory
4. For diff tests: generates patches showing only differences from baseline
5. Version numbers, hashes and integrity strings are normalized to prevent
   fixture churn

**When to update fixtures:**

- After changing `install.sh` logic (string replacement, token removal)
- After modifying template files that `install.sh` processes
- After adding/removing conditional features
- After updating dependencies that affect generated files

**Workflow:**

1. Make changes to `install.sh` or template files
2. Run tests: `composer test` (will fail with "Differences between directories")
3. Review the differences carefully
4. If changes are correct, commit them, then run
   `composer update-snapshots -- --timeout=180`, which commits the fixtures
5. Verify updated fixtures with: `composer test`

## Template documentation testing

The `.scaffold/docs/` directory contains the Docusaurus site that documents the
scaffold itself, published at getscaffold.dev. The root `docs/` directory is the
documentation site that ships to generated projects.

```bash
cd .scaffold/docs
npm ci --ignore-scripts
npm test # Jest tests for React components
npm run spellcheck # CSpell validation
npm run build # Build static site
```

### `llms.txt`

Both sites load `docusaurus-plugin-llms`, which writes `llms.txt` and `llms-full.txt` to `build/` after each build. Its `docsDir` option repeats the docs preset's `path` and `routeBasePath`, so change both together. Only getscaffold.dev sets a `description`; a generated project's index uses its `tagline`.

### Documentation versions

getscaffold.dev serves 2 major versions from 1 build. `.scaffold/docs/scripts/versions.js` writes the other major version's pages to `versioned_docs/` and its assets to `static/v{N}/`, and gives `docusaurus.config.js` the version settings. `BRANCHES` in that script maps each major version to its branch: `1.x` holds 1.x and `main` holds 2.x. `scaffold-release-docs.yml` and the `test-scaffold-docs` job read the `SCAFFOLD_DOCS_DEFAULT_MAJOR` repository variable, which sets the version that `/` forwards to.

After each build, `.scaffold/docs/scripts/redirects.js` forwards every unversioned address to the default version, so published links such as `/github` keep working. It also copies that version's `llms.txt` and `llms-full.txt` to the root. A page that the default version lacks forwards to the other version. When a build holds 1 version, the other prefix forwards to the development site.

The checkout's configuration, components and `node_modules` build both versions. A page that needs a new component therefore fails the build of the other branch until that branch has the component too.

### Content Security Policy

getscaffold.dev loads Google Analytics through the `gtag` preset option, whose script Google changes without notice, so it can't carry a Subresource Integrity hash. `.scaffold/docs/plugins/content-security-policy.js` limits what that script, or any injected one, can load. GitHub Pages sets no headers, so after each build the plugin writes a `<meta http-equiv="Content-Security-Policy">` tag right after `<meta charset>` on every page.

The policy allows scripts from the site, `www.googletagmanager.com` and the pinned asciinema player path on jsDelivr, plus `'wasm-unsafe-eval'` for the player's WebAssembly terminal. Images and connections are limited to the site and Google's analytics hosts. Inline scripts are allowed by the SHA-256 hash of their body, computed from the built HTML, so a Docusaurus upgrade that changes them needs no edit. Every page carries the hashes of every page, because Docusaurus renders later pages client-side under the policy of the first page loaded.

- A new third-party script, stylesheet, image or API on the site needs its host added to `DIRECTIVES` in the plugin, or the browser blocks it.
- `PLAYER_SOURCE` in the plugin repeats the version in the `AsciinemaPlayer` component's `PLAYER_BASE_URL`. A Jest test fails when they differ, so update the version, both integrity hashes and `PLAYER_SOURCE` together.
- `npm start` runs no `postBuild`, so the development server serves no policy. Check a change with `npm run build` and `npm run serve`, and watch the browser console for violations.

### npm overrides

`docs/package.json` and `.scaffold/docs/package.json` carry the same 8 `overrides`. Each one replaces a vulnerable package that its parent still pins to a range without the fix. Renovate keeps the forced ranges current, so the table lists only the parent's range:

| Override | Parent's range | Runs in |
|---|---|---|
| `@docusaurus/core` > `tinypool` | `^1.0.2` | Every build |
| `copy-webpack-plugin` > `serialize-javascript` | `^6.0.0` | Every build |
| `css-minimizer-webpack-plugin` > `serialize-javascript` | `^6.0.1` | Every build |
| `sockjs` > `uuid` | `^8.3.2` | Nothing by default: the dev server uses `ws` |
| `@jest/reporters` > `glob` | `^13.0.6` | Every Jest run |
| `jest-config` > `glob` | `^13.0.6` | Every Jest run |
| `jest-runtime` > `glob` | `^13.0.6` | Every Jest run |
| `test-exclude` > `glob` and `minimatch` | `^10.4.1` and `^10.2.2` | `npm run test:coverage` |

Renovate updates the parents but leaves the overrides in place. To check whether an override is still needed, remove it in both files, then run `npm install --package-lock-only --ignore-scripts` and `npm audit --package-lock-only` in each docs directory. Drop the override when the audit reports no advisory for its package and `npm view <parent> dependencies` shows a fixed range or no longer lists the package. Drop it as well when the parent has left the tree, which `npm ls <parent> --package-lock-only` shows as empty.

A clean audit alone isn't enough. npm applies an override to the whole subtree under its parent, so `jest-runtime`, which `jest-config` reaches through `jest-circus`, audits clean without its own override while it still declares `glob` `^13.0.6`.

## Terminal recordings

The `install.sh` walkthroughs shown in `README.md` and on the getscaffold.dev site
are 3 asciinema recordings, each rendered 2 ways by
`.scaffold/assets/update-assets.php`:

- `install` declines the **Create a GitHub repository** prompt.
- `install-github` accepts it and walks through repository creation, the
  settings and the CI wait.
- `github` runs `./install.sh github` in an existing project, a git repository
  whose `origin` remote names a repository the `gh` stand-in reports as
  existing, and applies every section but the project.

Each recording produces:

- `.scaffold/assets/<name>.svg` - an animated SVG embedded in `README.md`
  (GitHub renders animated SVG but can't run JavaScript).
- `.scaffold/docs/static/img/<name>.cast` - an asciicast played by the
  `AsciinemaPlayer` component in `.scaffold/docs/content/README.mdx` and
  `.scaffold/docs/content/github.mdx`.

The recorded shell puts `.scaffold/assets/record-bin/` first on `PATH`. Its
`gh` stand-in answers every call the GitHub step makes, and its `git` wrapper
turns `push` into a no-op, so no recording reaches GitHub. A new `gh` call
in `install.sh` needs a matching case in the stand-in, or the recording shows
the call failing.

Regenerate all 3 after changing `install.sh` or its prompts:

```bash
php .scaffold/assets/update-assets.php
```

The generator records `./install.sh` against a disposable `git stash create` export
of the working tree, so it captures uncommitted `install.sh` changes and never
touches the real tree. It needs `asciinema`, `expect`, `node`, and `npm`;
svg-term is installed on demand into the git-ignored
`.scaffold/assets/node_modules`.

Regeneration is reproducible: recording an unchanged session produces the same
bytes, so `git status` after a regeneration is the check - a clean tree means
the rendering didn't change. The expect script writes an invisible marker
before each answer, and `canonicalizeCast()` cuts the recorded output into 1
event per step at those markers, spaced `STEP_DELAY` apart. The recorded
timing and the terminal's chunking never reach the committed files. Any output
that varies between runs (a progress meter, a timestamp) breaks this, so keep
`install.sh`'s interactive output deterministic.

The pure cast helpers are unit-tested in
`.scaffold/tests/phpunit/src/UpdateAssetsTest.php`, which also guards that the
`AsciinemaPlayer` component stays byte-identical between `docs/` and
`.scaffold/docs/`.

## Logo and social card

Scaffold's logo is `.scaffold/docs/static/img/logo.svg`, with `logo-dark.svg` for dark mode. The docs site navbar, the favicon and the `README.md` header use both files. The teal palette in `.scaffold/docs/src/css/custom.css` comes from the logo's colors.

The getscaffold.dev social card is `.scaffold/docs/static/img/social-card.png`, which `docusaurus.config.js` sets as the site `image`. Its source is `.scaffold/assets/social-card.html`, a self-contained 1280x640 page. To change the card, edit the HTML and render it with `agent-browser`:

```bash
agent-browser set viewport 1280 640
agent-browser open file://$PWD/.scaffold/assets/social-card.html
agent-browser screenshot $PWD/.scaffold/docs/static/img/social-card.png
```

Upload the same PNG to the GitHub repository under **Settings > General > Social preview**, because GitHub has no API for it.

## CI/CD for the template

GitHub Actions workflows test the **scaffold template itself**:

### Test workflows

- `.github/workflows/test-php.yml` - Validate PHP components
- `.github/workflows/test-shell.yml` - Validate shell scripts
- `.github/workflows/test-nodejs.yml` - Validate NodeJS components
- `.github/workflows/test-docs.yml` - Validate documentation site
- `.github/workflows/test-actions.yml` - Lint workflow files (yamllint,
  actionlint) and audit them for security with zizmor
- `.github/workflows/test-docker.yml` - Lint and build the Docker image, and
  push the `canary` image from `main`
- `.github/workflows/audit.yml` - Run OpenSSF Scorecard, CodeQL and Semgrep
- `.github/workflows/scaffold-test.yml` - Integration test of `install.sh`

### GitHub Actions linting (`test-actions.yml`)

`test-actions.yml` runs 3 checks over `.github/workflows`: `yamllint`,
`actionlint`, and `zizmor` (GitHub Actions security static analysis, uploaded as
SARIF to the Security tab). Accepted zizmor findings are documented per-rule in
the repository-root `zizmor.yml`.

`.scaffold/tests/phpunit/src/WorkflowPolicyTest.php` parses every workflow of
the template and of a generated project with every workflow selected. It fails
when a workflow lacks top-level `permissions: {}`, a job declares no
`permissions`, an action isn't pinned to a commit SHA, `actions/checkout`
lacks `persist-credentials: false`, an npm install lacks `--ignore-scripts`
or, in a project that commits `package-lock.json`, uses anything but `npm ci`
outside a global tool install, a Composer install or update lacks
`--no-scripts`, a tag-push job publishes outside the `release` environment
or without needing a job that uses it, a job reads a release secret outside
its environment, a pull-request workflow runs a step that reads a secret
without `!github.event.pull_request.head.repo.fork` in its condition, or a
workflow that a push to a pull request starts lacks the shared `concurrency`
block. Copy the block from `test-php.yml`: it cancels the pull request's
outdated run and lets every other run finish.

Unlike the other `scaffold-*` maintenance workflows, this one is a **selectable
consumer feature**: `install.sh` offers "Use GitHub Actions linting" (off by
default; `--test-actions` / `--no-test-actions` non-interactively). When not
selected, `install.sh` removes `test-actions.yml`, `.github/.yamllint-for-gha.yml`
and `zizmor.yml`. The `scaffold-release-docs.yml` entry in `zizmor.yml` is
stripped on init because that workflow is template-only.

### Release workflows

- `.github/workflows/release-php.yml` - Build the PHAR and attach it with
  `php-script`
- `.github/workflows/release-nodejs.yml` - Publish to npm and attach
  `nodejs-script`, then publish the release
- `.github/workflows/release-shell.yml` - Attach the Shell script. It waits for
  `Release PHP`, and `Release Node.js` waits for it. Without Node.js it
  publishes the release, and `Release PHP` publishes only on its own
- `.github/workflows/release-docs.yml` - Deploy documentation
- `.github/workflows/release-docker.yml` - Push the Docker image to the registry
- `.github/workflows/draft-release-notes.yml` - Auto-generate release notes
- `.github/workflows/scaffold-release-installer.yml` - Attach the signed and
  attested installer to the draft release of a pushed tag, then publish it
- `.github/workflows/scaffold-release-docs.yml` - Deploy getscaffold.dev on a
  version tag

Every release workflow except `release-docs.yml` accepts a tag only on the
default branch or on the version branch of its major version, such as `1.x`. In
the workflows that attach assets, a commit that is only on the version branch
never takes over Release Drafter's draft. Both checks are inlined in each
workflow, so keep the copies the same. `ReleaseWorkflowTest` runs them.

A `META` condition skips the jobs of `release-nodejs.yml`, `release-shell.yml`
and `release-docs.yml` in this repository.

`install.sh` removes every `.github/workflows/scaffold-*.yml` from a generated
project, so a workflow for the template alone takes the `scaffold-` prefix.

### Installer releases

getscaffold.dev/install.sh serves the `install.sh` attached to the latest release, so a release build of the docs site holds no `install.sh`. `.scaffold/docs/scripts/copy-installer.js` removes it when `RELEASE_VERSION` is set, and `scaffold-release-docs.yml` fails when it is in the build. Every other build copies the repository-root `install.sh` into the site, so the Netlify development site (`scaffold-docs.netlify.app`, the `main` branch) and local builds serve the `dev` installer.

[`RELEASING.md`](../RELEASING.md) describes the release procedure, the steps of `scaffold-release-installer.yml` and the signing key, which keys.openpgp.org publishes. `process_releasing()` replaces `RELEASING.md` with `RELEASING.dist.md`.

The `Sign checksums` step of `release-php.yml`, `release-nodejs.yml`, `release-shell.yml` and `scaffold-release-installer.yml` signs a checksum file after it checks `GPG_PRIVATE_KEY` against the key keys.openpgp.org has confirmed for `RELEASE_GPG_KEY_EMAIL`. The step is inlined in each workflow, because zizmor flags a local `./` action and actionlint rejects the `$/` self-repository form. [Shared release actions](#shared-release-actions) hold the source of these copies. Each copy fails without the key, so a project that ships release assets always signs them. A project with no release asset has no copy, and `remove_unused_release_signing()` removes the `RELEASE_SIGNING` blocks from a project with no PHP, Node.js or Shell release workflow.

### Shared release actions

`.scaffold/actions/` holds composite actions with the release steps that every release workflow repeats:

- `sign-checksums` - checks the signing key against keys.openpgp.org and signs a checksum file
- `check-release-tag` - checks that the tag is a version on the default branch or on the branch of its major version

They live in this repository so that its immutable releases, protected tags and required reviews cover them. A workflow in any repository can call them as `AlexSkrypnyk/scaffold/.scaffold/actions/<name>@<sha> # <version>`, which passes both zizmor and actionlint. `install.sh` deletes `.scaffold/`, so a generated project never holds a copy. They are composite actions because those run inside the calling job, where the `release` environment guards the signing key.

A workflow can pin only a commit that a version tag holds, because a squash merge drops the commits of a branch and Renovate needs a version to update. Until a tag holds the actions, the workflows carry inline copies. Change the action and its copies together: `testReleaseStepsMatchActions` in `ReleaseWorkflowTest` fails when they differ.

### Testing `install.sh`

The `scaffold-test.yml` workflow lints and runs `.scaffold/tests/phpunit`. The
suite checks 2 things:

- `install.sh` produces the project that the fixtures expect, with the
  placeholders replaced and the tokens removed
- `composer lint`, `composer test` and `composer test-coverage` pass in a copy
  of the template

The workflow also runs `.scaffold/tests/bats` under kcov, limited to `install.sh`,
`.scaffold/installer` and `.scaffold/actions`, and posts the per-file summary on a pull request as the
**Scaffold shell code coverage** comment.

## Adding new template features

### Adding a new stack, such as Python

1. **Add source files** with working example code
2. **Add token markers** in config files:
   ```yaml
   # #;< PYTHON
   python-specific-config
   # #;> PYTHON
   ```
3. **Update `install.sh`**:
  - Add feature selection prompt
  - Call `remove_tokens_with_content "PYTHON"` if disabled
4. **Add CI workflow** `.github/workflows/test-python.yml`
5. **Add tests** for the example Python code
6. **Update documentation** in `.scaffold/docs/content/`

### Adding conditional dependencies

JSON has no comments, so `composer.json` and `package.json` can't carry token
markers. Add the dependency as usual, then delete it by key in the `install.sh`
function that removes the feature, as `remove_php_command_build()` does:

```bash
sed "${sed_opts[@]}" -e '/^ *"vendor\/package": /d' composer.json
```

The dependency can't be the last entry of its section. Deleting the last entry
leaves a trailing comma on the line before it, which is invalid JSON.

### Adding conditional CI jobs

In `.github/workflows/`:

```yaml
# #;< FEATURE
- name: Feature-specific job
  run: composer feature-command
# #;> FEATURE
```

## File ending requirements

**Critical:** All template files must end with a newline character.

This matches `.editorconfig` setting `insert_final_newline = true` and prevents
issues when files are concatenated or processed by install.sh.

## Updating dependencies

When asked to "update dependencies" (or the deps, packages, actions or Docker image), read `.scaffold/skills/update-scaffold-dependencies/SKILL.md` and follow it. It moves every dependency of the template to its latest version, majors included, keeps the PHP and Node.js support floor, regenerates the fixtures and opens a PR. Renovate covers minor and patch updates between runs.

## Maintenance commands

```bash
# Reset and reinstall all dependencies. The reset also deletes the committed
# composer.lock, so restore it before the install.
composer reset
git restore composer.lock
composer install

# Update the root Composer dependencies, code quality tools included
composer update --with-all-dependencies

# Rebuild PHAR after changes
composer build

# Test install.sh. It turns the current checkout into a project and deletes
# .scaffold/, so run it in a copy of the repository.
./install.sh --namespace=TestProject --name=test-project --author="Test Author" --license=MIT
```

## Template release process

When asked to release Scaffold, follow [`RELEASING.md`](../RELEASING.md).

The consumer release guide lives in `RELEASING.dist.md`. It carries the `RELEASE_APPROVAL`, `RELEASE_SIGNING`, `!RELEASE_SIGNING`, `PHP_RELEASE`, `PHP_PHAR`, `PHP_SCRIPT`, `NODEJS`, `!NODEJS`, `SHELL`, `!SHELL`, `DOCKER`, `REGISTRY_GHCR`, `REGISTRY_DOCKERHUB`, `DOCS` and `RELEASEDRAFTER` blocks, so update it with any change to a release workflow.

## Key differences from user projects

When maintaining the template:

- **Test both template AND initialized projects** - Template tests run on
  scaffold itself; also test that `install.sh` produces working projects
- **Preserve token markers** - Don't accidentally remove `#;< TOKEN` markers
  when editing
- **Consider all stack combinations** - Features can be enabled/disabled
  independently
- **The `.scaffold/` directory is temporary** - Users never see it after
  initialization
