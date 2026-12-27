# Threat model: Scaffold template
<!-- threat-model-format: 1 -->

## System
Scaffold is a GitHub template repository. `install.sh` turns a copy of it into a PHP, Node.js or shell project and,
with `./install.sh github`, configures that project's GitHub repository. `install.sh update` runs the installers of 2
versions and merges their difference into an existing project. It is also fetched and piped into `bash`
from getscaffold.dev and from the release assets. The template ships CI and release workflows, release and security
docs, AI agent settings and skills, and example code into every generated project. `.scaffold/` (tests, fixtures,
the getscaffold.dev docs site, maintainer skills) is deleted at init, but its workflows and docs site run in this
repository. Only `.scaffold/nodejs-typescript/` ships: `install.sh` copies it over the root files of a TypeScript project. Every file that ships is a default that many projects inherit unchanged.

## Principals
- P1 Anyone on GitHub: opens issues, comments, and fork pull requests. Controls: issue and PR titles and bodies, PR
  code, branch and file names, test output. Trusted for: nothing.
- P2 Write collaborator below Maintain: pushes branches, runs `workflow_dispatch`, edits titles of merged PRs.
  Controls: any workflow file on a branch they push, dispatch inputs, PR titles after review. Trusted for: proposing
  changes. Not trusted for: creating or moving tags, releasing, or reading release secrets.
- P3 Upstream supply chain: GitHub Actions, npm, Packagist, PyPI, Docker Hub, jsDelivr and other tool publishers.
  Controls: the content behind a tag, a version range or an unpinned name. Trusted for: the content of a pinned
  commit, digest or exact version.
- P4 Verifier: downloads a release asset and follows `SECURITY.md` or `README.md` to check it. Controls: nothing.
  Relies on the documented commands to reject an asset the release workflow did not build from the release tag.
- P5 Installer operator: runs `install.sh` or `./install.sh github` with their own options and token. Controls:
  options, prompts answers, `SCAFFOLD_ARCHIVE_URL`, `SCAFFOLD_GITHUB_TOKEN`. Trusted for: their own machine and repo.
- P6 AI agent in a generated project: follows `AGENTS.md`, `.claude/settings.json` and the update skill. Controls:
  commands it runs. Trusted for: what the user approves; it reads untrusted text from P1 and P3.
- P7 Maintainer or Admin: creates tags, approves the release jobs as a required reviewer of the `release`
  environment. Trusted for: releasing.

## Assets
- A1 Release secrets of the `release` environment: `GPG_PRIVATE_KEY`, `GPG_PASSPHRASE` and, on Docker Hub,
  `DOCKER_USER` and `DOCKER_PASS`, which the `canary` environment also holds.
- A2 Release integrity: `install.sh`, PHAR, PHP, Node.js and Shell scripts, npm package, Docker image, checksums, signatures and attestations.
- A3 Published sites: getscaffold.dev and each generated project's GitHub Pages site.
- A4 Workflow tokens and secrets: `GITHUB_TOKEN` write scopes, `CODECOV_TOKEN`, registry credentials.
- A5 The operator's machine, `SCAFFOLD_GITHUB_TOKEN` and the generated project's defaults.
- A6 Release notes and release pages that users read.

## Wanted
- W1 P1 or P2 reads A1, or publishes or alters a release asset, attestation, image or Pages site, with only their
  own rights. Where: S2, S4, S5. Why: one leaked key signs anything for every user. (assumed)
- W2 A documented verification command that accepts an asset not built by the release workflow from the release
  tag. Where: S5. Why: verifiers trust the docs, not the workflow. (assumed)
- W3 The installer or an update skill runs or extracts content that the signed release does not cover, or leaks
  `SCAFFOLD_GITHUB_TOKEN`. Where: S1, S6. (assumed)
- W4 P1 or P2 text (titles, bodies, dispatch inputs, file names) reaching a shell, `GITHUB_ENV`, HTML, release notes
  or a decision in a privileged job. Where: S2, S3, S4. (assumed)
- W5 Fork PR code reaching secrets or write tokens. Where: S3. (assumed)
- W6 A shipped default weaker than the template's own setup: a `.dist` doc, workflow or setting that drops a control
  the template relies on. Where: S5, S6, S8. (assumed)
- W7 Third-party code in CI, docs or releases referenced by a mutable name. Where: S3, S4, S8. (assumed)

