@@ -8,68 +8,27 @@
 ## PHP application
 
 
-### Console application
+### Single-file script
 
-The PHP stack is a Symfony Console application. The `bin/force-crystal` entry script finds the Composer autoloader and registers the commands from `src/Command/`. It then runs the Symfony `Application` with `roll-dice` as the default command.
+The PHP stack is a self-contained single-file CLI script, `force-crystal`, with no dependencies on external packages. The business logic lives in `main()`, and the script takes exactly 1 command-line argument. Output goes through `verbose()`, which records every message in an internal buffer.
 
-Commands live in the `YodasHut\ForceCrystal\Command` namespace, autoloaded PSR-4 from `src/`. `RollDiceCommand` accepts 2 options: `--sides` (default 6, at least 2) and `--count` (default 1, from 1 to 100). It rolls the dice with `random_int()` in `rollDie()` and prints each roll and the total. For an out-of-range or non-integer option, it prints an error and exits with code 1. `SayHelloCommand` is a minimal second command that shows the multi-command structure.
+2 environment variables make the script testable. `SCRIPT_QUIET=1` suppresses the printed output while the buffer keeps recording. `SCRIPT_RUN_SKIP=1` skips the run, so tests can require the file, call `main()` directly and check the buffer.
 
 ```mermaid
-%% Traced from: bin/force-crystal, src/Command/RollDiceCommand.php.
-sequenceDiagram
-    participant User
-    participant Entry as bin/force-crystal
-    participant App as Symfony Console Application
-    participant Roll as RollDiceCommand
-    User->>Entry: ./bin/force-crystal roll-dice --sides=6 --count=2
-    Entry->>App: run()
-    App->>Roll: execute(input, output)
-    Roll->>Roll: parseInteger() validates --sides and --count
-    Roll->>Roll: rollDie() once per die
-    Roll-->>App: SUCCESS, or FAILURE on invalid option
-    App-->>User: each roll + total
-```
-
-
-PHPUnit tests in `tests/phpunit/` cover the PHP code: unit tests with mocks in `Unit/`, and integration tests against the real file system in `Functional/`. `composer test` runs them. `composer lint` runs 3 tools: PHP_CodeSniffer, PHPStan and Rector.
-
-
-
-## NodeJS script
-
-The NodeJS stack is a self-contained single-file CLI script, `nodejs-script`, written as an ES module with no runtime dependencies. The business logic lives in `main()` and the help text in `printHelp()`. Output goes through `verbose()`, which records every message in an internal buffer. `SCRIPT_QUIET=1` suppresses the printed output while the buffer keeps recording. `SCRIPT_RUN_SKIP=1` skips the run, so tests can load the file.
-
-```mermaid
-%% Traced from: nodejs-script.
+%% Traced from: force-crystal.
 flowchart TB
-    start([./nodejs-script argument]) --> help{help flag passed}
-    help -- yes --> printhelp[printHelp writes usage through the verbose buffer]
+    start([./force-crystal argument]) --> help{help flag passed}
+    help -- yes --> printhelp[print_help writes usage through the verbose buffer]
     help -- no --> argc{exactly one argument}
-    argc -- no --> err[error asking for the first argument]
+    argc -- no --> err[exception asking for the first argument]
     argc -- yes --> logic[main business logic]
     logic --> out[verbose messages, silenced by SCRIPT_QUIET]
 ```
 
-`npm run test` runs the tests in `tests/nodejs/` with the built-in Node.js test runner, and `npm run test-coverage` adds c8 coverage. `npm run lint` runs ESLint and Prettier.
 
+PHPUnit tests in `tests/phpunit/` cover the PHP code: unit tests with mocks in `Unit/`, and integration tests against the real file system in `Functional/`. `composer test` runs them. `composer lint` runs 3 tools: PHP_CodeSniffer, PHPStan and Rector.
 
 
-## Shell script
-
-The shell stack is an interactive Bash script, `force-crystal.sh`. `ask` prompts for the number of sides on a die, unless the first argument sets it. `ask_yesno` prompts for a confirmation, unless `SHOULD_PROCEED` is set: `y` rolls the die, and any other value aborts. The script rejects a number of sides outside 2-100, rolls the die with the Bash `$RANDOM` variable and prints the result.
-
-`SCRIPT_DEBUG=1` prints each command as it runs. The `main` invocation is guarded by a `BASH_SOURCE` check so BATS tests in `tests/bats/` can source the script and call its functions directly.
-
-```mermaid
-%% Traced from: force-crystal.sh.
-sequenceDiagram
-    participant User
-    participant Script as force-crystal.sh
-    User->>Script: ./force-crystal.sh sides
-    Script->>User: prompts for sides and confirmation, skipped when supplied
-    Script->>Script: validates sides as a whole number from 2 to 100
-    Script-->>User: rolled value from $RANDOM, or an error and exit 1
-```
 
 
 ## Regenerating this document
