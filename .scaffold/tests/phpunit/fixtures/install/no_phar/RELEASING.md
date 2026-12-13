@@ -85,10 +85,6 @@
 
 The workflow that publishes the release checks every asset on the draft release first. It stops and names the asset when the draft holds an asset that the tag's release workflows didn't build, or lacks one they built. It also stops when a built asset differs from the built file, when a `.sha256.asc` signature doesn't verify, or when an asset doesn't match its signed checksum.
 
-### PHP release asset
-
-`Release PHP` builds `force-crystal.phar` and attaches it to the release. Its checksum and attestation go in `force-crystal-php-TAG.sha256` and `force-crystal-php-TAG.intoto.jsonl`.
-
 ### npm package
 
 `Release Node.js` publishes the package to npm and attaches `nodejs-script` to the release. Its checksum and attestation go in `force-crystal-nodejs-TAG.sha256` and `force-crystal-nodejs-TAG.intoto.jsonl`. Then the workflow publishes the release.
