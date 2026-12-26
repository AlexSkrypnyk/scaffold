@@ -24,6 +24,8 @@
 npm run test
 ```
 
+`npm run lint` also checks the types, and `npm run test` compiles the script into `dist/` before it runs the tests. To compile the script alone, run `npm run build`.
+
 To fix the ESLint and Prettier issues that the linters report, run `npm run lint-fix`. To write a coverage report to `.logs/`, run `npm run test-coverage`.
 
 ## Shell
