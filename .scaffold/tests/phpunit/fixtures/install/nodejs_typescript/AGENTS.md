@@ -80,7 +80,8 @@
 
 Single-file CLI script structure:
 
-- **Location:** `nodejs-script` file (or custom name)
+- **Location:** `nodejs-script.ts` file (or custom name), compiled to
+  `dist/nodejs-script.js`
 - **Modules:** ES modules - use `import` and `export`, not `require()`
 - **Dependencies:** None - self-contained
 - **Use for:** Simple utilities, deployment scripts, one-off tasks
@@ -97,6 +98,8 @@
 - Business logic in `main()` function
 - Output through `verbose()` with internal buffer
 - Set `SCRIPT_QUIET=1` in tests, then assert on `verbose()` return value
+- Tests are JavaScript and import the compiled `dist/nodejs-script.js`, which
+  `npm run test` builds first
 
 Example test:
 
@@ -111,7 +114,10 @@
 ### Commands
 
 ```bash
-# Run all linters (ESLint, Prettier)
+# Compile the script into dist/
+npm run build
+
+# Check the types and run all linters (TypeScript, ESLint, Prettier)
 npm run lint
 
 # Auto-fix code style issues
