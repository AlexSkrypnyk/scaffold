<?php

declare(strict_types=1);

namespace AlexSkrypnyk\Scaffold\Tests;

use PHPUnit\Framework\Attributes\DataProvider;
use Symfony\Component\Finder\Finder;

/**
 * Checks the coverage exclusion markers in shell files.
 *
 * Kcov ignores a marker it does not know, so a region closed with one stays
 * open and drops the rest of the file from the coverage report.
 */
final class ShellCoverageTest extends UnitTestCase {

  public function testExclusionMarkers(): void {
    $finder = (new Finder())
      ->files()
      ->in(self::$sut)
      ->ignoreDotFiles(FALSE)
      ->exclude(['.artifacts', '.scaffold/tests/phpunit/fixtures', 'node_modules', 'vendor'])
      ->name(['*.sh', '*.bash'])
      ->contains('LCOV_EXCL_')
      ->sortByName();
    $this->assertGreaterThan(0, $finder->count());

    $violations = [];

    foreach ($finder as $file) {
      $violations = array_merge($violations, self::markerViolations($file->getRelativePathname(), $file->getContents()));
    }

    $this->assertSame([], $violations);
  }

  /**
   * @param string $contents
   *   The contents of a shell file.
   * @param list<string> $expected
   *   The expected violation messages.
   */
  #[DataProvider('dataProviderMarkerViolations')]
  public function testMarkerViolations(string $contents, array $expected): void {
    $this->assertSame($expected, self::markerViolations('a.sh', $contents));
  }

  public static function dataProviderMarkerViolations(): \Iterator {
    yield 'no markers' => ["echo 1\n", []];
    yield 'closed region' => ["# LCOV_EXCL_START\necho 1\n# LCOV_EXCL_STOP\n", []];
    yield 'single line' => ["echo 1 # LCOV_EXCL_LINE\n", []];
    yield 'region on 1 line' => ["echo 1 # LCOV_EXCL_START LCOV_EXCL_STOP\n", []];
    yield 'region opened on an excluded line' => ["# LCOV_EXCL_LINE LCOV_EXCL_START\n", ['a.sh:1 opens a region that is never closed.']];
    yield 'unknown marker' => [
      "# LCOV_EXCL_START\necho 1\n# LCOV_EXCL_END\n",
      ['a.sh:3 has the unknown marker "LCOV_EXCL_END".', 'a.sh:1 opens a region that is never closed.'],
    ];
    yield 'unclosed region' => ["echo 1\n# LCOV_EXCL_START\n", ['a.sh:2 opens a region that is never closed.']];
    yield 'nested region' => ["# LCOV_EXCL_START\n# LCOV_EXCL_START\n# LCOV_EXCL_STOP\n", ['a.sh:2 opens a region inside another region.']];
    yield 'stop without start' => ["# LCOV_EXCL_STOP\n", ['a.sh:1 closes a region that is not open.']];
  }

  /**
   * Finds the exclusion markers that kcov would misread.
   *
   * @return list<string>
   *   1 message per violation.
   */
  protected static function markerViolations(string $name, string $contents): array {
    $violations = [];
    $opened = NULL;

    foreach (explode("\n", $contents) as $index => $line) {
      $position = $index + 1;
      preg_match_all('/LCOV_EXCL_\w+/', $line, $matches);

      foreach ($matches[0] as $marker) {
        if ($marker === 'LCOV_EXCL_START') {
          if ($opened !== NULL) {
            $violations[] = sprintf('%s:%d opens a region inside another region.', $name, $position);
          }

          $opened ??= $position;
        }
        elseif ($marker === 'LCOV_EXCL_STOP') {
          if ($opened === NULL) {
            $violations[] = sprintf('%s:%d closes a region that is not open.', $name, $position);
          }

          $opened = NULL;
        }
        elseif ($marker !== 'LCOV_EXCL_LINE') {
          $violations[] = sprintf('%s:%d has the unknown marker "%s".', $name, $position, $marker);
        }
      }
    }

    if ($opened !== NULL) {
      $violations[] = sprintf('%s:%d opens a region that is never closed.', $name, $opened);
    }

    return $violations;
  }

}
