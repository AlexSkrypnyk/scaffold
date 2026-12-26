@@ -34,90 +34,35 @@
 
 GitHub offers required reviewers on a private repository only on GitHub Enterprise. On a private repository, the command adds reviewers only from `--github-release-reviewers`, so pass it on GitHub Enterprise. Without a required reviewer, a pushed version tag publishes without approval.
 
-### Release signing
+### Docker image
 
-The release workflows sign every release asset, so anyone can confirm that a download comes from this project's maintainers. Each workflow writes the asset's SHA-256 checksum to a `.sha256` file, then signs that file with the project's GPG key as a `.sha256.asc` file. The public half of the key lives on [keys.openpgp.org](https://keys.openpgp.org) under the project's signing address, and verifiers fetch it from there:
+`Release Docker` pushes the `yodashut/force-crystal` image to Docker Hub, tagged with the version. The highest version also gets `latest`.
 
-```mermaid
-sequenceDiagram
-    participant M as Maintainer
-    participant K as keys.openpgp.org
-    participant W as Release workflow
-    participant V as Verifier
-    M->>M: Create a key for the signing address
-    M->>K: Upload the public key
-    K-->>M: Email a confirmation link to the address
-    M->>K: Confirm the address
-    M->>W: Store the private key and the address as secrets
-    W->>W: Write the asset's .sha256 file
-    W->>K: Fetch the key confirmed for the address
-    W->>W: Stop unless it is the stored private key
-    W->>W: Sign the .sha256 file as .sha256.asc
-    W->>V: Publish the asset, .sha256 and .sha256.asc
-    V->>K: Fetch the key confirmed for the address
-    V->>V: Check the signature, then the checksum
-```
+Both workflows sign in to Docker Hub with the `DOCKER_USER` and `DOCKER_PASS` secrets. `Release Docker` reads them from the `release` environment, which only version tags can deploy to. The canary push of `Test Docker` reads them from the `canary` environment, which only `main` can deploy to. A workflow on a pull request or another branch can't read them. A workflow on `main` can, so require an approving review for pull requests into `main` when collaborators you don't trust with the credentials have write access.
 
-keys.openpgp.org publishes an address on a key only after the address owner confirms it from that mailbox. A verifier who fetches the key by the address gets the key the maintainers confirmed. Someone who changes the repository's secrets can't replace that key without access to the mailbox.
+To store the credentials:
 
-The release workflows stop until signing is set up. keys.openpgp.org links each address to 1 key, so give each project its own signing address. Create a dedicated mailbox, or use plus addressing where your mail provider supports it, such as `you+force-crystal@example.com`.
+1. Create both environments. In the project's root directory, run the following command:
 
-To set up signing:
-
-1. Create a signing key for the address. `gpg` asks for a passphrase and prints the key's fingerprint:
-
    ```bash
-   gpg --quick-generate-key "force-crystal releases <SIGNING_ADDRESS>" ed25519 sign 2y
+   curl -fsSL https://getscaffold.dev/install.sh | bash -s -- github
    ```
 
