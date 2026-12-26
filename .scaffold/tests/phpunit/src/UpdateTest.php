<?php

declare(strict_types=1);

namespace AlexSkrypnyk\Scaffold\Tests;

use AlexSkrypnyk\File\File;
use PHPUnit\Framework\Attributes\DataProvider;

/**
 * Class UpdateTest.
 *
 * Functional tests for the 'update' command of install.sh.
 *
 * A 'curl' stand-in serves the archives from the local disk, so the tests stay
 * off the network.
 */
final class UpdateTest extends UnitTestCase {

  /**
   * Version of the template that the projects are created from.
   */
  protected const string FROM = '7.0.0';

  /**
   * Version of the template that the projects are updated to.
   */
  protected const string TO = '7.1.0';

  /**
   * Directory of the project under test.
   */
  protected string $project;

  /**
   * {@inheritdoc}
   */
  protected function setUp(): void {
    parent::setUp();

    self::$fixtures = NULL;
    $this->project = self::$tmp . '/project';

    File::mkdir(self::$tmp . '/archives');
    File::mkdir(self::$tmp . '/bin');
    File::dump(self::$tmp . '/bin/curl', <<<'CURL'
#!/usr/bin/env bash
# Usage: curl -fsSL URL -o FILE, or curl -fsSL -o /dev/null -w FORMAT URL.
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ "$*" == *releases/latest ]]; then
  echo "https://github.com/AlexSkrypnyk/scaffold/releases/tag/7.1.0"
  exit 0
fi
cp "${root}/archives/${2##*/}" "${4}"

CURL);
    chmod(self::$tmp . '/bin/curl', 0755);
  }

  /**
   * A project without local edits ends up identical to a new install.
   *
   * @param list<string> $arguments
   *   Command-line arguments passed to the install.
   */
  #[DataProvider('dataProviderUpdateUnchangedProject')]
  public function testUpdateUnchangedProject(array $arguments): void {
    $this->createArchives();
    $this->createProject(self::FROM, $this->project, $arguments);
    $expected = self::$tmp . '/expected';
    $this->createProject(self::TO, $expected, $arguments);

    $this->runUpdate();
    $this->assertProcessSuccessful();
    $this->assertProcessOutputContains('Updated Scaffold 7.0.0 -> 7.1.0.');
    $this->assertProcessOutputContains('Follow the steps of 7.1.0.');
    $this->assertProcessOutputNotContains('Steps for Scaffold 2.0.0');
    $this->assertProcessOutputNotContains('Conflicts to resolve');

    $this->assertNoScaffoldFiles($this->project);

    // The example code is the only difference from a new install.
    $this->git($expected, ['checkout', '--quiet', '--', '.']);
    $this->processRun('diff', ['-r', '-q', '--exclude=.git', $expected, $this->project]);
    $differences = array_filter(explode("\n", trim($this->processGet()->getOutput())));
    foreach ($differences as $difference) {
      $this->assertMatchesRegularExpression('#/(src|bin|tests)(/|: )#', $difference);
    }

    // Nothing is committed, and 'git diff' shows a new file too.
    $this->assertSame('1', $this->git($this->project, ['rev-list', '--count', 'HEAD']));
    $this->assertStringContainsString('.github/new.yml', $this->git($this->project, ['diff', '--name-only']));
    $this->assertSame([], glob($this->project . '/.git/scaffold-update*'));
  }

  public static function dataProviderUpdateUnchangedProject(): \Iterator {
    yield 'defaults' => [[]];
    yield 'libraries' => [['--no-php-command', '--no-php-script', '--nodejs-library', '--nodejs-typescript', '--docker', '--keep']];
    yield 'script with custom names' => [['--php-script-name=run', '--shell-command-name=tool', '--php-namespace=Acme\Tools', '--test-actions', '--windows']];
  }

  /**
   * Local edits survive, and the project's own code is left alone.
   */
  public function testUpdateCustomizedProject(): void {
    $this->createArchives();
    $this->createProject(self::FROM, $this->project);

    // Edits far from the template's change, a deleted file, a deleted feature,
    // removed and changed example code, and a changed manifest.
    $editorconfig = (string) file_get_contents($this->project . '/.editorconfig');
    File::dump($this->project . '/.editorconfig', "# Local edit.\n\n\n\n" . $editorconfig);
    File::remove($this->project . '/phpcs.xml');
    File::remove($this->project . '/renovate.json');
    File::remove($this->project . '/src');
    File::dump($this->project . '/src/Client.php', "<?php\n");
    File::dump($this->project . '/README.md', "# My own readme\n");
    $manifest = (string) file_get_contents($this->project . '/composer.json');
    File::dump($this->project . '/composer.json', str_replace('"minimum-stability": "stable"', '"minimum-stability": "dev"', $manifest));
    $lock = (string) file_get_contents($this->project . '/composer.lock');
    $this->commit();

    $this->runUpdate();
    $this->assertProcessSuccessful();

    $updated = (string) file_get_contents($this->project . '/.editorconfig');
    $this->assertStringStartsWith('# Local edit.', $updated);
    $this->assertStringContainsString('# Template change.', $updated);

    $this->assertFileDoesNotExist($this->project . '/phpcs.xml');
    $this->assertProcessOutputContains("Deleted by the project and not brought back (1):\n  phpcs.xml");

    $this->assertFileDoesNotExist($this->project . '/renovate.json');
    $this->assertProcessOutputContains('  --no-renovate');

    $this->assertSame(['.', '..', 'Client.php'], scandir($this->project . '/src'));
    $this->assertSame("# My own readme\n", file_get_contents($this->project . '/README.md'));

    $manifest = (string) file_get_contents($this->project . '/composer.json');
    $this->assertStringContainsString('"minimum-stability": "dev"', $manifest);
    $this->assertStringContainsString('"mikey179/vfsstream": "^1.6.12"', $manifest);
    $this->assertSame($lock, file_get_contents($this->project . '/composer.lock'));
    $this->assertProcessOutputContains('composer.lock: composer update --no-install --no-scripts');
  }

  /**
   * A clash leaves conflict markers and exits with a code of its own.
   */
  public function testUpdateConflict(): void {
    $this->createArchives();
    $this->createProject(self::FROM, $this->project);
    File::dump($this->project . '/.editorconfig', file_get_contents($this->project . '/.editorconfig') . "# Local change.\n");
    File::dump($this->project . '/.github/FUNDING.yml', "github: someone\n");
    $this->commit();

    $this->runUpdate();
    $this->assertSame(2, $this->processGet()->getExitCode());
    $this->assertProcessOutputContains("Conflicts to resolve (2):\n  .editorconfig\n  .github/FUNDING.yml (removed from the template");

    $this->assertStringEndsWith("<<<<<<< Project\n# Local change.\n=======\n# Template change.\n>>>>>>> Scaffold 7.1.0\n", (string) file_get_contents($this->project . '/.editorconfig'));
    $this->assertSame("github: someone\n", file_get_contents($this->project . '/.github/FUNDING.yml'));
  }

  /**
   * A dry run lists the changes of the real run and makes none.
   */
  public function testUpdateDryRun(): void {
    $this->createArchives();
    $this->createProject(self::FROM, $this->project);
    // A dry run also works on the default branch and with uncommitted changes.
    $this->git($this->project, ['switch', '--quiet', 'main']);
    File::dump($this->project . '/untracked.txt', '');

    $this->runUpdate(['--from=' . self::FROM, '--dry-run']);
    $this->assertProcessSuccessful();
    $this->assertProcessOutputContains('Dry run: Scaffold 7.0.0 -> 7.1.0. No file was changed.');
    $this->assertProcessOutputContains("Added (1):\n  .github/new.yml");
    $this->assertProcessOutputContains("Removed (1):\n  .github/FUNDING.yml");
    $this->assertProcessOutputContains('  .editorconfig');
    $this->assertSame('?? untracked.txt', $this->git($this->project, ['status', '--porcelain']));
  }

  /**
   * A project created from a 1.x release moves to the new version.
   *
   * @param list<string> $arguments
   *   Command-line arguments passed to the install.
   * @param list<string> $expected
   *   Options that the update reads from the project's files.
   */
  #[DataProvider('dataProviderUpdateFromFirstMajor')]
  public function testUpdateFromFirstMajor(string $version, string $installer, array $arguments, array $expected): void {
    $root = dirname(__DIR__, 4);
    $this->processCwd = $root;
    $this->processRun('git', ['archive', '--format=tar.gz', '--prefix=scaffold/', '--output=' . self::$tmp . '/archives/' . $version . '.tar.gz', $version]);
    $this->assertProcessSuccessful('The release tags are missing. Run "git fetch --tags".');
    $this->createArchive(self::FROM);
    $this->createArchive(self::TO);

    $this->createProject($version, $this->project, $arguments, $installer);
    File::dump($this->project . '/src/Client.php', "<?php\n");
    $this->commit();

    // Files of the project that the update must leave as they are.
    $owned = [];
    foreach (['nodejs-script', 'http-client', 'run', 'tool.sh', 'bin/http-client', 'LICENSE', 'src/Client.php', '.claude/skills/update-architecture-docs/SKILL.md', 'docs/architecture/README.md', 'docs/content/architecture/README.md'] as $path) {
      if (is_file($this->project . '/' . $path)) {
        $owned[$path] = file_get_contents($this->project . '/' . $path);
      }
    }
    $license = $this->projectLicense();

    $this->runUpdate([]);
    $this->assertProcessFailed();
    $this->assertProcessErrorOutputContains('pass the Scaffold version that the project was created with');

    $this->runUpdate(['--from=' . $version]);
    $this->assertProcessSuccessful();
    $this->assertProcessOutputContains('Steps for Scaffold 2.0.0');

    foreach ($expected as $option) {
      $this->assertProcessOutputContains("\n  " . $option . "\n");
    }
    $this->assertNoScaffoldFiles($this->project);

    foreach ($owned as $path => $expected_content) {
      $this->assertStringEqualsFile($this->project . '/' . $path, (string) $expected_content);
    }
    $this->assertSame($license, $this->projectLicense());

    // The next update reads the same answers from the updated files.
    $this->commit();
    $this->runUpdate(['--from=' . self::FROM, '--dry-run']);
    foreach ($expected as $option) {
      $this->assertProcessOutputContains("\n  " . $option . "\n");
    }

    $this->runUpdate(['--from=' . self::TO]);
    $this->assertProcessSuccessful();
    $this->assertProcessOutputContains('The project is already on Scaffold 7.1.0.');
  }

  public static function dataProviderUpdateFromFirstMajor(): \Iterator {
    yield '1.10.0 defaults' => ['1.10.0', 'install.sh', [], [
      '--namespace=Acme',
      '--name=http-client',
      '--author=Jane Doe',
      '--license=GPL-3.0-or-later',
      '--php',
      '--php-namespace=Acme\App',
      '--php-command',
      '--php-command-name=http-client',
      '--phar',
      '--no-php-script',
      '--nodejs',
      '--no-nodejs-typescript',
      '--no-nodejs-library',
      '--shell',
      '--shell-command-name=http-client',
      '--no-docker',
      '--audit',
      '--schedule',
      '--no-windows',
      '--ai',
      '--no-keep',
    ]];
    yield '1.10.0 custom' => ['1.10.0', 'install.sh', ['--php-script-name=run', '--no-nodejs', '--shell-command-name=tool', '--docker-image-name=acme/api', '--docker-registry=dockerhub', '--windows', '--no-schedule', '--no-docs', '--ai-arch-docs=plantuml'], [
      '--no-php-command',
      '--php-script',
      '--php-script-name=run',
      '--no-nodejs',
      '--shell-command-name=tool',
      '--docker',
      '--docker-registry=dockerhub',
      '--docker-image-name=acme/api',
      '--no-docs',
      '--no-schedule',
      '--windows',
    ]];
    yield '1.0.0' => ['1.0.0', 'init.sh', [], [
      '--name=http-client',
      '--license=proprietary',
      '--php-namespace=Acme\App',
      '--php-command',
      '--php-command-name=http-client',
      '--shell',
    ]];
  }

  /**
   * An update reads back every option that the project was installed with.
   *
   * @param list<string> $arguments
   *   Command-line arguments passed to the install.
   */
  #[DataProvider('dataProviderUpdateReadsInstallOptions')]
  public function testUpdateReadsInstallOptions(array $arguments): void {
    $this->createArchive(self::FROM);
    $this->createProject(self::FROM, $this->project, $arguments);

    // The update prints the options before the first download, so a version
    // without an archive stops it there.
    $this->runUpdate(['--from=6.0.0', '--dry-run']);
    $this->assertProcessFailed();

    foreach (array_merge(['--namespace=Acme', '--name=http-client', '--author=Jane Doe', '--license=MIT'], $arguments) as $option) {
      $this->assertProcessOutputContains("\n  " . $option . "\n");
    }
  }

  public static function dataProviderUpdateReadsInstallOptions(): \Iterator {
    yield 'PHP command, custom names, Docker on GHCR' => [['--php-namespace=Other\Deep\App', '--php-command-name=run', '--no-phar', '--php-mutation', '--shell-command-name=tool', '--docker', '--docker-registry=ghcr', '--docker-image-name=acme/api', '--test-actions']];
    yield 'PHP library, Node.js library in TypeScript' => [['--php', '--no-php-command', '--no-php-script', '--no-php-mutation', '--nodejs', '--nodejs-typescript', '--nodejs-library', '--no-shell', '--no-docker', '--windows', '--no-schedule']];
    yield 'Node.js only' => [['--no-php', '--nodejs', '--no-nodejs-typescript', '--no-nodejs-library', '--no-shell', '--schedule', '--no-windows']];
    yield 'Shell only' => [['--no-php', '--no-nodejs', '--shell', '--shell-command-name=tool']];
    yield 'No languages' => [['--no-php', '--no-nodejs', '--no-shell', '--docker', '--docker-image-name=acme/api']];
    yield 'PHP script, no features' => [['--php-script-name=run', '--no-nodejs', '--no-shell', '--no-release-drafter', '--no-pr-autoassign', '--no-funding', '--no-pr-template', '--no-renovate', '--no-docs', '--no-test-actions', '--no-audit', '--no-ai', '--keep']];
  }

  /**
   * Create the archives of 2 versions with a known set of differences.
   */
  protected function createArchives(): void {
    $this->createArchive(self::FROM);

    File::dump(self::$sut . '/.editorconfig', file_get_contents(self::$sut . '/.editorconfig') . "# Template change.\n");
    File::dump(self::$sut . '/renovate.json', str_replace('{', "{\n  \"description\": \"Template change.\",", substr((string) file_get_contents(self::$sut . '/renovate.json'), 0, 1)) . substr((string) file_get_contents(self::$sut . '/renovate.json'), 1));
    File::dump(self::$sut . '/phpcs.xml', file_get_contents(self::$sut . '/phpcs.xml') . "<!-- Template change. -->\n");
    File::dump(self::$sut . '/composer.json', str_replace('"mikey179/vfsstream": "^1.6.13"', '"mikey179/vfsstream": "^1.6.12"', (string) file_get_contents(self::$sut . '/composer.json')));
    File::dump(self::$sut . '/src/Command/RollDiceCommand.php', file_get_contents(self::$sut . '/src/Command/RollDiceCommand.php') . "// Template change.\n");
    File::dump(self::$sut . '/.github/new.yml', "new: true\n");
    File::remove(self::$sut . '/.github/FUNDING.yml');
    File::dump(self::$sut . '/.scaffold/migrations/7.1.0.md', "Follow the steps of 7.1.0.\n");

    $this->createArchive(self::TO);
  }

  /**
   * Archive the SUT as a version of the template.
   */
  protected function createArchive(string $version): void {
    $this->processCwd = self::$tmp;
    $this->processRun('tar', ['-czf', self::$tmp . '/archives/' . $version . '.tar.gz', '--exclude=node_modules', '--exclude=vendor', '--exclude=.git', '-C', dirname(self::$sut), basename(self::$sut)]);
    $this->assertProcessSuccessful();
  }

  /**
   * Create a project from an archived version and commit it.
   *
   * @param string $version
   *   Version of the template.
   * @param string $directory
   *   Directory to create the project in.
   * @param list<string> $arguments
   *   Command-line arguments passed to the install.
   * @param string $installer
   *   Name of the installer in the archive.
   */
  protected function createProject(string $version, string $directory, array $arguments = [], string $installer = 'install.sh'): void {
    File::mkdir($directory);
    $this->processCwd = $directory;
    $this->processRun('tar', ['-xzf', self::$tmp . '/archives/' . $version . '.tar.gz', '--strip-components=1']);
    $this->assertProcessSuccessful();

    $license = version_compare($version, '2.0.0', '<') ? [] : ['--license=MIT'];
    $this->processRun('bash', array_merge(['./' . $installer, '--namespace=Acme', '--name=http-client', '--author=Jane Doe'], $license, $arguments), [], ['PATH' => self::$tmp . '/bin:' . getenv('PATH')]);
    $this->assertProcessSuccessful();

    $this->git($directory, ['init', '--quiet', '--initial-branch=main']);
    $this->git($directory, ['add', '--all']);
    $this->git($directory, ['commit', '--quiet', '--message=Initial.']);
    $this->git($directory, ['switch', '--quiet', '--create', 'feature/update-scaffold']);
  }

  /**
   * Read the license of the project from its Composer manifest.
   */
  protected function projectLicense(): string {
    $manifest = json_decode((string) file_get_contents($this->project . '/composer.json'), TRUE, 512, JSON_THROW_ON_ERROR);
    $this->assertIsArray($manifest);
    $this->assertIsString($manifest['license']);

    return $manifest['license'];
  }

  /**
   * Commit every change of the project.
   */
  protected function commit(): void {
    $this->git($this->project, ['add', '--all']);
    $this->git($this->project, ['commit', '--quiet', '--message=Changed.']);
  }

  /**
   * Run git in a directory and return its trimmed output.
   *
   * @param string $directory
   *   Directory to run git in.
   * @param list<string> $arguments
   *   Command-line arguments.
   */
  protected function git(string $directory, array $arguments): string {
    $this->processCwd = $directory;
    $this->processRun('git', array_merge(['-c', 'user.name=Test', '-c', 'user.email=test@example.com', '-c', 'commit.gpgsign=false'], $arguments));
    $this->assertProcessSuccessful();

    return trim($this->processGet()->getOutput());
  }

  /**
   * Run the update in the project as a piped one-liner does.
   *
   * @param list<string> $arguments
   *   Command-line arguments passed to the command.
   */
  protected function runUpdate(array $arguments = ['--from=' . self::FROM]): void {
    $this->processCwd = $this->project;
    $script = sprintf('cat %s | bash -s -- update %s', escapeshellarg(self::$sut . '/install.sh'), implode(' ', array_map(escapeshellarg(...), $arguments)));
    $this->processRun('bash', ['-c', $script], [], ['PATH' => self::$tmp . '/bin:' . getenv('PATH')]);
  }

}
