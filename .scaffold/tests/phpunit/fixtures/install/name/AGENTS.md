@@ -18,7 +18,7 @@
 Multi-command CLI application structure:
 
 - **Location:** `src/Command/` directory
-- **Entry point:** `bin/force-crystal`
+- **Entry point:** `bin/star-forge`
 - **Use for:** Complex applications with multiple commands, shared logic, OOP
   architecture
 
@@ -28,14 +28,14 @@
 
 1. Create class in `src/Command/YourCommand.php` extending
    `Symfony\Component\Console\Command\Command`
-2. Register in `bin/force-crystal`: `$application->add(new YourCommand());`
+2. Register in `bin/star-forge`: `$application->add(new YourCommand());`
 3. Add functional test in `tests/phpunit/Functional/YourCommandTest.php`
 
 
 ### Namespace Structure
 
-- Source code: `YodasHut\ForceCrystal\`
-- Tests: `YodasHut\ForceCrystal\Tests\`
+- Source code: `JediTemple\StarForge\`
+- Tests: `JediTemple\StarForge\Tests\`
 - Autoloading: PSR-4 through Composer
 
 ## Commands
