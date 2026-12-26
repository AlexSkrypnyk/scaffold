# Releasing

Follow this guide to release a new version of Scaffold. It's for maintainers with write access to the repository. The release workflows publish the installer that getscaffold.dev serves, the PHAR, the PHP script and the getscaffold.dev site. To change Scaffold itself, follow [`CONTRIBUTING.md`](CONTRIBUTING.md).

Generated projects get their own release guide from [`RELEASING.dist.md`](RELEASING.dist.md).

## Before you begin

Make sure you have the following:

- Write access to `AlexSkrypnyk/scaffold`
- A `main`, or a `1.x` for a 1.x fix, with every change of the release merged and every required check passing
- The signing key stored in `release`, the GitHub Actions environment that holds the signing secrets, as [Store the signing key](#store-the-signing-key) describes
- A place among the **Required reviewers** of the `release` environment, so you can approve the release runs
- The `DOCKER_USER` and `DOCKER_PASS` secrets in the `release` and `canary` environments, which `Release Docker` and the canary push of `Test Docker` sign in to Docker Hub with, as [Store the Docker Hub credentials](#store-the-docker-hub-credentials) describes

## Test before a release

Pull requests and pushes to `main` run 1 main job per language: PHP 8.6, Node.js 26 and Shell, each on `ubuntu-latest`. Run the jobs for the other versions and operating systems before you tag a release on `main`. On `1.x`, every pull request already runs all of its jobs.

Hold every other merge into `main` from the first step until you push the version tag, so the release holds the code you tested. To run every job:

1. Create a release branch named after the version from an up-to-date `main`, and push it:

   ```bash
   git switch main
   git pull
   git switch -c release/1.2.3
   git push -u origin release/1.2.3
   ```

2. Start the 3 test workflows on the release branch:

   ```bash
   gh workflow run test-php.yml --ref release/1.2.3 --repo AlexSkrypnyk/scaffold
   gh workflow run test-nodejs.yml --ref release/1.2.3 --repo AlexSkrypnyk/scaffold
   gh workflow run test-shell.yml --ref release/1.2.3 --repo AlexSkrypnyk/scaffold
   ```

3. On the **Actions** tab, open the `Test PHP`, `Test Node.js` and `Test shell` runs for the release branch. Confirm that every job passes.
4. If a job fails, commit the fixes to the release branch and open 1 pull request from it into `main`. Each push to that pull request runs every job again. Merge it only after every job passes, because the `main` ruleset requires only the main jobs.

## Release a version

Before you tag a release on `main`, run every test job, as [Test before a release](#test-before-a-release) describes.

You release a version by pushing its tag. Pushing the tag starts the release workflows, which attach the assets to the draft release and then publish it. The `Draft release notes` workflow runs Release Drafter to update that draft, with notes for the pull requests merged into `main` and the commits pushed to it without one.

A version tag is 3 numbers with an optional suffix, such as `1.2.3` or `1.2.3-rc.1`, with no `v`. Follow 2 rules for every release:

- Release only by pushing the tag. With immutable releases turned on, GitHub accepts no new assets on a published release. Clicking **Publish release** on the draft then makes `Release PHP` and `Release Scaffold installer` fail, and the only fix is a new version.
- Push 1 version tag at a time. The `Publish Scaffold release` job of `Release Scaffold installer` handles 1 tag at a time, and each newly waiting run cancels the run that waited before it.

When a change of the release needs a step that `install.sh update` can't merge into a project, confirm that `.scaffold/migrations/` holds a file named after the version.

To release a version:

1. Optional: On the **Actions** tab, wait until every `Draft release notes` run has finished, because a run replaces the notes. Then, on the **Releases** page, click **Edit** on the draft release and edit its notes.
2. On an up-to-date `main`, tag the commit and push the tag:

   ```bash
   git tag 1.2.3
   git push origin 1.2.3
   ```

3. On the **Actions** tab, open the `Release PHP`, `Release Scaffold installer`, `Release Scaffold docs` and `Release Docker` runs for the tag. Approve each run that shows **Review deployments**: click it, select `release` and click **Approve and deploy**.
4. Confirm that all 4 runs pass.
5. Open the release. Confirm that it's published with these assets, where `TAG` is the version tag:
   - `php-command.phar` and `php-script`, with `scaffold-php-TAG.sha256`, `scaffold-php-TAG.sha256.asc` and `scaffold-php-TAG.intoto.jsonl`
   - `install.sh`, `SHA256SUMS`, `SHA256SUMS.asc` and `scaffold-installer-TAG.intoto.jsonl`

## Release a 1.x fix

`main` holds 2.x, and the `1.x` branch holds 1.x, which gets security fixes only. The release workflows accept a tag on `main` or on the branch of its own major version, so a `1.10.1` tag goes on `1.x`. Anything on `1.x` can end up in a signed release, so keep the branch in the ruleset that protects `main`. `./install.sh github` adds every version branch to it.

To release a 1.x fix:

1. Merge the fix into `main` first. For a bug that exists only in 1.x, skip this step. In step 2, commit the fix on the new branch in place of `git cherry-pick`.
2. Copy the fix to a branch off `1.x`, with `COMMIT` as its commit on `main`:

   ```bash
   git switch -c feature/fix-name origin/1.x
   git cherry-pick -x COMMIT
   ```

3. Open a pull request against `1.x` and merge it after its checks pass.
4. On an up-to-date `1.x`, tag the commit and push the tag:

   ```bash
   git tag 1.10.1
   git push origin 1.10.1
   ```

5. On the **Actions** tab, approve the `Release PHP` run for the tag and wait until it passes. It creates a draft with notes since the previous 1.x release and leaves the 2.x draft alone.
6. Optional: On the **Releases** page, edit the notes of the `1.10.1` draft.
7. Follow [Release a version](#release-a-version) from step 3 for the other runs. `Release Scaffold installer` publishes the release, so approve it last.

## Release 2.0

getscaffold.dev serves 1.x at `/v1` and 2.x at `/v2`. Every address without a version, such as `/` or `/github`, forwards to the major version in the `SCAFFOLD_DOCS_DEFAULT_MAJOR` repository variable. An unset variable means `1`. Until the first 2.x tag, `/v2` forwards to the [development site](https://scaffold-docs.netlify.app), which serves 2.x from `main`.

To release 2.0 and make it the default:

1. In a pull request, update the table in [`SECURITY.md`](SECURITY.md#supported-versions).
2. Set the variable:

   ```bash
   gh variable set SCAFFOLD_DOCS_DEFAULT_MAJOR --body 2 --repo AlexSkrypnyk/scaffold
   ```

3. Follow [Release a version](#release-a-version) with the `2.0.0` tag. Confirm that getscaffold.dev opens `/v2/`.

The variable applies when the site is next deployed, and every version tag deploys it. To switch without a release, set the variable and deploy the latest tag again, with `TAG` as its version:

```bash
gh workflow run scaffold-release-docs.yml --ref TAG --repo AlexSkrypnyk/scaffold
```

The tag must hold the versioned documentation site, so use a tag later than `1.10.0`.

## Fix a failed release run

Re-run a canceled or failed job from the **Actions** tab. When the published release already holds the same `install.sh`, a re-run of `Publish Scaffold release` skips the upload and passes.

`Release Scaffold installer` rejects a tag whose `install.sh` has no `SCAFFOLD_VERSION="dev"` line or no `SCAFFOLD_COMMIT=""` line.

## What the tag starts

Pushing the tag starts 4 workflows that publish:

- `Release PHP` signs the checksum file of the PHAR and the PHP script, then attaches all of them to the draft release.
- `Release Scaffold installer` attaches the installer files and publishes the release.
- `Release Scaffold docs` deploys getscaffold.dev to GitHub Pages. The tag supplies the pages of its own major version, and the latest release of the other major version supplies the rest. A major version with pre-releases only supplies the pages of its latest pre-release, and one with no tag is left out. Under **Settings > Environments > github-pages**, keep a `*.*.*` tag rule and delete every branch rule, so a change on `main` can't deploy the site.
- `Release Docker` builds the example Docker image and pushes it to Docker Hub. The optional `DOCKER_IMAGE` repository variable sets the image name, and the workflow falls back to `yournamespace/yourdockerimage` without it.

`Release Node.js`, `Release Shell` and `Release docs` also start, but they skip their jobs in this repository.

`Release Scaffold installer`, defined in `scaffold-release-installer.yml`, runs these steps:

1. Checks that the tag is a version on `main` or on the branch of its major version. Then it writes the tag into the `SCAFFOLD_VERSION="dev"` line of `install.sh` and the tagged commit into the `SCAFFOLD_COMMIT=""` line. The installer downloads the template archive of that commit, so the signed installer always installs the tree it was built from.
2. Pipes the stamped installer into `bash` in an empty directory, so it bootstraps and initializes the template of the tagged commit.
3. Writes `SHA256SUMS`.
4. Fetches the key that keys.openpgp.org has confirmed for the `RELEASE_GPG_KEY_EMAIL` address, and stops unless it's the key in `GPG_PRIVATE_KEY`. Then it signs `SHA256SUMS` as `SHA256SUMS.asc`, with `GPG_PASSPHRASE` when the key has one, and checks the signature with `gpgv` against the keyserver's copy. The 3 values are secrets of the `release` environment.
5. Checks the signature against the pinned fingerprint with `.scaffold/installer/verify-release.sh`, which fetches the key from keys.openpgp.org by that fingerprint.
6. Attests `install.sh` and `SHA256SUMS`, and saves the attestation bundle as `scaffold-installer-TAG.intoto.jsonl`.
7. Waits for the tag's `Release PHP` run, then checks that the tag still points to the commit the assets were built from. It uploads the 4 installer files to the draft and stops when the draft holds an asset that the release runs didn't build. Then it publishes the release and verifies the uploaded copies.
8. For the latest release, checks that `releases/latest/download/install.sh` and getscaffold.dev/install.sh both serve the uploaded installer.

The approval covers only these workflows. Anyone with write access to the repository can publish a GitHub release for an existing tag, and getscaffold.dev/install.sh serves the latest release. Give write access only to people you trust to release.

Steps 1-6 run in the `Build Scaffold installer` job, which reads the repository only. Steps 7-8 run in the `Publish Scaffold release` job, which writes the release. `Release PHP` runs the same key check and signing on its own checksum file.

## Manage the signing key

The `Scaffold Release Signing` key has the fingerprint `86F0 77A2 E806 67D7 CF4A 3320 EDEA F2FC D434 756C` and expires on 2028-11-08. Its public half is on [keys.openpgp.org](https://keys.openpgp.org/search?q=86F077A2E80667D7CF4A3320EDEAF2FCD434756C), confirmed for `alex+scaffold@drevops.com`. The workflows sign with the private half, which they read from the `GPG_PRIVATE_KEY` secret.

### Store the signing key

To publish the key and store its secrets in the `release` environment:

1. Upload the public half to keys.openpgp.org:

   ```bash
   gpg --export 86F077A2E80667D7CF4A3320EDEAF2FCD434756C | curl -T - https://keys.openpgp.org
   ```

2. Open the link that the upload prints, and request verification of `alex+scaffold@drevops.com`. Confirm the address from the email that keys.openpgp.org sends.
3. Create the `release` environment with you as its required reviewer, and let only version tags deploy to it:

   ```bash
   gh api -X PUT repos/AlexSkrypnyk/scaffold/environments/release -F 'deployment_branch_policy[protected_branches]=false' -F 'deployment_branch_policy[custom_branch_policies]=true' -F 'reviewers[][type]=User' -F "reviewers[][id]=$(gh api user --jq .id)"
   gh api -X POST repos/AlexSkrypnyk/scaffold/environments/release/deployment-branch-policies -f name='*.*.*' -f type=tag
   ```

   Every job that uses the environment waits until a reviewer approves it. A job reads the environment's secrets only when it runs from a version tag. Without this policy, a collaborator with write access can push a branch whose workflow uses the environment and read the signing key. The `tags` ruleset lets only the Maintain and Admin roles create, move or delete tags.

   Check under **Settings > Environments > release** that `*.*.*` is the only rule, because a rule such as `*` lets every tag deploy.

4. Store the private key as `GPG_PRIVATE_KEY`:

   ```bash
   gpg --armor --export-secret-keys 86F077A2E80667D7CF4A3320EDEAF2FCD434756C | gh secret set GPG_PRIVATE_KEY --env release --repo AlexSkrypnyk/scaffold
   ```

5. Store the confirmed address as `RELEASE_GPG_KEY_EMAIL`, and the passphrase as `GPG_PASSPHRASE`. Each command prompts for its value:

   ```bash
   gh secret set RELEASE_GPG_KEY_EMAIL --env release --repo AlexSkrypnyk/scaffold
   gh secret set GPG_PASSPHRASE --env release --repo AlexSkrypnyk/scaffold
   ```

### Extend the signing key

Extend the key before it expires. The fingerprint stays the same, so `verify-release.sh` needs no change.

To extend the key by 2 years:

1. Set the new expiry date:

   ```bash
   gpg --quick-set-expire 86F077A2E80667D7CF4A3320EDEAF2FCD434756C 2y
   ```

2. Upload the extended public half to keys.openpgp.org:

   ```bash
   gpg --export 86F077A2E80667D7CF4A3320EDEAF2FCD434756C | curl -T - https://keys.openpgp.org
   ```

3. Store the extended private key again. `GPG_PRIVATE_KEY` still holds the copy with the old expiry date:

   ```bash
   gpg --armor --export-secret-keys 86F077A2E80667D7CF4A3320EDEAF2FCD434756C | gh secret set GPG_PRIVATE_KEY --env release --repo AlexSkrypnyk/scaffold
   ```

4. Update the expiry date in [Manage the signing key](#manage-the-signing-key).

### Replace the signing key

To replace the key with a new one:

1. Create the new key as a primary key that signs, with no signing subkey. `verify-release.sh` checks the fingerprint of the key that made the signature, so a signature from a subkey fails.
2. Publish the new key and store its secrets with the steps in [Store the signing key](#store-the-signing-key). Put the new key's fingerprint in place of `86F077A2E80667D7CF4A3320EDEAF2FCD434756C` before you run them. keys.openpgp.org links the address to the newly confirmed key, and releases stop until both secrets hold that key.
3. Put the new fingerprint in `.scaffold/installer/verify-release.sh`, in the GPG step of "Verify the install script" in `README.md` and `.scaffold/docs/content/README.mdx`, and in [Manage the signing key](#manage-the-signing-key).
4. Add a note about the new key to the release notes of the next version.

## Store the Docker Hub credentials

`Release Docker` reads `DOCKER_USER` and `DOCKER_PASS` from the `release` environment, which only version tags can deploy to. The canary push of `Test Docker` reads them from the `canary` environment, which only `main` can deploy to. A workflow on a pull request or another branch can't read them. A workflow on `main` can, so require an approving review for pull requests into `main` when collaborators you don't trust with the credentials have write access.

To set up the credentials:

1. Create the `release` environment, as step 3 of [Store the signing key](#store-the-signing-key) describes.
2. Create the `canary` environment, and let only `main` deploy to it:

   ```bash
   gh api -X PUT repos/AlexSkrypnyk/scaffold/environments/canary -F 'deployment_branch_policy[protected_branches]=false' -F 'deployment_branch_policy[custom_branch_policies]=true'
   gh api -X POST repos/AlexSkrypnyk/scaffold/environments/canary/deployment-branch-policies -f name=main -f type=branch
   ```

3. Store the Docker Hub username and access token in both environments. Each command prompts for its value:

   ```bash
   gh secret set DOCKER_USER --env release --repo AlexSkrypnyk/scaffold
   gh secret set DOCKER_PASS --env release --repo AlexSkrypnyk/scaffold
   gh secret set DOCKER_USER --env canary --repo AlexSkrypnyk/scaffold
   gh secret set DOCKER_PASS --env canary --repo AlexSkrypnyk/scaffold
   ```

4. Delete every other copy of the credentials, as repository secrets or in another environment. A job that uses an environment also reads repository secrets, so the policies protect the credentials only after the other copies are gone. For the repository secrets, run:

   ```bash
   gh secret delete DOCKER_USER --repo AlexSkrypnyk/scaffold
   gh secret delete DOCKER_PASS --repo AlexSkrypnyk/scaffold
   ```
