# Releasing

Follow this guide to release a new version of this project. It's for maintainers with write access to the repository. It covers what a release publishes, the setup each release workflow needs and the steps to publish a version. To change the code, follow [`CONTRIBUTING.md`](CONTRIBUTING.md).

To change how this project releases, follow [Change the release process](#change-the-release-process).

## What a release publishes

A version tag is 3 numbers with an optional suffix, such as `1.2.3` or `1.2.3-rc.1`, with no `v`. A version tag starts the release workflows. Each workflow that publishes to the release or to a registry checks the tag before it builds anything. It stops when the tag doesn't match the version format or the tagged commit is on neither `main` nor the branch of its major version, such as `1.x` for `1.4.1`. Before you release from such a branch, confirm that the ruleset of `main` covers it too. The `default-branch` ruleset of [GitHub repository setup](https://getscaffold.dev/github) does.

[//]: # (#;< RELEASEDRAFTER)
The `Draft release notes` workflow keeps a draft release, with notes for every pull request merged into `main` and every commit pushed to it without one.

[//]: # (#;> RELEASEDRAFTER)
In asset names, `TAG` is the version tag. A `.sha256` file holds the checksum of an asset, and an `.intoto.jsonl` file holds its build attestation: a signed record of the workflow run that built it. A release of a private repository carries no `.intoto.jsonl` file, because GitHub offers attestations for private repositories only on GitHub Enterprise Cloud. [`SECURITY.md`](SECURITY.md) shows how to verify an asset with both files.

Before the first release, check the install commands in [`README.md`](README.md). Claim each npm scope, Packagist vendor and image registry account that they name, or remove the command. Anyone can register an unclaimed name and publish their own code under it.

[//]: # (#;< RELEASE_APPROVAL)
### Release approval

Each release workflow publishes from a job that uses the `release` environment. When the environment has a required reviewer, that job waits until the reviewer approves it, so a pushed tag publishes nothing by itself. Only version tags can deploy to the environment, and only its jobs read its secrets.

The approval covers only the release workflows. Anyone with write access to the repository can publish a GitHub release for an existing tag, so give write access only to people you trust to release.

To create the environment, run the following command in the project's root directory:

```bash
curl -fsSL https://getscaffold.dev/install.sh | bash -s -- github
```

The command needs [GitHub CLI](https://cli.github.com) and a GitHub token in `SCAFFOLD_GITHUB_TOKEN`. It applies every section of [GitHub repository setup](https://getscaffold.dev/github), including the `tags` ruleset, which lets only the Maintain and Admin roles create, move or delete tags. When the environment has no reviewers, the command makes the token's user its reviewer. To pick the reviewers, add `--github-release-reviewers=LOGIN1,LOGIN2` to the command. Any option turns off the prompts, so the command also deletes the labels that aren't in its list. To keep them, add `--no-github-labels-prune` too.

Confirm that the output has a `Release environment: created`, `updated` or `unchanged` line before you store a secret in the environment. An environment with deployment rules from before keeps them. Under **Settings > Environments > release**, add a `*.*.*` tag rule when no rule matches your version tags. Then delete every branch rule and every tag rule that matches more than your version tags, such as `*`. Then check that **Required reviewers** lists at least 1 maintainer.

A job reads the environment's secrets only when it runs from a version tag. Without this policy, a collaborator with write access can push a branch whose workflow uses the environment and read its secrets.

GitHub offers required reviewers on a private repository only on GitHub Enterprise. On a private repository, the command adds reviewers only from `--github-release-reviewers`, so pass it on GitHub Enterprise. Without a required reviewer, a pushed version tag publishes without approval.

[//]: # (#;> RELEASE_APPROVAL)
[//]: # (#;< RELEASE_SIGNING)
### Release signing

The release workflows sign every release asset, so anyone can confirm that a download comes from this project's maintainers. Each workflow writes the asset's SHA-256 checksum to a `.sha256` file, then signs that file with the project's GPG key as a `.sha256.asc` file. The public half of the key lives on [keys.openpgp.org](https://keys.openpgp.org) under the project's signing address, and verifiers fetch it from there:

```mermaid
sequenceDiagram
    participant M as Maintainer
    participant K as keys.openpgp.org
    participant W as Release workflow
    participant V as Verifier
    M->>M: Create a key for the signing address
    M->>K: Upload the public key
    K-->>M: Email a confirmation link to the address
    M->>K: Confirm the address
    M->>W: Store the private key and the address as secrets
    W->>W: Write the asset's .sha256 file
    W->>K: Fetch the key confirmed for the address
    W->>W: Stop unless it is the stored private key
    W->>W: Sign the .sha256 file as .sha256.asc
    W->>V: Publish the asset, .sha256 and .sha256.asc
    V->>K: Fetch the key confirmed for the address
    V->>V: Check the signature, then the checksum
```

keys.openpgp.org publishes an address on a key only after the address owner confirms it from that mailbox. A verifier who fetches the key by the address gets the key the maintainers confirmed. Someone who changes the repository's secrets can't replace that key without access to the mailbox.

The release workflows stop until signing is set up. keys.openpgp.org links each address to 1 key, so give each project its own signing address. Create a dedicated mailbox, or use plus addressing where your mail provider supports it, such as `you+yourproject@example.com`.

To set up signing:

1. Create a signing key for the address. `gpg` asks for a passphrase and prints the key's fingerprint:

   ```bash
   gpg --quick-generate-key "yourproject releases <SIGNING_ADDRESS>" ed25519 sign 2y
   ```

2. Upload the public key to keys.openpgp.org:

   ```bash
   gpg --export KEY_FINGERPRINT | curl -T - https://keys.openpgp.org
   ```

3. Open the link that the upload prints, and request verification of the address. Confirm it from the email that keys.openpgp.org sends.
4. Create the `release` environment, as [Release approval](#release-approval) describes.
5. Store the private key, the signing address and the passphrase. The last 2 commands prompt for their values:

   ```bash
   gpg --armor --export-secret-keys KEY_FINGERPRINT | gh secret set GPG_PRIVATE_KEY --env release --repo yournamespace/yourproject
   gh secret set RELEASE_GPG_KEY_EMAIL --env release --repo yournamespace/yourproject
   gh secret set GPG_PASSPHRASE --env release --repo yournamespace/yourproject
   ```

6. In [`SECURITY.md`](SECURITY.md), replace `SIGNING_ADDRESS` with the signing address, so verifiers fetch the key by an address that the secrets can't change.

Replace `SIGNING_ADDRESS` with the project's signing address and `KEY_FINGERPRINT` with the fingerprint from step 1. Export only that key into `GPG_PRIVATE_KEY`, because the workflows stop on a secret that holds more than 1 key.

The key expires after 2 years. Before then, extend it with `gpg --quick-set-expire KEY_FINGERPRINT 2y`, upload it again as in step 2 and store it again as in step 5.

[//]: # (#;> RELEASE_SIGNING)
[//]: # (#;< PHP_RELEASE)
### PHP release asset

[//]: # (#;> PHP_RELEASE)
[//]: # (#;< PHP_PHAR)
`Release PHP` builds `php-command.phar` and attaches it to the release. Its checksum and attestation go in `yourproject-php-TAG.sha256` and `yourproject-php-TAG.intoto.jsonl`.

[//]: # (#;> PHP_PHAR)
[//]: # (#;< PHP_SCRIPT)
`Release PHP` attaches `php-script` to the release. Its checksum and attestation go in `yourproject-php-TAG.sha256` and `yourproject-php-TAG.intoto.jsonl`.

[//]: # (#;> PHP_SCRIPT)
[//]: # (#;< PHP_RELEASE)
[//]: # (#;< !NODEJS)
[//]: # (#;< !SHELL)
Then the workflow publishes the release.

[//]: # (#;> !SHELL)
[//]: # (#;> !NODEJS)
[//]: # (#;> PHP_RELEASE)
[//]: # (#;< SHELL)
### Shell release asset

`Release Shell` attaches `shell-command.sh` to the release. Its checksum and attestation go in `yourproject-shell-TAG.sha256` and `yourproject-shell-TAG.intoto.jsonl`.

[//]: # (#;< !NODEJS)
Then the workflow publishes the release.

[//]: # (#;> !NODEJS)
[//]: # (#;> SHELL)
[//]: # (#;< NODEJS)
### npm package

`Release Node.js` publishes the package to npm and attaches `nodejs-script` to the release. Its checksum and attestation go in `yourproject-nodejs-TAG.sha256` and `yourproject-nodejs-TAG.intoto.jsonl`. Then the workflow publishes the release.

The workflow publishes through npm [trusted publishing](https://docs.npmjs.com/trusted-publishers), so you store no npm token in the repository. npm accepts the workflow only after the package exists on npm and names `release-nodejs.yml` as its trusted publisher. To release on GitHub only, set `"private": true` in `package.json` and skip this setup. The workflow then skips npm and still publishes the GitHub release.

To set up trusted publishing before the first release:

1. Check that `repository` in `package.json` points to this GitHub repository. npm compares it with the repository that runs the workflow.
2. From your machine, publish the version that `package.json` holds. The workflow publishes every later version:

   ```bash
[//]: # (#;< TYPESCRIPT)
   npm install
   npm run build
[//]: # (#;> TYPESCRIPT)
   npm publish --access public
   ```

3. On [npmjs.com](https://www.npmjs.com/), open the package's **Settings** and add a trusted publisher for **GitHub Actions**. Enter the repository's owner and name, `release-nodejs.yml` as the workflow filename and `release` as the environment name. Without the environment name, npm also accepts a workflow that skips the [release approval](#release-approval).
4. Under **Allowed actions**, allow direct publishing with `npm publish`. The workflow runs `npm publish`, and a new trusted publisher allows only `npm stage publish` by default.

[//]: # (#;> NODEJS)
[//]: # (#;< DOCKER)
### Docker image

[//]: # (#;< REGISTRY_GHCR)
`Release Docker` pushes the `yournamespace/yourdockerimage` image to GitHub Container Registry, tagged with the version. The highest version also gets `latest`. The workflow signs in with its `GITHUB_TOKEN`, so it needs no secrets.

The release approval covers only `Release Docker`. Anyone with write access to the repository can push a workflow that overwrites an image tag with its own `GITHUB_TOKEN`. To confirm that `Release Docker` built an image, check its attestation as [`SECURITY.md`](SECURITY.md) shows.

GitHub creates the package as private on its first push. To let anyone pull the image, open the package from the **Packages** list on the repository page. Then change its visibility to public under **Package settings**.

[//]: # (#;> REGISTRY_GHCR)
[//]: # (#;< REGISTRY_DOCKERHUB)
`Release Docker` pushes the `yournamespace/yourdockerimage` image to Docker Hub, tagged with the version. The highest version also gets `latest`.

Both workflows sign in to Docker Hub with the `DOCKER_USER` and `DOCKER_PASS` secrets. `Release Docker` reads them from the `release` environment, which only version tags can deploy to. The canary push of `Test Docker` reads them from the `canary` environment, which only `main` can deploy to. A workflow on a pull request or another branch can't read them. A workflow on `main` can, so require an approving review for pull requests into `main` when collaborators you don't trust with the credentials have write access.

To store the credentials:

1. Create both environments. In the project's root directory, run the following command:

   ```bash
   curl -fsSL https://getscaffold.dev/install.sh | bash -s -- github
   ```

   It creates the `release` environment as [Release approval](#release-approval) describes. Confirm that the output also has a `Canary environment: created`, `updated` or `unchanged` line. Then check under **Settings > Environments > canary** for a `main` branch rule, and add it when it's missing. Then delete every other rule, because it lets another branch read the credentials.

2. Store your Docker Hub username and a Docker Hub access token in both environments. Each command prompts for its value:

   ```bash
   gh secret set DOCKER_USER --env release --repo yournamespace/yourproject
   gh secret set DOCKER_PASS --env release --repo yournamespace/yourproject
   gh secret set DOCKER_USER --env canary --repo yournamespace/yourproject
   gh secret set DOCKER_PASS --env canary --repo yournamespace/yourproject
   ```

3. Delete every other copy of `DOCKER_USER` and `DOCKER_PASS`, as repository secrets or in another environment. A job that uses an environment also reads repository secrets, so the policies protect the credentials only after the other copies are gone.

[//]: # (#;> REGISTRY_DOCKERHUB)
To publish to another image name, set the `DOCKER_IMAGE` repository variable on the **Variables** tab of **Settings > Secrets and variables > Actions**.
[//]: # (#;< REGISTRY_GHCR)
Start the value with `ghcr.io/` and the repository owner, such as `ghcr.io/yournamespace/other-image`, because `GITHUB_TOKEN` pushes only to the owner's packages.
[//]: # (#;> REGISTRY_GHCR)

[//]: # (#;> DOCKER)
[//]: # (#;< DOCS)
### Documentation site

`Release docs` deploys the documentation site to GitHub Pages. The deploy fails until GitHub Pages accepts a deploy from a tag.

To accept deploys from a tag:

1. In **Settings > Pages**, set **Source** to **GitHub Actions**.
2. In **Settings > Environments > github-pages**, add a deployment rule with the **Tag** ref type and the `*` name pattern.
3. Delete the `main` branch rule, so a change on `main` can't deploy the site without a tag.

[//]: # (#;> DOCS)
[//]: # (#;< TEST_MATRIX)
## Test before a release

Pull requests and pushes run 1 main job per language, on its latest version and `ubuntu-latest`. The jobs for the other versions and operating systems run before a release.

To run every job:

1. Create a release branch named after the version from an up-to-date `main`, and push it:

   ```bash
   git switch main
   git pull
   git switch -c release/1.2.3
   git push -u origin release/1.2.3
   ```

2. On the **Actions** tab, open each of the following workflows. Click **Run workflow**, select the release branch and start the run:

[//]: # (#;< PHP)
   - `Test PHP`
[//]: # (#;> PHP)
[//]: # (#;< NODEJS)
   - `Test Node.js`
[//]: # (#;> NODEJS)
[//]: # (#;< SHELL)
   - `Test shell`
[//]: # (#;> SHELL)

3. Confirm that every job passes.
4. If a job fails, commit the fixes to the release branch and open 1 pull request from it into `main`. Each push to that pull request runs every job again. Merge it only after every job passes, because the `main` ruleset requires only the main jobs.

Hold every other merge into `main` until you push the version tag, so the release holds the code you tested. To release from a version branch, such as `1.x`, use that branch in place of `main`.

[//]: # (#;> TEST_MATRIX)
## Release a version

[//]: # (#;< TEST_MATRIX)
Before you start, run every test job, as [Test before a release](#test-before-a-release) describes.

[//]: # (#;> TEST_MATRIX)
[//]: # (#;< NODEJS)
A release of this project starts on your machine, with `npm version`. Follow 2 rules for every release:

- Release only by pushing the tag. `Release Node.js` stops on a published release, so clicking **Publish release** on the draft leaves the release without its assets.
- Push 1 version tag at a time. `Release Node.js` publishes 1 tag at a time, and each newly waiting run cancels the run that waited before it.

Before the first release, set up [release signing](#release-signing). To release a version:

1. On an up-to-date `main` with no uncommitted changes, set the version:

   ```bash
   npm version 1.2.3
   ```

   `npm version` sets the version in `package.json`, commits the change and tags the commit `1.2.3`. The project's `.npmrc` sets the commit message to `Released 1.2.3.` and drops the `v` from the tag.

2. Push the commit:

   ```bash
   git push origin main
   ```

3. Optional: Edit the notes of the draft release on the repository's **Releases** page.
[//]: # (#;< RELEASEDRAFTER)

   First, on the **Actions** tab, wait until every `Draft release notes` run has finished, because a run replaces the notes.
[//]: # (#;> RELEASEDRAFTER)

4. Push the tag:

   ```bash
   git push origin 1.2.3
   ```

5. On the **Actions** tab, open each release workflow's run for the tag. Approve each run that shows **Review deployments**: click it, select `release` and click **Approve and deploy**.
6. Confirm that every run passes and that everything in [What a release publishes](#what-a-release-publishes) is published. Re-run a canceled or failed run from the **Actions** tab.

To fix an older major version, run the same steps on its version branch, such as `1.x`, in place of `main`. Merge the fix into that branch first, then switch to it with `git switch 1.x` and update it with `git pull`. The release gets a draft and notes of its own, so skip step 3.

To release a pre-release, set a version with a suffix, such as `npm version 1.2.3-rc.1`. `Release Node.js` publishes it under the `next` npm dist-tag and marks its GitHub release as a pre-release.

[//]: # (#;> NODEJS)
[//]: # (#;< !NODEJS)
[//]: # (#;< RELEASE_SIGNING)
A release of this project starts on your machine, with a version tag. Follow 2 rules for every release:

- Release only by pushing the tag. The release workflows stop on a published release, so clicking **Publish release** on the draft leaves the release without its assets.
- Push 1 version tag at a time. Each release workflow handles 1 tag at a time, and each newly waiting run cancels the run that waited before it.

Before the first release, set up [release signing](#release-signing). To release a version:

1. Optional: Edit the notes of the draft release on the repository's **Releases** page.
[//]: # (#;< RELEASEDRAFTER)

   First, on the **Actions** tab, wait until every `Draft release notes` run has finished, because a run replaces the notes.
[//]: # (#;> RELEASEDRAFTER)

2. On an up-to-date `main`, tag the commit and push the tag:

   ```bash
   git tag 1.2.3
   git push origin 1.2.3
   ```

3. On the **Actions** tab, open each release workflow's run for the tag. Approve each run that shows **Review deployments**: click it, select `release` and click **Approve and deploy**.
4. Confirm that every run passes and that everything in [What a release publishes](#what-a-release-publishes) is published. Re-run a canceled or failed run from the **Actions** tab.

To fix an older major version, run the same steps on its version branch, such as `1.x`, in place of `main`. Merge the fix into that branch first, then switch to it with `git switch 1.x` and update it with `git pull`. The release gets a draft and notes of its own, so skip step 1.

To release a pre-release, tag a version with a suffix, such as `1.2.3-rc.1`. Its GitHub release becomes a pre-release.

[//]: # (#;> RELEASE_SIGNING)
[//]: # (#;< !RELEASE_SIGNING)
A release of this project starts on the repository's **Releases** page. Publishing a release creates its tag, and the tag starts the release workflows.

To release a version:

1. On the **Releases** page, click **Edit** on the draft release. Without a draft, click **Draft a new release**.
2. Set the tag to the new version, such as `1.2.3`.
3. Optional: Edit the release notes.
4. Delete any file attached to the draft. This project attaches none, and anyone with write access can add one.
5. Click **Publish release**. GitHub creates the tag.
6. On the **Actions** tab, open each release workflow's run for the tag.
[//]: # (#;< RELEASE_APPROVAL)

   Approve each run that shows **Review deployments**: click it, select `release` and click **Approve and deploy**.
[//]: # (#;> RELEASE_APPROVAL)

   Confirm that every run passes and that everything in [What a release publishes](#what-a-release-publishes) is published.

[//]: # (#;> !RELEASE_SIGNING)
[//]: # (#;> !NODEJS)
## Change the release process

The maintainers decide how this project releases. To change where a release starts or where its assets get built, change the release workflows in `.github/workflows`.

When the process changes, update this guide in the same pull request as the workflow change. Keep these parts of the guide current:

- Where a release starts, and the commands or buttons that start it
- What each workflow publishes, and where
- The secrets and settings each workflow needs
- The checks that confirm a release worked

The [Scaffold release documentation](https://getscaffold.dev/ci/release) explains each release workflow in depth.