## Not wanted
- N1 Defects in `.scaffold/tests/phpunit/fixtures/**`. Reason: expected-output snapshots that never ship; report the
  template file that produces them. Source: `.scaffold/CLAUDE.md`, "Init script testing with fixtures".
- N2 `config.policy.advisories.block` set to `false` in `composer.json`. Reason: an advisory must not block installs;
  `audit` stays `fail`. Source: issue 521, `.scaffold/docs/content/php/composer.mdx`.
- N3 Renovate lock-file maintenance for Composer without `minimumReleaseAge`. Reason: Composer's own
  `config.policy.cooldown` enforces the age. Source: `.scaffold/CLAUDE.md`, "Lock files".

## Validation
- V1 A finding names the principal (P1-P7), the action they take with only that principal's rights, and the file and
  line where the missing control belongs.
- V2 Repository settings that `RELEASING.md`, `RELEASING.dist.md`, `SECURITY*.md` or `./install.sh github` create or
  document are in scope: read them as the deployed state. A control those steps leave out is a finding, not an
  unknown deployed setting.
- V3 A PR author can edit a merged PR's title, so maintainer review of a PR does not cover text taken from its title.
- V4 Checks: `composer test` in `.scaffold/tests/phpunit`, BATS in `.scaffold/tests/bats`, `npm test` in each docs site.

## Surfaces
### S1 Installer
- paths: `install.sh`, `.scaffold/installer/**`
- reached by: P3, P5, and P1 and P2 through a merged change to the files of a project that `update` reads
- input: the template archive, options and prompt answers, the files of the updated project,
  `SCAFFOLD_ARCHIVE_URL`,
  `SCAFFOLD_GITHUB_TOKEN`, and the titles, fields and options of GitHub projects linked to the repository, which P2 can edit
- invariants:
  - I1 A release installer downloads the archive of its stamped commit. Enforced: `install.sh` `resolve_archive_url`.
  - I2 The token stays out of xtrace and the command line. Enforced: `install.sh` `xtrace_suspend`, `github_token_set`,
    `github_token_fine_grained`.
  - I3 Release signatures come from the pinned fingerprint. Enforced: `.scaffold/installer/verify-release.sh`.
  - I4 Only Maintain and Admin create, move or delete tags. Enforced: `install.sh` `github_tag_ruleset_body`.
  - I22 A default branch ruleset of another name is updated and renamed only when nobody but the admin role bypasses it.
    Enforced: `install.sh` `github_find_default_branch_ruleset`.
  - I23 An update of the default branch ruleset keeps the required checks of other apps and names each check it
    removes. Enforced: `install.sh` `github_ruleset_update_filter`, `github_upsert_ruleset`.
  - I29 The license value is an entry of the fixed `LICENSES` list before it reaches a file path or a sed expression.
    Enforced: `install.sh` `match_choice`, `choose_option`.
  - I30 A PHP namespace holds only identifier segments joined by single backslashes before it reaches the generated
    files. Enforced: `install.sh` `validate_php_namespace`.
  - I32 (retired)
  - I33 An answer that an update reads from the project's files passes the checks of the option it stands for, and
    reaches an installer as 1 quoted argument. Enforced: `install.sh` `update_resolve_answers`, `update_generate`.
  - I34 A custom file name or Docker image name holds only characters that are safe in a path, a workflow command
    and a permission rule. Enforced: `install.sh` `validate_custom_names`.
  - I35 `--from` takes only a release version, because GitHub serves the commits of forks under the template's URL. The
    user finds the version in the project's commit messages, which P1 and P2 can influence. Enforced: `install.sh`
    `update_resolve_from`.
  - I36 An update writes only to regular files inside the project, never through a symbolic link, and never replaces a
    file that git doesn't track. Enforced: `install.sh` `update_file`, `update_lock`.
  - I37 The installers that an update runs get neither the token nor `SCAFFOLD_ARCHIVE_URL`. Enforced: `install.sh`
    `update_generate`.
  - I39 An update passes no answer with `!` to an installer that doesn't escape its `sed` values. Older releases are
    part of this surface, because `update` runs their installers with the project's answers. Enforced: `install.sh`
    `update_generate`.
  - I38 Migration notes are printed and never run. Enforced: `install.sh` `update_print_migrations`.
  - I40 A run started by hand or by a pull request from a `release/*` branch adds no required check to the default
    branch ruleset. Enforced: `install.sh` `github_compute_checks`.
