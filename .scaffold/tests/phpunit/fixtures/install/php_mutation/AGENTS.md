@@ -73,6 +73,20 @@
 ./vendor/bin/phpunit --filter testMethodName
 ```
 
+### Mutation testing
+
+```bash
+# Change the code in src/ and check that the tests fail for each change
+composer test-mutation
+```
+
+[Infection](https://infection.github.io/) makes the changes and reports each one
+that no test catches. It needs the PCOV or Xdebug extension; Xdebug also needs
+`XDEBUG_MODE=coverage`. The command fails when the score is below `minMsi` in
+`infection.json5`. The main job of `test-php.yml` runs it too, and the
+`CI_MUTATION_SCORE_THRESHOLD` repository variable overrides the minimum there.
+When a change survives, add or tighten a test instead of lowering the minimum.
+
 
 ## NodeJS Application Architecture
 
