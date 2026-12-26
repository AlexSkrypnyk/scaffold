@@ -92,14 +92,6 @@
 
 The key expires after 2 years. Before then, extend it with `gpg --quick-set-expire KEY_FINGERPRINT 2y`, upload it again as in step 2 and store it again as in step 5.
 
-### PHP release asset
-
-`Release PHP` builds `force-crystal.phar` and attaches it to the release. Its checksum and attestation go in `force-crystal-php-TAG.sha256` and `force-crystal-php-TAG.intoto.jsonl`.
-
-### Shell release asset
-
-`Release Shell` attaches `force-crystal.sh` to the release. Its checksum and attestation go in `force-crystal-shell-TAG.sha256` and `force-crystal-shell-TAG.intoto.jsonl`.
-
 ### npm package
 
 `Release Node.js` publishes the package to npm and attaches `nodejs-script` to the release. Its checksum and attestation go in `force-crystal-nodejs-TAG.sha256` and `force-crystal-nodejs-TAG.intoto.jsonl`. Then the workflow publishes the release.
@@ -145,9 +137,7 @@
 
 2. On the **Actions** tab, open each of the following workflows. Click **Run workflow**, select the release branch and start the run:
 
-   - `Test PHP`
    - `Test Node.js`
-   - `Test shell`
 
 3. Confirm that every job passes.
 4. If a job fails, commit the fixes to the release branch and open 1 pull request from it into `main`. Each push to that pull request runs every job again. Merge it only after every job passes, because the `main` ruleset requires only the main jobs.