- sinks: `tar` extraction and re-exec, the installers that `update` runs, files of the updated project, `gh api` writes to repository settings, GraphQL mutations that create, link and
  update a GitHub project

### S2 Release workflows
- paths: `.github/workflows/release-*.yml`, `.github/workflows/scaffold-release-*.yml`, `.github/workflows/draft-release-notes.yml`, `.github/release-drafter.yml`, `.scaffold/actions/**`
- reached by: P2, P7, P3
- input: the tag, dispatch inputs, PR titles, commit headlines and Git author and co-author names in release notes,
  the workflow file of the pushed ref, the npm development dependencies that the `build` job of
  `release-nodejs.yml` installs to compile a TypeScript project, and the Composer development dependencies and
  plugins that `release-php.yml` installs to build a PHAR, including `infection/extension-installer` in a project
  with mutation testing
- invariants:
  - I5 The tag is a version on the default branch or on the `N.x` branch of its major version. Enforced: `Check
    release tag` step of each release workflow except `release-docs.yml`, `ReleaseWorkflowTest.php`. The ruleset of
    the default branch covers `N.x` branches: `install.sh` `github_ruleset_body`.
  - I27 Generated release notes escape the Markdown and mentions of pull request titles. Enforced: the step that
    creates the release in each release workflow, `ReleaseWorkflowTest.php`.
  - I26 A release build of getscaffold.dev takes the pages of the other major version from a tag that
    meets I5, never a branch. Enforced: `.scaffold/docs/scripts/versions.js` `generate`, `versions.test.js`.
  - I6 Assets are attached only while the tag points to `GITHUB_SHA`. Enforced: `release-php.yml` `Attach assets to
    the release`, `release-nodejs.yml` `Check release tag`, `release-shell.yml` `Attach assets to the release`,
    `scaffold-release-installer.yml` `Publish the release`.
  - I24 A draft is published only with the assets that the release runs built. Enforced: `Publish the release` step,
    `ReleaseWorkflowTest.php`.
  - I25 The Docker image name matches an image-name pattern before it reaches `GITHUB_ENV`. Enforced: `Set image name`
    step of `release-docker.yml` and `test-docker.yml`.
  - I7 The signing key matches the key keys.openpgp.org confirmed. Enforced: `Sign checksums` step.
  - I31 The inline signing and tag check steps run the same commands as the shared actions. Enforced:
    `ReleaseWorkflowTest.php`.
  - I8 The docs release version holds only `[0-9A-Za-z._+-]`. Enforced: `release-docs.yml` `Set release version`.
  - I18 Every job that publishes a release uses the `release` environment or needs a job that does, so it waits for
    a required reviewer, and only version tags deploy to that environment. Enforced: `WorkflowPolicyTest.php`,
    `install.sh` `github_apply_release_environment`.
  - I19 Only jobs of the `release` (version tags) and `canary` (`main`) environments read the Docker Hub credentials.
    Enforced: `WorkflowPolicyTest.php`, `install.sh` `github_apply_canary_environment`.
  - I28 The release of a TypeScript project compiles with an exact `typescript` version, installed without lifecycle
    scripts. An application also has the lock file, and a library rests on the pin and I16. Enforced:
    `NpmScriptsTest.php`, `WorkflowPolicyTest.php`.
- sinks: `GITHUB_ENV`, `gh release upload` and `edit`, `npm publish`, registry push, Pages deploy

### S3 CI workflows
- paths: `.github/workflows/test-*.yml`, `.github/workflows/scaffold-test.yml`, `.github/workflows/audit.yml`, `.github/workflows/assign-author.yml`
- reached by: P1, P2, P3
- input: PR code, titles, file names, test and coverage output, third-party tools, the `CI_MUTATION_SCORE_THRESHOLD`
  repository variable, which reaches a `run:` script through `env` in quotes, and the head branch name, which only
  selects the test matrix entries in an expression
