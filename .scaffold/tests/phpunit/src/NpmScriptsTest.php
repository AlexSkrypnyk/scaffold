<?php

declare(strict_types=1);

namespace AlexSkrypnyk\Scaffold\Tests;

use PHPUnit\Framework\Attributes\DataProvider;

/**
 * Checks the npm scripts and the npm package of generated projects.
 */
final class NpmScriptsTest extends UnitTestCase {

  /**
   * @param list<string> $arguments
   *   Extra arguments for install.sh.
   * @param string $script
   *   Path of the script that the package ships.
   */
  #[DataProvider('dataProviderNpmScripts')]
  public function testNpmScripts(array $arguments, string $script): void {
    self::$fixtures = NULL;

    $this->processRun(self::$sut . DIRECTORY_SEPARATOR . 'install.sh', array_merge(['--namespace=YodasHut', '--name=force-crystal', '--author=Luke Skywalker', '--license=MIT', '--no-php', '--no-shell', '--no-docs'], $arguments));
    $this->assertProcessSuccessful();

    $this->processRun('npm', [file_exists(self::$sut . '/package-lock.json') ? 'ci' : 'install', '--ignore-scripts'], [], [], 300, 120);
    $this->assertProcessSuccessful();

    $this->processRun('npm', ['run', 'lint'], [], [], 300, 120);
    $this->assertProcessSuccessful();

    $this->processRun('npm', ['run', 'test-coverage'], [], [], 300, 120);
    $this->assertProcessSuccessful();
    $this->assertProcessOutputContains(basename($script));
    $this->assertFileExists(self::$sut . '/.logs/cobertura-coverage.xml');
    $this->assertStringContainsString(basename($script), (string) file_get_contents(self::$sut . '/.logs/cobertura-coverage.xml'));

    $this->processRun('npm', ['pack', '--ignore-scripts', '--dry-run', '--json']);
    $this->assertProcessSuccessful();
    $this->assertProcessOutputContains('"path": "' . $script . '"');
  }

  public static function dataProviderNpmScripts(): \Iterator {
    yield 'javascript' => [[], 'nodejs-script'];
    yield 'typescript' => [['--nodejs-typescript'], 'dist/nodejs-script.js'];
    yield 'typescript library' => [['--nodejs-typescript', '--nodejs-library'], 'dist/nodejs-script.js'];
  }

  /**
   * The TypeScript manifest repeats the root one, so a change must reach both.
   */
  public function testTypescriptManifestMatchesRoot(): void {
    self::$fixtures = NULL;

    $root = self::readManifest(self::$sut . '/package.json');
    $typescript = self::readManifest(self::$sut . '/.scaffold/nodejs-typescript/package.json');

    $this->assertIsArray($typescript['devDependencies']);
    unset($typescript['devDependencies']['@types/node'], $typescript['devDependencies']['typescript'], $typescript['devDependencies']['typescript-eslint']);

    foreach (['bin', 'files', 'scripts', 'prettier'] as $key) {
      unset($root[$key], $typescript[$key]);
    }

    $this->assertSame($root, $typescript);
  }

  /**
   * A library has no lock file, so the manifest alone fixes the compiler that
   * builds its release.
   */
  public function testTypescriptCompilerIsPinned(): void {
    self::$fixtures = NULL;

    $manifest = self::readManifest(self::$sut . '/.scaffold/nodejs-typescript/package.json');

    $this->assertIsArray($manifest['devDependencies']);
    $this->assertIsString($manifest['devDependencies']['typescript']);
    $this->assertMatchesRegularExpression('/^\d+\.\d+\.\d+$/', $manifest['devDependencies']['typescript']);
  }

  /**
   * Read a package manifest.
   *
   * @param string $path
   *   Path to the manifest.
   *
   * @return array<mixed>
   *   Manifest content.
   */
  protected static function readManifest(string $path): array {
    $manifest = json_decode((string) file_get_contents($path), TRUE, 512, JSON_THROW_ON_ERROR);

    if (!is_array($manifest)) {
      throw new \RuntimeException(sprintf('Manifest "%s" is not a JSON object.', $path));
    }

    return $manifest;
  }

}
