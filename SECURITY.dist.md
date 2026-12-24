# Security policy

This page is for anyone who finds a security issue in this project or wants to check that a release came from it.

## Supported versions

Security fixes go into the latest release only. Before you report an issue, confirm that it affects the latest release or `main`.

## Report a vulnerability

Report a vulnerability privately, so it stays hidden until a fix is out. Use either channel:

- Open a [private security advisory](https://github.com/yournamespace/yourproject/security/advisories/new). The same form opens from **Report a vulnerability** on the repository's **Security** tab.
- Email yourproject@yournamespace.com.

Keep the details out of public issues, pull requests and discussions.

Include the following in your report:

- The affected version, or the commit on `main`
- What an attacker can do with the issue
- The steps to reproduce it, with a proof of concept when you have one
- Any fix or workaround you know of

## What happens after you report

We reply to every report within 14 days. When we confirm the issue, we agree a disclosure date with you and prepare the fix in a private fork.

We disclose the issue in a GitHub security advisory, published with the release that fixes it. The advisory credits you unless you ask to stay anonymous, and it carries a CVE identifier when the issue needs one.

[//]: # (#;< RELEASE_SIGNING)
## How releases are signed

Each release asset comes with a `.sha256` file that holds its SHA-256 checksum, and a `.sha256.asc` file that holds a GPG signature of that checksum file. The release workflow signs with the maintainers' key. The public half of that key is on [keys.openpgp.org](https://keys.openpgp.org), under the project's signing address SIGNING_ADDRESS:

```mermaid
sequenceDiagram
    participant M as Maintainers
    participant K as keys.openpgp.org
    participant W as Release workflow
    participant V as You
    M->>K: Upload the public key and confirm SIGNING_ADDRESS
    W->>K: Fetch the key confirmed for SIGNING_ADDRESS
    W->>W: Stop unless it is the signing key
    W->>V: Publish the asset, .sha256 and .sha256.asc
    V->>K: Fetch the key confirmed for SIGNING_ADDRESS
    V->>V: Check the signature, then the checksum
```

keys.openpgp.org publishes an address on a key only after the address owner confirms it from that mailbox. When you fetch the key by the address, you get the key the maintainers confirmed. A signature that checks against that key shows that the maintainers' release workflow signed the checksums, and a matching checksum shows that the asset is the one it signed.

[//]: # (#;> RELEASE_SIGNING)
[//]: # (#;< PHP_RELEASE)
## Verify a PHP release asset

Each release carries a SHA-256 checksum file, its signature and a build provenance attestation for the PHP asset. The attestation shows that this repository's release workflow built the asset. To verify a downloaded asset:

1. From the release page, download the asset and `yourproject-php-TAG.sha256`.
2. Check the checksum:

   ```bash
   sha256sum --check --ignore-missing yourproject-php-TAG.sha256
   ```

   On macOS, run `shasum -a 256 --check --ignore-missing yourproject-php-TAG.sha256` instead.

3. Download `yourproject-php-TAG.sha256.asc`. Check the signature against the key that keys.openpgp.org has confirmed for SIGNING_ADDRESS:

   ```bash
   curl -fsSL https://keys.openpgp.org/vks/v1/by-email/SIGNING_ADDRESS | gpg --dearmor > release-key.gpg
   gpgv --keyring ./release-key.gpg yourproject-php-TAG.sha256.asc yourproject-php-TAG.sha256
   ```

   `gpgv` trusts only the key in `release-key.gpg`, so a signature by any other key fails.

4. Check the attestation with [GitHub CLI](https://cli.github.com/). It passes only for a file that the release workflow built from the release's tag:

   ```bash
   gh attestation verify ASSET --repo yournamespace/yourproject --cert-identity-regex '^https://github\.com/(?i:yournamespace/yourproject)/\.github/workflows/release-php\.yml@refs/tags/\QTAG\E$'
   ```

Replace `TAG` with the release's tag and `ASSET` with the downloaded filename. The attestation names the repository with its exact case, so `(?i:...)` matches the repository in any case. `\Q...\E` matches the tag literally. A release of a private repository carries no attestation, so skip step 4 for it.

[//]: # (#;> PHP_RELEASE)
[//]: # (#;< NODEJS)
## Verify a Node.js release

Each release carries a SHA-256 checksum file, its signature and a build provenance attestation for `nodejs-script`. To verify a downloaded script:

1. From the release page, download `nodejs-script` and `yourproject-nodejs-TAG.sha256`.
2. Check the checksum:

   ```bash
   sha256sum --check yourproject-nodejs-TAG.sha256
   ```

   On macOS, run `shasum -a 256 --check yourproject-nodejs-TAG.sha256` instead.

3. Download `yourproject-nodejs-TAG.sha256.asc`. Check the signature against the key that keys.openpgp.org has confirmed for SIGNING_ADDRESS:

   ```bash
   curl -fsSL https://keys.openpgp.org/vks/v1/by-email/SIGNING_ADDRESS | gpg --dearmor > release-key.gpg
   gpgv --keyring ./release-key.gpg yourproject-nodejs-TAG.sha256.asc yourproject-nodejs-TAG.sha256
   ```

   `gpgv` trusts only the key in `release-key.gpg`, so a signature by any other key fails.

4. Check the attestation with [GitHub CLI](https://cli.github.com/). It passes only for a file that the release workflow built from the release's tag:

   ```bash
   gh attestation verify nodejs-script --repo yournamespace/yourproject --cert-identity-regex '^https://github\.com/(?i:yournamespace/yourproject)/\.github/workflows/release-nodejs\.yml@refs/tags/\QTAG\E$'
   ```

Replace `TAG` with the release's tag. The attestation names the repository with its exact case, so `(?i:...)` matches the repository in any case. `\Q...\E` matches the tag literally. A release of a private repository carries no attestation, so skip step 4 for it. To check the npm package, run `npm audit signatures` in a project that installs it.

[//]: # (#;> NODEJS)
[//]: # (#;< SHELL)
## Verify a Shell release

Each release carries a SHA-256 checksum file, its signature and a build provenance attestation for `shell-command.sh`. To verify a downloaded script:

1. From the release page, download `shell-command.sh` and `yourproject-shell-TAG.sha256`.
2. Check the checksum:

   ```bash
   sha256sum --check yourproject-shell-TAG.sha256
   ```

   On macOS, run `shasum -a 256 --check yourproject-shell-TAG.sha256` instead.

3. Download `yourproject-shell-TAG.sha256.asc`. Check the signature against the key that keys.openpgp.org has confirmed for SIGNING_ADDRESS:

   ```bash
   curl -fsSL https://keys.openpgp.org/vks/v1/by-email/SIGNING_ADDRESS | gpg --dearmor > release-key.gpg
   gpgv --keyring ./release-key.gpg yourproject-shell-TAG.sha256.asc yourproject-shell-TAG.sha256
   ```

   `gpgv` trusts only the key in `release-key.gpg`, so a signature by any other key fails.

4. Check the attestation with [GitHub CLI](https://cli.github.com/). It passes only for a file that the release workflow built from the release's tag:

   ```bash
   gh attestation verify shell-command.sh --repo yournamespace/yourproject --cert-identity-regex '^https://github\.com/(?i:yournamespace/yourproject)/\.github/workflows/release-shell\.yml@refs/tags/\QTAG\E$'
   ```

Replace `TAG` with the release's tag. The attestation names the repository with its exact case, so `(?i:...)` matches the repository in any case. `\Q...\E` matches the tag literally. A release of a private repository carries no attestation, so skip step 4 for it.

[//]: # (#;> SHELL)
[//]: # (#;< DOCKER)
## Verify a Docker image

Each release image published from a public repository carries a build provenance attestation. Check it with [GitHub CLI](https://cli.github.com/). The check passes only for an image that `release-docker.yml` built from the release's tag:

```bash
gh attestation verify oci://yournamespace/yourdockerimage:TAG --repo yournamespace/yourproject --cert-identity-regex '^https://github\.com/(?i:yournamespace/yourproject)/\.github/workflows/release-docker\.yml@refs/tags/\QTAG\E$'
```

Replace `TAG` with the release's version tag, such as `1.2.3`, which is also the image tag. The `latest` and `canary` tags have no release tag to check against, so verify a version-tagged image. The attestation names the repository with its exact case, so `(?i:...)` matches the repository in any case. `\Q...\E` matches the tag literally. When the `DOCKER_IMAGE` repository variable sets another image name, replace the image name with it too.
[//]: # (#;< REGISTRY_DOCKERHUB)
A name without a registry resolves to Docker Hub.
[//]: # (#;> REGISTRY_DOCKERHUB)

[//]: # (#;> DOCKER)