- invariants:
  - I9 Every workflow sets `permissions: {}`, every job its own permissions, every action a commit SHA and every
    checkout `persist-credentials: false`. Enforced: `.scaffold/tests/phpunit/src/WorkflowPolicyTest.php`.
  - I20 A pull request from a fork runs no step that reads a secret, such as the Codecov upload or the Netlify
    deploy. Enforced: `.scaffold/tests/phpunit/src/WorkflowPolicyTest.php`.
  - I21 A change under `.github/` or `.scaffold/actions/` requests the code owner's review. Enforced: `.github/CODEOWNERS`.
  - I28 A workflow that a push to a pull request starts carries the shared `concurrency` block, which cancels only
    that pull request's outdated run. Enforced: `.scaffold/tests/phpunit/src/WorkflowPolicyTest.php`.
- sinks: `run:` scripts, `GITHUB_ENV`, PR comments, Codecov upload

### S4 Docs sites
- paths: `docs/**`, `.scaffold/docs/**`
- reached by: P2, P3
- input: `RELEASE_VERSION`, CDN scripts, MDX content
- invariants:
  - I10 CDN assets carry an SRI hash. Enforced: `AsciinemaPlayer.js` `PLAYER_JS_INTEGRITY`, `PLAYER_CSS_INTEGRITY`.
  - I11 A release build holds no `install.sh`. Enforced: `.scaffold/docs/scripts/copy-installer.js`.
  - I17 Every page of a getscaffold.dev release build carries a Content Security Policy meta tag. It allows scripts from the site, `www.googletagmanager.com`, the pinned `asciinema-player` jsDelivr path and the hashes of the build's inline scripts. The hashes come from the built HTML, so an inline script in MDX content is allowed too. Enforced: `.scaffold/docs/plugins/content-security-policy.js`.
- sinks: the footer HTML in `docusaurus.config.js`, the Pages deploy

### S5 Release and security docs
- paths: `RELEASING.md`, `RELEASING.dist.md`, `SECURITY.md`, `SECURITY.dist.md`, `README.md`, `.scaffold/docs/content/**/*.mdx`
- reached by: P4, P5, P7
- input: commands a maintainer or verifier copies
- invariants:
  - I12 Signature checks use `gpgv` with only the key keys.openpgp.org confirmed for the signing address. Enforced:
    `SECURITY.dist.md` "Verify a PHP release asset", "Verify a Node.js release" and "Verify a Shell release".
- sinks: repository settings the commands create, the verdict a verifier reaches

### S6 Agent settings and skills
- paths: `.claude/**`, `AGENTS.md`, `CLAUDE.md`, `.scaffold/skills/**`
- reached by: P6, P1, P3
- input: text the agent reads, permission entries, the summary and the migration notes that `install.sh update` prints,
  the version that a commit message of the project names
- invariants:
  - I13 Shipped `.claude/settings.json` has no tool-wide wildcards. Enforced: `InstallTest.php` (`$wildcards`).
  - I14 The update skill grants exact commands and removes them. `install.sh update` always prompts. Enforced: `update-consumer-scaffold/SKILL.md` Step 0, Step 7.
- sinks: `.claude/settings.local.json`, commands run without approval

### S7 Example code
- paths: `php-script`, `nodejs-script`, `.scaffold/nodejs-typescript/nodejs-script.ts`, `shell-command.sh`, `src/**`, `bin/**`, `Dockerfile`, `entrypoint.sh`
- reached by: users of generated projects
- input: command-line arguments
- invariants:
  - I15 Numeric arguments are range-checked integers. Enforced: `shell-command.sh` `main` (sides 2-100),
    `RollDiceCommand.php` `parseInteger` (sides at least 2, count 1-100).
- sinks: output only

### S8 Dependency policy
- paths: `renovate.json`, `composer.json`, `package.json`, `.npmrc`, and the manifests and lock files in `tests/bats`,
  `.scaffold/tests/bats`, `.scaffold/tests/phpunit` and `.scaffold/nodejs-typescript`
- reached by: P3
- input: new releases of dependencies
- invariants:
  - I16 New releases wait 3 days. Enforced: `composer.json` `config.policy.cooldown`, `.npmrc` `min-release-age`,
    `renovate.json` `minimumReleaseAge`. A Node.js library's `test-nodejs.yml` installs the npm at the `engines.npm`
    floor first, so `.npmrc` applies on every leg; that npm's own wait rests on Renovate raising the floor.
    `.scaffold/tests/phpunit/composer.json` has its own `cooldown`, with `alexskrypnyk/*` exempt. The BATS lock files
    have no `.npmrc` beside them, so their wait rests on Renovate, which passes `--before` to npm.
- sinks: lock files, the PHAR and the npm package
