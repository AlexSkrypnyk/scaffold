<?php

declare(strict_types=1);

namespace AlexSkrypnyk\Scaffold\Tests;

use AlexSkrypnyk\File\File;
use AlexSkrypnyk\PhpunitHelpers\Traits\ProcessTrait;
use AlexSkrypnyk\PhpunitHelpers\Traits\SerializableClosureTrait;
use AlexSkrypnyk\PhpunitHelpers\Traits\TuiTrait;
use AlexSkrypnyk\PhpunitHelpers\UnitTestCase as UpstreamUnitTestCase;
use AlexSkrypnyk\Snapshot\Testing\SnapshotTrait;
use Symfony\Component\Finder\Finder;

abstract class UnitTestCase extends UpstreamUnitTestCase {

  use ProcessTrait;
  use SerializableClosureTrait;
  use SnapshotTrait;
  use TuiTrait;

  /**
   * {@inheritdoc}
   */
  protected function setUp(): void {
    parent::setUp();

    // A token in the developer's shell would show the GitHub prompts and
    // reach the GitHub API, so the install runs never see it.
    putenv('SCAFFOLD_GITHUB_TOKEN');
    unset($_ENV['SCAFFOLD_GITHUB_TOKEN'], $_SERVER['SCAFFOLD_GITHUB_TOKEN']);

    static::locationsCopy('../../../', static::$sut, [], [
      '*.png',
      '.artifacts',
      '.idea',
      '.logs',
      '.phpunit.cache',
      '.claude',
      // Docusaurus build output and cache - transient artifacts that must never
      // leak into the generated project or its fixtures.
      'build',
      '.docusaurus',
    ]);

    // The bulk copy above skips the whole '.claude' directory so the
    // git-ignored personal overrides in '.claude/settings.local.json' never
    // leak into a generated project. The template ships a shared
    // '.claude/settings.json', so copy only that file.
    File::copyIfExists(static::locationsRealpath('../../../') . '/.claude/settings.json', static::$sut . '/.claude/settings.json');

    chdir(static::$sut);
  }

  /**
   * {@inheritdoc}
   */
  protected function tearDown(): void {
    if (!empty(static::$fixtures)) {
      $this->snapshotUpdateOnFailure(static::$fixtures, static::$sut, static::$tmp);
    }

    parent::tearDown();
  }

  /**
   * {@inheritdoc}
   */
  protected function snapshotUpdateBefore(string $actual): void {
    File::getReplacer()->addVersionReplacements()->replaceInDir($actual);

    // The license notice holds the current year, so the fixtures replace it.
    if (File::exists($actual . '/LICENSE')) {
      $license = (string) file_get_contents($actual . '/LICENSE');
      File::dump($actual . '/LICENSE', (string) preg_replace('/^(Copyright \(c\)) \d{4}\b/m', '$1 __YEAR__', $license));
    }

    // Git parses every tracked '.gitattributes', and a fixture diff of that
    // file isn't valid attribute syntax, so the fixtures drop the leading dot.
    if (File::exists($actual . '/.gitattributes')) {
      File::copyIfExists($actual . '/.gitattributes', $actual . '/gitattributes');
      File::remove($actual . '/.gitattributes');
    }
  }

  /**
   * {@inheritdoc}
   */
  public static function locationsFixturesDir(): string {
    return 'fixtures';
  }

  /**
   * Assert that a generated project holds no file that belongs to Scaffold.
   */
  protected function assertNoScaffoldFiles(string $directory): void {
    $finder = Finder::create()->in($directory)->ignoreDotFiles(FALSE)->ignoreVCS(TRUE)->exclude(['vendor', 'node_modules'])->name('/scaffold/i');

    $this->assertSame([], array_keys(iterator_to_array($finder)), 'A generated project must hold no Scaffold file.');
  }

}
