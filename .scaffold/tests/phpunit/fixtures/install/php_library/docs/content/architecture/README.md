@@ -8,27 +8,9 @@
 ## PHP application
 
 
-### Console application
+### Class library
 
-The PHP stack is a Symfony Console application. The `bin/force-crystal` entry script finds the Composer autoloader and registers the commands from `src/Command/`. It then runs the Symfony `Application` with `roll-dice` as the default command.
-
-Commands live in the `YodasHut\ForceCrystal\Command` namespace, autoloaded PSR-4 from `src/`. `RollDiceCommand` accepts 2 options: `--sides` (default 6, at least 2) and `--count` (default 1, from 1 to 100). It rolls the dice with `random_int()` in `rollDie()` and prints each roll and the total. For an out-of-range or non-integer option, it prints an error and exits with code 1. `SayHelloCommand` is a minimal second command that shows the multi-command structure.
-
-```mermaid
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
+The PHP stack has no entry point: it is a class library consumed by other projects through Composer. Classes live in `src/` and are autoloaded PSR-4 under the `YodasHut\ForceCrystal` namespace, starting from the `Example` placeholder and its unit test. As the library grows, update this page to describe the flows through its classes.
 
 
 PHPUnit tests in `tests/phpunit/` cover the PHP code: unit tests with mocks in `Unit/`, and integration tests against the real file system in `Functional/`. `composer test` runs them. `composer lint` runs 3 tools: PHP_CodeSniffer, PHPStan and Rector.
