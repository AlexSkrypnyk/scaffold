@@ -14,6 +14,8 @@
 
 To fix the PHP_CodeSniffer and Rector issues that the linters report, run `composer lint-fix`. To write a coverage report to `.logs/`, enable the PCOV or Xdebug extension and run `composer test-coverage`. Xdebug also needs `XDEBUG_MODE=coverage`.
 
+To check that the tests catch bugs, run `composer test-mutation` with the same extension. It makes small changes to the code in `src` and fails when the tests miss too many of them.
+
 ## Node.js
 
 Install the dependencies, then run the linters and the tests:
