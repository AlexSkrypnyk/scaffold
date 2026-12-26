@@ -94,30 +94,10 @@
 
 ### PHP release asset
 
-`Release PHP` builds `force-crystal.phar` and attaches it to the release. Its checksum and attestation go in `force-crystal-php-TAG.sha256` and `force-crystal-php-TAG.intoto.jsonl`.
+`Release PHP` builds `star-forge.phar` and attaches it to the release. Its checksum and attestation go in `force-crystal-php-TAG.sha256` and `force-crystal-php-TAG.intoto.jsonl`.
 
-### Shell release asset
+Then the workflow publishes the release.
 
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
@@ -146,8 +126,6 @@
 2. On the **Actions** tab, open each of the following workflows. Click **Run workflow**, select the release branch and start the run:
 
    - `Test PHP`
-   - `Test Node.js`
-   - `Test shell`
 
 3. Confirm that every job passes.
 4. If a job fails, commit the fixes to the release branch and open 1 pull request from it into `main`. Each push to that pull request runs every job again. Merge it only after every job passes, because the `main` ruleset requires only the main jobs.
@@ -158,43 +136,30 @@
 
 Before you start, run every test job, as [Test before a release](#test-before-a-release) describes.
 
-A release of this project starts on your machine, with `npm version`. Follow 2 rules for every release:
+A release of this project starts on your machine, with a version tag. Follow 2 rules for every release:
 
-- Release only by pushing the tag. `Release Node.js` stops on a published release, so clicking **Publish release** on the draft leaves the release without its assets.
-- Push 1 version tag at a time. `Release Node.js` publishes 1 tag at a time, and each newly waiting run cancels the run that waited before it.
+- Release only by pushing the tag. The release workflows stop on a published release, so clicking **Publish release** on the draft leaves the release without its assets.
+- Push 1 version tag at a time. Each release workflow handles 1 tag at a time, and each newly waiting run cancels the run that waited before it.
 
 Before the first release, set up [release signing](#release-signing). To release a version:
 
-1. On an up-to-date `main` with no uncommitted changes, set the version:
+1. Optional: Edit the notes of the draft release on the repository's **Releases** page.
 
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
    First, on the **Actions** tab, wait until every `Draft release notes` run has finished, because a run replaces the notes.
 
-4. Push the tag:
+2. On an up-to-date `main`, tag the commit and push the tag:
 
    ```bash
+   git tag __VERSION__
    git push origin __VERSION__
    ```
 
-5. On the **Actions** tab, open each release workflow's run for the tag. Approve each run that shows **Review deployments**: click it, select `release` and click **Approve and deploy**.
-6. Confirm that every run passes and that everything in [What a release publishes](#what-a-release-publishes) is published. Re-run a canceled or failed run from the **Actions** tab.
+3. On the **Actions** tab, open each release workflow's run for the tag. Approve each run that shows **Review deployments**: click it, select `release` and click **Approve and deploy**.
+4. Confirm that every run passes and that everything in [What a release publishes](#what-a-release-publishes) is published. Re-run a canceled or failed run from the **Actions** tab.
 
-To fix an older major version, run the same steps on its version branch, such as `1.x`, in place of `main`. Merge the fix into that branch first, then switch to it with `git switch 1.x` and update it with `git pull`. The release gets a draft and notes of its own, so skip step 3.
+To fix an older major version, run the same steps on its version branch, such as `1.x`, in place of `main`. Merge the fix into that branch first, then switch to it with `git switch 1.x` and update it with `git pull`. The release gets a draft and notes of its own, so skip step 1.
 
-To release a pre-release, set a version with a suffix, such as `npm version __VERSION__`. `Release Node.js` publishes it under the `next` npm dist-tag and marks its GitHub release as a pre-release.
+To release a pre-release, tag a version with a suffix, such as `__VERSION__`. Its GitHub release becomes a pre-release.
 
 ## Change the release process
 
