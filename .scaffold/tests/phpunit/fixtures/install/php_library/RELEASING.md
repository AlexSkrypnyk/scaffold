@@ -89,10 +89,6 @@
 
 The key expires after 2 years. Before then, extend it with `gpg --quick-set-expire KEY_FINGERPRINT 2y`, upload it again as in step 2 and store it again as in step 5.
 
-### PHP release asset
-
-`Release PHP` builds `force-crystal.phar` and attaches it to the release. Its checksum and attestation go in `force-crystal-php-TAG.sha256` and `force-crystal-php-TAG.intoto.jsonl`.
-
 ### Shell release asset
 
 `Release Shell` attaches `force-crystal.sh` to the release. Its checksum and attestation go in `force-crystal-shell-TAG.sha256` and `force-crystal-shell-TAG.intoto.jsonl`.
