@@ -39,6 +39,8 @@
 
 The NodeJS stack is a self-contained single-file CLI script, `nodejs-script`, written as an ES module with no runtime dependencies. The business logic lives in `main()` and the help text in `printHelp()`. Output goes through `verbose()`, which records every message in an internal buffer. `SCRIPT_QUIET=1` suppresses the printed output while the buffer keeps recording. `SCRIPT_RUN_SKIP=1` skips the run, so tests can load the file.
 
+`nodejs-script.ts` holds the TypeScript source. `npm run build` compiles it to `dist/nodejs-script.js`, which the tests run and the releases ship.
+
 ```mermaid
 %% Traced from: nodejs-script.
 flowchart TB