-2. Upload the public key to keys.openpgp.org:
+   It creates the `release` environment as [Release approval](#release-approval) describes. Confirm that the output also has a `Canary environment: created`, `updated` or `unchanged` line. Then check under **Settings > Environments > canary** for a `main` branch rule, and add it when it's missing. Then delete every other rule, because it lets another branch read the credentials.
 
-   ```bash
-   gpg --export KEY_FINGERPRINT | curl -T - https://keys.openpgp.org
-   ```
+2. Store your Docker Hub username and a Docker Hub access token in both environments. Each command prompts for its value:
 
-3. Open the link that the upload prints, and request verification of the address. Confirm it from the email that keys.openpgp.org sends.
-4. Create the `release` environment, as [Release approval](#release-approval) describes.
-5. Store the private key, the signing address and the passphrase. The last 2 commands prompt for their values:
-
    ```bash
-   gpg --armor --export-secret-keys KEY_FINGERPRINT | gh secret set GPG_PRIVATE_KEY --env release --repo yodashut/force-crystal
-   gh secret set RELEASE_GPG_KEY_EMAIL --env release --repo yodashut/force-crystal
-   gh secret set GPG_PASSPHRASE --env release --repo yodashut/force-crystal
+   gh secret set DOCKER_USER --env release --repo yodashut/force-crystal
+   gh secret set DOCKER_PASS --env release --repo yodashut/force-crystal
+   gh secret set DOCKER_USER --env canary --repo yodashut/force-crystal
+   gh secret set DOCKER_PASS --env canary --repo yodashut/force-crystal
    ```
 
-6. In [`SECURITY.md`](SECURITY.md), replace `SIGNING_ADDRESS` with the signing address, so verifiers fetch the key by an address that the secrets can't change.
+3. Delete every other copy of `DOCKER_USER` and `DOCKER_PASS`, as repository secrets or in another environment. A job that uses an environment also reads repository secrets, so the policies protect the credentials only after the other copies are gone.
 
-Replace `SIGNING_ADDRESS` with the project's signing address and `KEY_FINGERPRINT` with the fingerprint from step 1. Export only that key into `GPG_PRIVATE_KEY`, because the workflows stop on a secret that holds more than 1 key.
+To publish to another image name, set the `DOCKER_IMAGE` repository variable on the **Variables** tab of **Settings > Secrets and variables > Actions**.
 
-The key expires after 2 years. Before then, extend it with `gpg --quick-set-expire KEY_FINGERPRINT 2y`, upload it again as in step 2 and store it again as in step 5.
-
-### PHP release asset
-
-`Release PHP` builds `force-crystal.phar` and attaches it to the release. Its checksum and attestation go in `force-crystal-php-TAG.sha256` and `force-crystal-php-TAG.intoto.jsonl`.
-
-### Shell release asset
-
-`Release Shell` attaches `force-crystal.sh` to the release. Its checksum and attestation go in `force-crystal-shell-TAG.sha256` and `force-crystal-shell-TAG.intoto.jsonl`.
-
-### npm package
-
-`Release Node.js` publishes the package to npm and attaches `nodejs-script` to the release. Its checksum and attestation go in `force-crystal-nodejs-TAG.sha256` and `force-crystal-nodejs-TAG.intoto.jsonl`. Then the workflow publishes the release.
-
-The workflow publishes through npm [trusted publishing](https://docs.npmjs.com/trusted-publishers), so you store no npm token in the repository. npm accepts the workflow only after the package exists on npm and names `release-nodejs.yml` as its trusted publisher. To release on GitHub only, set `"private": true` in `package.json` and skip this setup. The workflow then skips npm and still publishes the GitHub release.
-
-To set up trusted publishing before the first release:
-
-1. Check that `repository` in `package.json` points to this GitHub repository. npm compares it with the repository that runs the workflow.
-2. From your machine, publish the version that `package.json` holds. The workflow publishes every later version:
-
-   ```bash
-   npm publish --access public
-   ```
-
-3. On [npmjs.com](https://www.npmjs.com/), open the package's **Settings** and add a trusted publisher for **GitHub Actions**. Enter the repository's owner and name, `release-nodejs.yml` as the workflow filename and `release` as the environment name. Without the environment name, npm also accepts a workflow that skips the [release approval](#release-approval).
-4. Under **Allowed actions**, allow direct publishing with `npm publish`. The workflow runs `npm publish`, and a new trusted publisher allows only `npm stage publish` by default.
-
 ### Documentation site
 
 `Release docs` deploys the documentation site to GitHub Pages. The deploy fails until GitHub Pages accepts a deploy from a tag.
@@ -128,73 +73,22 @@
 2. In **Settings > Environments > github-pages**, add a deployment rule with the **Tag** ref type and the `*` name pattern.
 3. Delete the `main` branch rule, so a change on `main` can't deploy the site without a tag.
 
-## Test before a release
-
-Pull requests and pushes run 1 main job per language, on its latest version and `ubuntu-__VERSION__`. The jobs for the other versions and operating systems run before a release.
-
-To run every job:
-
-1. Create a release branch named after the version from an up-to-date `main`, and push it:
-
-   ```bash
-   git switch main
-   git pull
-   git switch -c release/__VERSION__
-   git push -u origin release/__VERSION__
-   ```
-
-2. On the **Actions** tab, open each of the following workflows. Click **Run workflow**, select the release branch and start the run:
-
-   - `Test PHP`
-   - `Test Node.js`
-   - `Test shell`
-
-3. Confirm that every job passes.
-4. If a job fails, commit the fixes to the release branch and open 1 pull request from it into `main`. Each push to that pull request runs every job again. Merge it only after every job passes, because the `main` ruleset requires only the main jobs.
-
-Hold every other merge into `main` until you push the version tag, so the release holds the code you tested. To release from a version branch, such as `1.x`, use that branch in place of `main`.
-
 ## Release a version
 
-Before you start, run every test job, as [Test before a release](#test-before-a-release) describes.
+A release of this project starts on the repository's **Releases** page. Publishing a release creates its tag, and the tag starts the release workflows.
 
-A release of this project starts on your machine, with `npm version`. Follow 2 rules for every release:
+To release a version:
 
-- Release only by pushing the tag. `Release Node.js` stops on a published release, so clicking **Publish release** on the draft leaves the release without its assets.
-- Push 1 version tag at a time. `Release Node.js` publishes 1 tag at a time, and each newly waiting run cancels the run that waited before it.
+1. On the **Releases** page, click **Edit** on the draft release. Without a draft, click **Draft a new release**.
+2. Set the tag to the new version, such as `__VERSION__`.
+3. Optional: Edit the release notes.
+4. Delete any file attached to the draft. This project attaches none, and anyone with write access can add one.
+5. Click **Publish release**. GitHub creates the tag.
+6. On the **Actions** tab, open each release workflow's run for the tag.
 
-Before the first release, set up [release signing](#release-signing). To release a version:
+   Approve each run that shows **Review deployments**: click it, select `release` and click **Approve and deploy**.
 
-1. On an up-to-date `main` with no uncommitted changes, set the version:
-
-   ```bash
-   npm version __VERSION__
-   ```
-
-   `npm version` sets the version in `package.json`, commits the change and tags the commit `__VERSION__`. The project's `.npmrc` sets the commit message to `Released __VERSION__.` and drops the `v` from the tag.
-
-2. Push the commit:
-
-   ```bash
-   git push origin main
-   ```
-
-3. Optional: Edit the notes of the draft release on the repository's **Releases** page.
-
-   First, on the **Actions** tab, wait until every `Draft release notes` run has finished, because a run replaces the notes.
-
-4. Push the tag:
-
-   ```bash
-   git push origin __VERSION__
-   ```
-
-5. On the **Actions** tab, open each release workflow's run for the tag. Approve each run that shows **Review deployments**: click it, select `release` and click **Approve and deploy**.
-6. Confirm that every run passes and that everything in [What a release publishes](#what-a-release-publishes) is published. Re-run a canceled or failed run from the **Actions** tab.
-
-To fix an older major version, run the same steps on its version branch, such as `1.x`, in place of `main`. Merge the fix into that branch first, then switch to it with `git switch 1.x` and update it with `git pull`. The release gets a draft and notes of its own, so skip step 3.
-
-To release a pre-release, set a version with a suffix, such as `npm version __VERSION__`. `Release Node.js` publishes it under the `next` npm dist-tag and marks its GitHub release as a pre-release.
+   Confirm that every run passes and that everything in [What a release publishes](#what-a-release-publishes) is published.
 
 ## Change the release process
 
