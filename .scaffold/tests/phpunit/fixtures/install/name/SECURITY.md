@@ -8,7 +8,7 @@
 
 ## Report a vulnerability
 
-Report a vulnerability privately, so it stays hidden until a fix is out. Open a [private security advisory](https://github.com/yodashut/force-crystal/security/advisories/new). The same form opens from **Report a vulnerability** on the repository's **Security** tab.
+Report a vulnerability privately, so it stays hidden until a fix is out. Open a [private security advisory](https://github.com/jeditemple/star-forge/security/advisories/new). The same form opens from **Report a vulnerability** on the repository's **Security** tab.
 
 Keep the details out of public issues, pull requests and discussions.
 
@@ -49,20 +49,20 @@
 
 Each release carries a SHA-256 checksum file, its signature and a build provenance attestation for the PHP asset. The attestation shows that this repository's release workflow built the asset. To verify a downloaded asset:
 
-1. From the release page, download the asset and `force-crystal-php-TAG.sha256`.
+1. From the release page, download the asset and `star-forge-php-TAG.sha256`.
 2. Check the checksum:
 
    ```bash
-   sha256sum --check --ignore-missing force-crystal-php-TAG.sha256
+   sha256sum --check --ignore-missing star-forge-php-TAG.sha256
    ```
 
-   On macOS, run `shasum -a 256 --check --ignore-missing force-crystal-php-TAG.sha256` instead.
+   On macOS, run `shasum -a 256 --check --ignore-missing star-forge-php-TAG.sha256` instead.
 
-3. Download `force-crystal-php-TAG.sha256.asc`. Check the signature against the key that keys.openpgp.org has confirmed for SIGNING_ADDRESS:
+3. Download `star-forge-php-TAG.sha256.asc`. Check the signature against the key that keys.openpgp.org has confirmed for SIGNING_ADDRESS:
 
    ```bash
    curl -fsSL https://keys.openpgp.org/vks/v1/by-email/SIGNING_ADDRESS | gpg --dearmor > release-key.gpg
-   gpgv --keyring ./release-key.gpg force-crystal-php-TAG.sha256.asc force-crystal-php-TAG.sha256
+   gpgv --keyring ./release-key.gpg star-forge-php-TAG.sha256.asc star-forge-php-TAG.sha256
    ```
 
    `gpgv` trusts only the key in `release-key.gpg`, so a signature by any other key fails.
@@ -70,7 +70,7 @@
 4. Check the attestation with [GitHub CLI](https://cli.github.com/). It passes only for a file that the release workflow built from the release's tag:
 
    ```bash
-   gh attestation verify ASSET --repo yodashut/force-crystal --cert-identity-regex '^https://github\.com/(?i:yodashut/force-crystal)/\.github/workflows/release-php\.yml@refs/tags/\QTAG\E$'
+   gh attestation verify ASSET --repo jeditemple/star-forge --cert-identity-regex '^https://github\.com/(?i:jeditemple/star-forge)/\.github/workflows/release-php\.yml@refs/tags/\QTAG\E$'
    ```
 
 Replace `TAG` with the release's tag and `ASSET` with the downloaded filename. The attestation names the repository with its exact case, so `(?i:...)` matches the repository in any case. `\Q...\E` matches the tag literally. A release of a private repository carries no attestation, so skip step 4 for it.
@@ -79,20 +79,20 @@
 
 Each release carries a SHA-256 checksum file, its signature and a build provenance attestation for `nodejs-script`. To verify a downloaded script:
 
-1. From the release page, download `nodejs-script` and `force-crystal-nodejs-TAG.sha256`.
+1. From the release page, download `nodejs-script` and `star-forge-nodejs-TAG.sha256`.
 2. Check the checksum:
 
    ```bash
-   sha256sum --check force-crystal-nodejs-TAG.sha256
+   sha256sum --check star-forge-nodejs-TAG.sha256
    ```
 
-   On macOS, run `shasum -a 256 --check force-crystal-nodejs-TAG.sha256` instead.
+   On macOS, run `shasum -a 256 --check star-forge-nodejs-TAG.sha256` instead.
 
-3. Download `force-crystal-nodejs-TAG.sha256.asc`. Check the signature against the key that keys.openpgp.org has confirmed for SIGNING_ADDRESS:
+3. Download `star-forge-nodejs-TAG.sha256.asc`. Check the signature against the key that keys.openpgp.org has confirmed for SIGNING_ADDRESS:
 
    ```bash
    curl -fsSL https://keys.openpgp.org/vks/v1/by-email/SIGNING_ADDRESS | gpg --dearmor > release-key.gpg
-   gpgv --keyring ./release-key.gpg force-crystal-nodejs-TAG.sha256.asc force-crystal-nodejs-TAG.sha256
+   gpgv --keyring ./release-key.gpg star-forge-nodejs-TAG.sha256.asc star-forge-nodejs-TAG.sha256
    ```
 
    `gpgv` trusts only the key in `release-key.gpg`, so a signature by any other key fails.
@@ -100,7 +100,7 @@
 4. Check the attestation with [GitHub CLI](https://cli.github.com/). It passes only for a file that the release workflow built from the release's tag:
 
    ```bash
-   gh attestation verify nodejs-script --repo yodashut/force-crystal --cert-identity-regex '^https://github\.com/(?i:yodashut/force-crystal)/\.github/workflows/release-nodejs\.yml@refs/tags/\QTAG\E$'
+   gh attestation verify nodejs-script --repo jeditemple/star-forge --cert-identity-regex '^https://github\.com/(?i:jeditemple/star-forge)/\.github/workflows/release-nodejs\.yml@refs/tags/\QTAG\E$'
    ```
 
 Replace `TAG` with the release's tag. The attestation names the repository with its exact case, so `(?i:...)` matches the repository in any case. `\Q...\E` matches the tag literally. A release of a private repository carries no attestation, so skip step 4 for it. To check the npm package, run `npm audit signatures` in a project that installs it.
@@ -107,22 +107,22 @@
 
 ## Verify a Shell release
 
-Each release carries a SHA-256 checksum file, its signature and a build provenance attestation for `force-crystal.sh`. To verify a downloaded script:
+Each release carries a SHA-256 checksum file, its signature and a build provenance attestation for `star-forge.sh`. To verify a downloaded script:
 
-1. From the release page, download `force-crystal.sh` and `force-crystal-shell-TAG.sha256`.
+1. From the release page, download `star-forge.sh` and `star-forge-shell-TAG.sha256`.
 2. Check the checksum:
 
    ```bash
-   sha256sum --check force-crystal-shell-TAG.sha256
+   sha256sum --check star-forge-shell-TAG.sha256
    ```
 
-   On macOS, run `shasum -a 256 --check force-crystal-shell-TAG.sha256` instead.
+   On macOS, run `shasum -a 256 --check star-forge-shell-TAG.sha256` instead.
 
-3. Download `force-crystal-shell-TAG.sha256.asc`. Check the signature against the key that keys.openpgp.org has confirmed for SIGNING_ADDRESS:
+3. Download `star-forge-shell-TAG.sha256.asc`. Check the signature against the key that keys.openpgp.org has confirmed for SIGNING_ADDRESS:
 
    ```bash
    curl -fsSL https://keys.openpgp.org/vks/v1/by-email/SIGNING_ADDRESS | gpg --dearmor > release-key.gpg
-   gpgv --keyring ./release-key.gpg force-crystal-shell-TAG.sha256.asc force-crystal-shell-TAG.sha256
+   gpgv --keyring ./release-key.gpg star-forge-shell-TAG.sha256.asc star-forge-shell-TAG.sha256
    ```
 
    `gpgv` trusts only the key in `release-key.gpg`, so a signature by any other key fails.
@@ -130,7 +130,7 @@
 4. Check the attestation with [GitHub CLI](https://cli.github.com/). It passes only for a file that the release workflow built from the release's tag:
 
    ```bash
-   gh attestation verify force-crystal.sh --repo yodashut/force-crystal --cert-identity-regex '^https://github\.com/(?i:yodashut/force-crystal)/\.github/workflows/release-shell\.yml@refs/tags/\QTAG\E$'
+   gh attestation verify star-forge.sh --repo jeditemple/star-forge --cert-identity-regex '^https://github\.com/(?i:jeditemple/star-forge)/\.github/workflows/release-shell\.yml@refs/tags/\QTAG\E$'
    ```
 
 Replace `TAG` with the release's tag. The attestation names the repository with its exact case, so `(?i:...)` matches the repository in any case. `\Q...\E` matches the tag literally. A release of a private repository carries no attestation, so skip step 4 for it.
