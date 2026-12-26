<?php

declare(strict_types=1);

namespace AlexSkrypnyk\Scaffold\Tests;

use AlexSkrypnyk\File\File;
use PHPUnit\Framework\Attributes\DataProvider;

final class ComposerScriptsTest extends UnitTestCase {

  public function testComposerLint(): void {
    $this->assertDirectoryDoesNotExist(self::$sut . '/vendor');
    $this->assertFileExists(self::$sut . '/composer.lock');

    $this->processRun('composer', ['install']);
    $this->assertProcessSuccessful();
    $this->assertDirectoryExists(self::$sut . '/vendor');
    $this->assertFileExists(self::$sut . '/composer.lock');

    $this->processRun('composer', ['lint']);
    $this->assertProcessSuccessful();

    $this->processRun('composer', ['reset']);
    $this->assertProcessSuccessful();
    $this->assertDirectoryDoesNotExist(self::$sut . '/vendor');
    $this->assertFileDoesNotExist(self::$sut . '/composer.lock');
  }

  public function testComposerTestNoCoverage(): void {
    $this->assertDirectoryDoesNotExist(self::$sut . '/vendor');
    $this->assertFileExists(self::$sut . '/composer.lock');

    $this->processRun('php', ['-i']);
    $this->assertProcessSuccessful();
    $this->assertProcessOutputContains('pcov');

    $this->processRun('composer', ['install']);
    $this->assertProcessSuccessful();

    $this->assertDirectoryDoesNotExist(self::$sut . '/.logs');

    $this->processRun('composer', ['test']);
    $this->assertProcessSuccessful();
    $this->assertProcessOutputContains('OK');
    $this->assertFileExists(self::$sut . '/.logs/junit.xml');
    $this->assertDirectoryDoesNotExist(self::$sut . '/.logs/.coverage-html');
  }

  public function testComposerTestCoverage(): void {
    $this->assertDirectoryDoesNotExist(self::$sut . '/vendor');
    $this->assertFileExists(self::$sut . '/composer.lock');

    $this->processRun('php', ['-i']);
    $this->assertProcessSuccessful();
    $this->assertProcessOutputContains('pcov');

    $this->processRun('composer', ['install']);
    $this->assertProcessSuccessful();

    $this->assertDirectoryDoesNotExist(self::$sut . '/.logs');

    $this->processRun('composer', ['test-coverage']);
    $this->assertProcessSuccessful();
    $this->assertProcessOutputContains('OK');
    $this->assertFileExists(self::$sut . '/.logs/junit.xml');
    $this->assertDirectoryExists(self::$sut . '/.logs/.coverage-html');
  }

  /**
   * The example code passes the minimum score.
   *
   * @param list<string>|null $arguments
   *   Arguments for install.sh, or NULL to test the template itself.
   * @param string $source
   *   Source file that Infection must mutate.
   */
  #[DataProvider('dataProviderComposerTestMutation')]
  public function testComposerTestMutation(?array $arguments, string $source): void {
    if ($arguments !== NULL) {
      $this->processRun(self::$sut . '/install.sh', array_merge(['--namespace=YodasHut', '--name=force-crystal', '--author=Luke Skywalker', '--license=MIT', '--no-nodejs', '--no-shell', '--no-docs', '--php-mutation'], $arguments));
      $this->assertProcessSuccessful();
    }

    $this->processRun('composer', ['install'], [], [], 300, 120);
    $this->assertProcessSuccessful();

    $this->processRun('composer', ['normalize', '--dry-run']);
    $this->assertProcessSuccessful();

    $this->processRun('composer', ['test-mutation', '--', '--no-progress', '--log-verbosity=all'], [], [], 300, 120);
    $this->assertProcessSuccessful();
    $this->assertProcessOutputContains('mutants were killed by Test Framework');
    $this->assertStringContainsString($source, (string) file_get_contents(self::$sut . '/.logs/infection.log'));
  }

  public static function dataProviderComposerTestMutation(): \Iterator {
    yield 'template' => [NULL, 'src/Command/RollDiceCommand.php'];
    yield 'command app' => [[], 'src/Command/RollDiceCommand.php'];
    yield 'library' => [['--no-php-command', '--no-php-script'], 'src/Example.php'];
  }

  /**
   * The config sets the minimum score, and the option CI passes overrides it.
   */
  public function testComposerTestMutationMinimumScore(): void {
    $config = (string) file_get_contents(self::$sut . '/infection.json5');
    $this->assertStringContainsString('"minMsi": 80', $config);
    File::dump(self::$sut . '/infection.json5', str_replace('"minMsi": 80', '"minMsi": 99', $config));

    $this->processRun('composer', ['install'], [], [], 300, 120);
    $this->assertProcessSuccessful();

    $this->processRun('composer', ['test-mutation', '--', '--no-progress'], [], [], 300, 120);
    $this->assertProcessFailed();
    $this->assertProcessAnyOutputContains('The minimum required MSI percentage should be 99%');

    $this->processRun('composer', ['test-mutation', '--', '--no-progress', '--min-msi=50'], [], [], 300, 120);
    $this->assertProcessSuccessful();
  }

}
