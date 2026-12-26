@@ -118,16 +118,6 @@
 3. On [npmjs.com](https://www.npmjs.com/), open the package's **Settings** and add a trusted publisher for **GitHub Actions**. Enter the repository's owner and name, `release-nodejs.yml` as the workflow filename and `release` as the environment name. Without the environment name, npm also accepts a workflow that skips the [release approval](#release-approval).
 4. Under **Allowed actions**, allow direct publishing with `npm publish`. The workflow runs `npm publish`, and a new trusted publisher allows only `npm stage publish` by default.
 
-### Documentation site
-
-`Release docs` deploys the documentation site to GitHub Pages. The deploy fails until GitHub Pages accepts a deploy from a tag.
-
-To accept deploys from a tag:
-
-1. In **Settings > Pages**, set **Source** to **GitHub Actions**.
-2. In **Settings > Environments > github-pages**, add a deployment rule with the **Tag** ref type and the `*` name pattern.
-3. Delete the `main` branch rule, so a change on `main` can't deploy the site without a tag.
-
 ## Test before a release
 
 Pull requests and pushes run 1 main job per language, on its latest version and `ubuntu-__VERSION__`. The jobs for the other versions and operating systems run before a release.
