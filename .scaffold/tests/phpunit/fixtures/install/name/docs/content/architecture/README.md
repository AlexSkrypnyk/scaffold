@@ -10,18 +10,18 @@
 
 ### Console application
 
-The PHP stack is a Symfony Console application. The `bin/force-crystal` entry script finds the Composer autoloader and registers the commands from `src/Command/`. It then runs the Symfony `Application` with `roll-dice` as the default command.
+The PHP stack is a Symfony Console application. The `bin/star-forge` entry script finds the Composer autoloader and registers the commands from `src/Command/`. It then runs the Symfony `Application` with `roll-dice` as the default command.
 
-Commands live in the `YodasHut\ForceCrystal\Command` namespace, autoloaded PSR-4 from `src/`. `RollDiceCommand` accepts 2 options: `--sides` (default 6, at least 2) and `--count` (default 1, from 1 to 100). It rolls the dice with `random_int()` in `rollDie()` and prints each roll and the total. For an out-of-range or non-integer option, it prints an error and exits with code 1. `SayHelloCommand` is a minimal second command that shows the multi-command structure.
+Commands live in the `JediTemple\StarForge\Command` namespace, autoloaded PSR-4 from `src/`. `RollDiceCommand` accepts 2 options: `--sides` (default 6, at least 2) and `--count` (default 1, from 1 to 100). It rolls the dice with `random_int()` in `rollDie()` and prints each roll and the total. For an out-of-range or non-integer option, it prints an error and exits with code 1. `SayHelloCommand` is a minimal second command that shows the multi-command structure.
 
 ```mermaid
-%% Traced from: bin/force-crystal, src/Command/RollDiceCommand.php.
+%% Traced from: bin/star-forge, src/Command/RollDiceCommand.php.
 sequenceDiagram
     participant User
-    participant Entry as bin/force-crystal
+    participant Entry as bin/star-forge
     participant App as Symfony Console Application
     participant Roll as RollDiceCommand
-    User->>Entry: ./bin/force-crystal roll-dice --sides=6 --count=2
+    User->>Entry: ./bin/star-forge roll-dice --sides=6 --count=2
     Entry->>App: run()
     App->>Roll: execute(input, output)
     Roll->>Roll: parseInteger() validates --sides and --count
@@ -56,16 +56,16 @@
 
 ## Shell script
 
-The shell stack is an interactive Bash script, `force-crystal.sh`. `ask` prompts for the number of sides on a die, unless the first argument sets it. `ask_yesno` prompts for a confirmation, unless `SHOULD_PROCEED` is set: `y` rolls the die, and any other value aborts. The script rejects a number of sides outside 2-100, rolls the die with the Bash `$RANDOM` variable and prints the result.
+The shell stack is an interactive Bash script, `star-forge.sh`. `ask` prompts for the number of sides on a die, unless the first argument sets it. `ask_yesno` prompts for a confirmation, unless `SHOULD_PROCEED` is set: `y` rolls the die, and any other value aborts. The script rejects a number of sides outside 2-100, rolls the die with the Bash `$RANDOM` variable and prints the result.
 
 `SCRIPT_DEBUG=1` prints each command as it runs. The `main` invocation is guarded by a `BASH_SOURCE` check so BATS tests in `tests/bats/` can source the script and call its functions directly.
 
 ```mermaid
-%% Traced from: force-crystal.sh.
+%% Traced from: star-forge.sh.
 sequenceDiagram
     participant User
-    participant Script as force-crystal.sh
-    User->>Script: ./force-crystal.sh sides
+    participant Script as star-forge.sh
+    User->>Script: ./star-forge.sh sides
     Script->>User: prompts for sides and confirmation, skipped when supplied
     Script->>Script: validates sides as a whole number from 2 to 100
     Script-->>User: rolled value from $RANDOM, or an error and exit 1
