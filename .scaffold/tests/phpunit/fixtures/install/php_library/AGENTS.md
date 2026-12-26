@@ -13,25 +13,21 @@
 ## PHP Application Architecture
 
 
-### Symfony Console Application
+### Class Library
 
-Multi-command CLI application structure:
+This project ships classes only - there is no CLI entry point:
 
-- **Location:** `src/Command/` directory
-- **Entry point:** `bin/force-crystal`
-- **Use for:** Complex applications with multiple commands, shared logic, OOP
-  architecture
+- **Location:** `src/` directory, autoloaded PSR-4
+- **Consumed by:** other projects, through `composer require`
+- **Use for:** packages such as test contexts, extensions, plugins and
+  interface implementations
 
-### Adding New Commands
+Add classes under `src/` and cover each one with a test in
+`tests/phpunit/Unit/`. The shipped `Example` class and its unit test are a
+placeholder pair to replace with the library's own code; keep at least one
+class, as the linters report an error when the project holds no PHP file.
 
-To add a Symfony Console command:
 
-1. Create class in `src/Command/YourCommand.php` extending
-   `Symfony\Component\Console\Command\Command`
-2. Register in `bin/force-crystal`: `$application->add(new YourCommand());`
-3. Add functional test in `tests/phpunit/Functional/YourCommandTest.php`
-
-
 ### Namespace Structure
 
 - Source code: `YodasHut\ForceCrystal\`
@@ -135,15 +131,6 @@
 
 
 ```bash
-# Build PHAR executable into dist/ (installs Box first)
-composer build
-```
-
-Box compiles the same `bin/` launcher that Composer links into `vendor/bin`.
-The `dist/` directory is git-ignored; the PHAR ships only as a release asset.
-
-
-```bash
 # Clean and reinstall dependencies
 composer reset # removes installed dependencies and composer.lock
 composer install
@@ -212,8 +199,6 @@
 Key workflows:
 
 - `.github/workflows/test-php.yml` - PHP testing
-- `.github/workflows/release-php.yml` - Runs on a pushed version tag: checks it, then attaches the asset, its checksum and its provenance attestation to the draft release before the release is published
-  - Builds the PHAR to attach
 
 
 - `.github/workflows/test-shell.yml` - Shell script testing
