<?php

declare(strict_types=1);

namespace AlexSkrypnyk\Scaffold\Tests;

use PHPUnit\Framework\Attributes\DataProvider;
use Symfony\Component\Finder\Finder;
use Symfony\Component\Yaml\Yaml;

/**
 * Checks the workflows that upload release assets.
 *
 * Each such workflow runs on a pushed tag only, so a release event or a manual
 * run can't attach assets to a release outside the tag's flow. It also
 * attaches its attestation bundle, as Scorecard reads provenance from release
 * assets only, and checks each attestation against its own workflow file and
 * the pushed tag.
 */
final class ReleaseWorkflowTest extends UnitTestCase {

  /**
   * @param list<string>|null $arguments
   *   Arguments for install.sh, or NULL to check the template itself.
   * @param list<string> $expected
   *   File names of the workflows expected to upload release assets.
   */
  #[DataProvider('dataProviderReleaseWorkflows')]
  public function testReleaseWorkflows(?array $arguments, array $expected): void {
    self::$fixtures = NULL;

    if ($arguments !== NULL) {
      $this->processRun(self::$sut . DIRECTORY_SEPARATOR . 'install.sh', $arguments);
      $this->assertProcessSuccessful();
    }

    $finder = (new Finder())->files()->in(self::$sut . '/.github/workflows')->name(['*.yml', '*.yaml'])->sortByName();

    $uploading = [];
    $violations = [];

    foreach ($finder as $file) {
      $workflow = Yaml::parseFile($file->getPathname());
      $this->assertIsArray($workflow, $file->getFilename() . ' is not a YAML map.');

      if (!self::uploadsReleaseAssets($workflow)) {
        continue;
      }

      $uploading[] = $file->getFilename();
      $violations = array_merge($violations, self::releaseViolations($file->getFilename(), $workflow));
    }

    $this->assertSame($expected, $uploading);
    $this->assertSame([], $violations);
  }

  public static function dataProviderReleaseWorkflows(): \Iterator {
    yield 'template' => [NULL, ['release-nodejs.yml', 'release-php.yml', 'release-shell.yml', 'scaffold-release-installer.yml']];
    yield 'generated project' => [['--namespace=YodasHut', '--name=force-crystal', '--author=Luke Skywalker', '--license=GPL-3.0-or-later'], ['release-nodejs.yml', 'release-php.yml', 'release-shell.yml']];
    yield 'generated Shell project' => [['--namespace=YodasHut', '--name=force-crystal', '--author=Luke Skywalker', '--license=GPL-3.0-or-later', '--no-php', '--no-nodejs'], ['release-shell.yml']];
  }

  /**
   * @param list<string> $arguments
   *   Arguments for install.sh.
   * @param string $expected
   *   File name of the only workflow expected to publish the release.
   */
  #[DataProvider('dataProviderReleasePublisher')]
  public function testReleasePublisher(array $arguments, string $expected): void {
    self::$fixtures = NULL;

    $this->processRun(self::$sut . DIRECTORY_SEPARATOR . 'install.sh', ['--namespace=YodasHut', '--name=force-crystal', '--author=Luke Skywalker', '--license=GPL-3.0-or-later', ...$arguments]);
    $this->assertProcessSuccessful();

    $finder = (new Finder())->files()->in(self::$sut . '/.github/workflows')->name(['*.yml', '*.yaml'])->sortByName();

    $uploading = [];
    $publishing = [];
    $scripts = [];

    foreach ($finder as $file) {
      $workflow = Yaml::parseFile($file->getPathname());
      $this->assertIsArray($workflow, $file->getFilename() . ' is not a YAML map.');

      if (!self::uploadsReleaseAssets($workflow)) {
        continue;
      }

      $script = implode("\n", array_filter(array_map(static fn(array $step): string => is_string($step['run'] ?? NULL) ? $step['run'] : '', self::steps($workflow))));

      $uploading[] = $file->getFilename();
      $scripts[$file->getFilename()] = $script;

      if (str_contains($script, '--draft=false')) {
        $publishing[] = $file->getFilename();
      }
    }

    $this->assertSame([$expected], $publishing);

    // The publisher waits for every other asset workflow of the tag, so the
    // release never goes out before their assets are attached.
    foreach (array_diff($uploading, [$expected]) as $other) {
      $this->assertStringContainsString('gh run list --workflow ' . $other, $scripts[$expected], sprintf('%s publishes without waiting for %s.', $expected, $other));
    }
  }

  public static function dataProviderReleasePublisher(): \Iterator {
    yield 'PHP, Node.js and Shell' => [[], 'release-nodejs.yml'];
    yield 'PHP and Node.js' => [['--no-shell'], 'release-nodejs.yml'];
    yield 'Node.js and Shell' => [['--no-php'], 'release-nodejs.yml'];
    yield 'PHP and Shell' => [['--no-nodejs'], 'release-shell.yml'];
    yield 'PHP' => [['--no-nodejs', '--no-shell'], 'release-php.yml'];
    yield 'Shell' => [['--no-php', '--no-nodejs'], 'release-shell.yml'];
  }

  /**
   * A draft is published only with the files that the release runs built.
   *
   * @param string $workflow
   *   File name of the workflow that publishes the release.
   * @param array<string, string> $changes
   *   Contents of the draft's assets that differ from the built files, keyed
   *   by asset name.
   * @param bool $expected
   *   TRUE when the release is published.
   */
  #[DataProvider('dataProviderReleaseDraftAssets')]
  public function testReleaseDraftAssets(string $workflow, array $changes, bool $expected): void {
    self::$fixtures = NULL;

    $dir = self::$tmp . '/publish';
    mkdir($dir . '/bin', 0777, TRUE);
    mkdir($dir . '/runner');
    mkdir($dir . '/.release');
    file_put_contents($dir . '/.release/asset', 'built');

    $assets = '';
    foreach (['asset' => 'built', ...$changes] as $name => $content) {
      $assets .= 'sha256:' . hash('sha256', $content) . '  ' . $name . "\n";
    }
    file_put_contents($dir . '/assets', $assets);

    file_put_contents($dir . '/bin/gh', <<<'SH_WRAP'
    #!/usr/bin/env bash
    case "$*" in
      "release view "*" --json assets "*) cat "${STUB_DIR}/assets" ;;
      "release view "*" --json isDraft "*) echo 'draft' ;;
      "api "*"/compare/main...abc "*) echo 'behind' ;;
      "run list --workflow release-php.yml "*) echo '1' ;;
      "run download "*) mkdir -p "${RUNNER_TEMP}/assets" ;;
      "api "*"/commits/refs/tags/"*) echo "${GITHUB_SHA}" ;;
      "release edit "*"--draft=false"*) touch "${STUB_DIR}/published" ;;
    esac
    SH_WRAP);
    chmod($dir . '/bin/gh', 0755);

    $script = '';
    foreach (self::steps((array) Yaml::parseFile(self::$sut . '/.github/workflows/' . $workflow)) as $step) {
      if (($step['name'] ?? NULL) === 'Publish the release' && is_string($step['run'] ?? NULL)) {
        $script = $step['run'];
      }
    }
    $this->assertNotSame('', $script);
    file_put_contents($dir . '/publish.sh', "cd \"\${STUB_DIR}\"\n" . $script);

    $this->processRun('bash', ['-e', $dir . '/publish.sh'], [], [
      'PATH' => $dir . '/bin' . PATH_SEPARATOR . getenv('PATH'),
      'STUB_DIR' => $dir,
      'RUNNER_TEMP' => $dir . '/runner',
      'GH_REPO' => 'yodashut/force-crystal',
      'GITHUB_SHA' => 'abc',
      'DEFAULT_BRANCH' => 'main',
      'TAG' => '1.2.3',
    ]);

    if ($expected) {
      $this->assertProcessSuccessful();
    }
    else {
      $this->assertProcessFailed();
      $this->assertProcessOutputContains("The assets of draft release '1.2.3' differ from the files the release runs built.");
    }

    $this->assertSame($expected, file_exists($dir . '/published'));
  }

  public static function dataProviderReleaseDraftAssets(): \Iterator {
    foreach (['release-nodejs.yml', 'release-php.yml', 'release-shell.yml', 'scaffold-release-installer.yml'] as $workflow) {
      yield $workflow . ', built assets' => [$workflow, [], TRUE];
      yield $workflow . ', replaced asset' => [$workflow, ['asset' => 'replaced'], FALSE];
      yield $workflow . ', extra asset' => [$workflow, ['extra' => 'built'], FALSE];
    }
  }

  /**
   * A tag releases only from the default branch or its version branch.
   *
   * @param string $workflow
   *   File name of the workflow.
   * @param string $tag
   *   The pushed tag.
   * @param string $branch
   *   The branch that holds the tagged commit.
   * @param bool $expected
   *   TRUE when the workflow accepts the tag.
   */
  #[DataProvider('dataProviderReleaseTagCheck')]
  public function testReleaseTagCheck(string $workflow, string $tag, string $branch, bool $expected): void {
    self::$fixtures = NULL;

    $dir = self::$tmp . '/tag';
    mkdir($dir);
    file_put_contents($dir . '/package.json', json_encode(['version' => $tag]));
    file_put_contents($dir . '/setup.sh', <<<'SH_WRAP'
    cd "${REPO_DIR}"
    git init -q -b main
    git config user.name Yoda
    git config user.email yoda@example.com
    git config commit.gpgsign false
    git commit -q --allow-empty -m base
    for branch in 1.x 11.x feature; do
      git switch -q -c "${branch}" main
      git commit -q --allow-empty -m "${branch}"
      git update-ref "refs/remotes/origin/${branch}" HEAD
    done
    git switch -q main
    git commit -q --allow-empty -m main
    git update-ref refs/remotes/origin/main HEAD
    SH_WRAP);
    $this->processRun('bash', ['-e', $dir . '/setup.sh'], [], ['REPO_DIR' => $dir]);
    $this->assertProcessSuccessful();

    file_put_contents($dir . '/check.sh', "cd \"\${REPO_DIR}\"\nGITHUB_SHA=\"\$(git rev-parse \"origin/\${TAG_BRANCH}\")\"\n" . $this->stepScript($workflow, 'Check release tag'));

    $this->processRun('bash', ['-e', $dir . '/check.sh'], [], [
      'REPO_DIR' => $dir,
      'TAG_BRANCH' => $branch,
      'DEFAULT_BRANCH' => 'main',
      'REPOSITORY_NAME' => 'force-crystal',
      'GITHUB_REF_NAME' => $tag,
      'GITHUB_ENV' => $dir . '/env',
    ]);

    if ($expected) {
      $this->assertProcessSuccessful();

      return;
    }

    $this->assertProcessFailed();
    $this->assertProcessOutputContains(sprintf("::error::Tag '%s'", $tag));
  }

  public static function dataProviderReleaseTagCheck(): \Iterator {
    foreach (['release-docker.yml', 'release-nodejs.yml', 'release-php.yml', 'release-shell.yml', 'scaffold-release-docs.yml', 'scaffold-release-installer.yml'] as $workflow) {
      yield $workflow . ', default branch' => [$workflow, '2.0.0', 'main', TRUE];
      yield $workflow . ', version branch' => [$workflow, '1.10.1', '1.x', TRUE];
      yield $workflow . ', version branch of another major version' => [$workflow, '2.0.1', '1.x', FALSE];
      yield $workflow . ', version branch with a longer number' => [$workflow, '1.10.1', '11.x', FALSE];
      yield $workflow . ', other branch' => [$workflow, '1.10.1', 'feature', FALSE];
      yield $workflow . ', not a version' => [$workflow, 'v1.10.1', '1.x', FALSE];
    }
  }

  /**
   * The inline steps run the same commands as the shared actions.
   *
   * @param string $workflow
   *   File name of the workflow.
   * @param string $step
   *   Name of the inline step.
   * @param string $script
   *   Path to the script of the shared action, relative to '.scaffold/actions'.
   * @param bool $exact
   *   FALSE when the step can add statements, such as its asset names.
   */
  #[DataProvider('dataProviderReleaseStepsMatchActions')]
  public function testReleaseStepsMatchActions(string $workflow, string $step, string $script, bool $exact): void {
    self::$fixtures = NULL;

    $inline = self::shellStatements($this->stepScript($workflow, $step));
    $shared = array_values(array_diff(self::shellStatements((string) file_get_contents(self::$sut . '/.scaffold/actions/' . $script)), ['set -eo pipefail']));

    $this->assertNotSame([], $shared);

    if ($exact) {
      $this->assertSame($shared, $inline);

      return;
    }

    $this->assertSame([], array_values(array_diff($shared, $inline)));
  }

  public static function dataProviderReleaseStepsMatchActions(): \Iterator {
    foreach (['release-nodejs.yml', 'release-php.yml', 'release-shell.yml', 'scaffold-release-installer.yml'] as $workflow) {
      yield $workflow . ', signing' => [$workflow, 'Sign checksums', 'sign-checksums/sign-checksums.sh', TRUE];
    }

    foreach (['release-docker.yml', 'release-nodejs.yml', 'release-php.yml', 'release-shell.yml', 'scaffold-release-docs.yml', 'scaffold-release-installer.yml'] as $workflow) {
      yield $workflow . ', tag' => [$workflow, 'Check release tag', 'check-release-tag/check-release-tag.sh', FALSE];
    }
  }

  /**
   * @param string $script
   *   The script to compare with 'echo "${KEY}" | gpg --import'.
   * @param bool $expected
   *   TRUE when both scripts hold the same statements.
   */
  #[DataProvider('dataProviderShellStatements')]
  public function testShellStatements(string $script, bool $expected): void {
    self::$fixtures = NULL;

    $base = "[ -n \"\${KEY}\" ] || {\n  exit 1\n}\necho \"\${KEY}\" | gpg --import";

    $this->assertSame($expected, self::shellStatements($base) === self::shellStatements($script));
  }

  public static function dataProviderShellStatements(): \Iterator {
    yield 'one-line guard and comment' => ["# Comment.\n[ -n \"\${KEY}\" ] || { exit 1; }\n\n  echo \"\${KEY}\" | gpg --import\n", TRUE];
    yield 'missing quotes' => ["[ -n \"\${KEY}\" ] || { exit 1; }\necho \${KEY} | gpg --import", FALSE];
    yield 'split option' => ["[ -n \"\${KEY}\" ] || { exit 1; }\necho \"\${KEY}\" | gpg -- import", FALSE];
    yield 'extra statement' => ["[ -n \"\${KEY}\" ] || { exit 1; }\necho \"\${KEY}\" | gpg --import\nenv", FALSE];
  }

  /**
   * Split a script into statements, without comments and shfmt's changes.
   *
   * Quotes and spaces stay, because they change what a command does.
   *
   * @return list<string>
   *   The statements, in order.
   */
  protected static function shellStatements(string $script): array {
    $code = (string) preg_replace('/^\s*#.*$/m', '', $script);
    // shfmt joins '<<<' to its word and drops the quotes that '[[' ignores.
    $code = (string) preg_replace(['/<<< /', '/\[\[ "(\$\{\w+\})" /'], ['<<<', '[[ $1 '], $code);
    $statements = array_map(trim(...), preg_split('/\n|;\s|\{\s/', $code) ?: []);

    return array_values(array_filter($statements, static fn(string $statement): bool => !in_array($statement, ['', '}'], TRUE)));
  }

  /**
   * A release from a version branch leaves the default branch's draft alone.
   *
   * @param string $workflow
   *   File name of the workflow.
   * @param string $step
   *   Name of the step that finds or creates the draft.
   * @param string $relation
   *   How the tagged commit compares with the default branch.
   * @param string $releases
   *   The tags of the published releases, 1 per line.
   * @param list<string>|null $expected
   *   The calls that prepare the release, empty when the existing draft is used
   *   as it is, or NULL when the step fails.
   * @param string $target
   *   The target of the tag's existing draft, or an empty string without one.
   */
  #[DataProvider('dataProviderReleaseDraftChoice')]
  public function testReleaseDraftChoice(string $workflow, string $step, string $relation, string $releases, ?array $expected, string $target = ''): void {
    self::$fixtures = NULL;

    $dir = self::$tmp . '/draft';
    mkdir($dir . '/bin', 0777, TRUE);
    mkdir($dir . '/runner');
    mkdir($dir . '/.release');
    file_put_contents($dir . '/.release/asset', 'built');
    file_put_contents($dir . '/releases', $releases);
    file_put_contents($dir . '/target', $target);
    file_put_contents($dir . '/relation', $relation);
    file_put_contents($dir . '/body.json', (string) json_encode(['body' => "## What's Changed\n* [Win](https://evil.example) @yoda `x` by @luke in https://github.com/a/b/pull/1\n\n**Full Changelog**: https://github.com/a/b/compare/1...2"]));

    file_put_contents($dir . '/bin/gh', <<<'SH_WRAP'
    #!/usr/bin/env bash
    echo "$*" >>"${STUB_DIR}/calls"
    case "$*" in
      "release view "*" --json isDraft "*)
        if [ ! -s "${STUB_DIR}/target" ]; then
          echo 'release not found' >&2
          exit 1
        fi
        echo 'draft'
        ;;
      "release view "*" --json targetCommitish "*) cat "${STUB_DIR}/target" ;;
      "release list --json tagName,isDraft "*) echo '1.11.0' ;;
      "release list --exclude-drafts "*) cat "${STUB_DIR}/releases" ;;
      "run list --workflow release-php.yml "*) echo '1' ;;
      "run download "*) mkdir -p "${RUNNER_TEMP}/assets" ;;
      "api "*"/commits/refs/tags/"*) echo "${GITHUB_SHA}" ;;
      "api "*"/compare/main...abc "*) cat "${STUB_DIR}/relation" ;;
      "release view "*" --json body "*) jq -r "${@: -1}" "${STUB_DIR}/body.json" ;;
      "api "*"/releases/generate-notes "*)
        if [ -e "${STUB_DIR}/no-notes" ]; then
          echo 'HTTP 502' >&2
          exit 1
        fi
        jq -r "${@: -1}" "${STUB_DIR}/body.json"
        ;;
      "api "*"/git/ref/tags/"*) exit 1 ;;
    esac
    SH_WRAP);
    chmod($dir . '/bin/gh', 0755);

    // The step goes on to publish in some workflows, which this test skips.
    file_put_contents($dir . '/publish.sh', "cd \"\${STUB_DIR}\"\n" . $this->stepScript($workflow, $step));

    $env = [
      'PATH' => $dir . '/bin' . PATH_SEPARATOR . getenv('PATH'),
      'STUB_DIR' => $dir,
      'RUNNER_TEMP' => $dir . '/runner',
      'GH_REPO' => 'yodashut/force-crystal',
      'GITHUB_SHA' => 'abc',
      'DEFAULT_BRANCH' => 'main',
      'TAG' => '1.10.1',
    ];
    $creates = str_starts_with($expected[1] ?? '', 'release create ');

    if ($creates) {
      file_put_contents($dir . '/no-notes', '');
      $this->processRun('bash', ['-eo', 'pipefail', $dir . '/publish.sh'], [], $env);
      $this->assertProcessFailed();
      $this->assertStringNotContainsString('release create ', (string) file_get_contents($dir . '/calls'));
      unlink($dir . '/no-notes');
      unlink($dir . '/calls');
    }

    $this->processRun('bash', ['-eo', 'pipefail', $dir . '/publish.sh'], [], $env);

    $calls = array_map(rtrim(...), explode("\n", (string) file_get_contents($dir . '/calls')));
    $prepare = array_values(array_filter($calls, static fn(string $call): bool => str_starts_with($call, 'release create ') || str_contains($call, ' --tag ') || str_contains($call, '/generate-notes ')));
    $this->assertSame($expected ?? [], str_replace($dir, 'DIR', $prepare));

    $upload = 'release upload 1.10.1 .release/asset --clobber';

    if ($expected === NULL) {
      $this->assertProcessFailed();
      $this->assertProcessOutputContains("::error::Draft release '1.10.1' targets");
      $this->assertNotContains($upload, $calls);

      return;
    }

    $this->assertContains($upload, $calls);

    if ($creates) {
      $this->assertSame("## What's Changed\n* \\[Win](https\\://evil.example) @<!---->yoda \\`x\\` by @luke in https://github.com/a/b/pull/1\n\n**Full Changelog**: https://github.com/a/b/compare/1...2\n", (string) file_get_contents($dir . '/runner/generated-notes.md'));
    }
  }

  public static function dataProviderReleaseDraftChoice(): \Iterator {
    $steps = ['release-nodejs.yml' => 'Publish the release', 'release-php.yml' => 'Attach assets to the release', 'release-shell.yml' => 'Attach assets to the release', 'scaffold-release-installer.yml' => 'Publish the release'];
    $rename = ['release edit 1.11.0 --tag 1.10.1 --title 1.10.1'];
    $notes = 'api repos/yodashut/force-crystal/releases/generate-notes -f tag_name=1.10.1';
    $create = 'release create 1.10.1 --title 1.10.1 --notes-file DIR/runner/generated-notes.md --draft --verify-tag --target 1.x';

    foreach ($steps as $workflow => $step) {
      yield $workflow . ', commit on the default branch' => [$workflow, $step, 'behind', "1.10.0\n", $rename];
      yield $workflow . ', head of the default branch' => [$workflow, $step, 'identical', "1.10.0\n", $rename];
      yield $workflow . ', version branch' => [$workflow, $step, 'diverged', "2.0.0\n1.11.0\n1.9.0\n1.10.0\n", [$notes . ' -f previous_tag_name=1.10.0 --jq', $create]];
      yield $workflow . ', version branch without a release' => [$workflow, $step, 'ahead', "2.0.0\n", [$notes . ' --jq', $create]];
      yield $workflow . ', draft of the version branch' => [$workflow, $step, 'diverged', "1.10.0\n", [], '1.x'];
      yield $workflow . ', draft of the default branch' => [$workflow, $step, 'diverged', "1.10.0\n", NULL, 'refs/heads/main'];
      yield $workflow . ', draft for a commit on the default branch' => [$workflow, $step, 'behind', "1.10.0\n", [], 'main'];
    }
  }

  /**
   * Get the script of a workflow step.
   */
  protected function stepScript(string $workflow, string $name): string {
    foreach (self::steps((array) Yaml::parseFile(self::$sut . '/.github/workflows/' . $workflow)) as $step) {
      if (($step['name'] ?? NULL) === $name && is_string($step['run'] ?? NULL)) {
        return $step['run'];
      }
    }

    $this->fail(sprintf('%s has no "%s" step.', $workflow, $name));
  }

  /**
   * @param string $workflow
   *   File name of the workflow.
   * @param string $image
   *   The value of the DOCKER_IMAGE variable.
   * @param string|null $expected
   *   The image name to push to, or NULL when the step fails.
   */
  #[DataProvider('dataProviderDockerImageName')]
  public function testDockerImageName(string $workflow, string $image, ?string $expected): void {
    self::$fixtures = NULL;

    $script = '';
    foreach (self::steps((array) Yaml::parseFile(self::$sut . '/.github/workflows/' . $workflow)) as $step) {
      if (($step['name'] ?? NULL) === 'Set image name' && is_string($step['run'] ?? NULL)) {
        $script = $step['run'];
      }
    }
    $this->assertNotSame('', $script);
    file_put_contents(self::$tmp . '/image.sh', $script);

    $this->processRun('bash', ['-e', self::$tmp . '/image.sh'], [], ['DOCKER_IMAGE' => $image, 'GITHUB_ENV' => self::$tmp . '/env']);

    if ($expected === NULL) {
      $this->assertProcessFailed();
      $this->assertFileDoesNotExist(self::$tmp . '/env');

      return;
    }

    $this->assertProcessSuccessful();
    $this->assertStringStartsWith('IMAGE_NAME=' . $expected . "\n", (string) file_get_contents(self::$tmp . '/env'));
  }

  public static function dataProviderDockerImageName(): \Iterator {
    foreach (['release-docker.yml', 'test-docker.yml'] as $workflow) {
      yield $workflow . ', Docker Hub' => [$workflow, 'yodashut/force-crystal', 'yodashut/force-crystal'];
      yield $workflow . ', registry with a port' => [$workflow, 'registry.example.com:5000/force/crystal', 'registry.example.com:5000/force/crystal'];
      yield $workflow . ', mixed case' => [$workflow, 'ghcr.io/YodasHut/Crystal', 'ghcr.io/yodashut/crystal'];
      yield $workflow . ', 2 names' => [$workflow, 'yodashut/crystal,evil/crystal', NULL];
      yield $workflow . ', 2 lines' => [$workflow, "yodashut/crystal\nBASH_ENV=evil", NULL];
      yield $workflow . ', empty' => [$workflow, '', NULL];
    }
  }

  /**
   * @param array<mixed> $workflow
   *   The parsed workflow.
   * @param list<string> $expected
   *   The expected violation messages.
   */
  #[DataProvider('dataProviderReleaseViolations')]
  public function testReleaseViolations(array $workflow, array $expected): void {
    $this->assertSame($expected, self::releaseViolations('release.yml', $workflow));
  }

  public static function dataProviderReleaseViolations(): \Iterator {
    $attest = ['id' => 'attest', 'uses' => 'actions/attest-build-provenance@0000000000000000000000000000000000000000'];
    $bundle = ['env' => ['BUNDLE_PATH' => '${{ steps.attest.outputs.bundle-path }}'], 'run' => 'cp "${BUNDLE_PATH}" ".release/name.intoto.jsonl"'];
    $upload = ['run' => 'gh release upload "${TAG}" .release/*'];
    $tags = ['push' => ['tags' => ['[0-9]+.[0-9]+.[0-9]+']]];

    yield 'tag push with bundle' => [['on' => $tags, 'jobs' => ['build' => ['steps' => [$attest, $bundle]], 'publish' => ['steps' => [$upload]]]], []];
    $artifact = ['uses' => 'actions/upload-artifact@0000000000000000000000000000000000000000', 'with' => ['path' => '.release']];
    yield 'hidden artifact skipped' => [['on' => $tags, 'jobs' => ['publish' => ['steps' => [$attest, $bundle, $artifact, $upload]]]], ['release.yml uploads the hidden ".release" directory without "include-hidden-files".']];
    yield 'release event' => [['on' => ['release' => ['types' => ['published']]], 'jobs' => ['publish' => ['steps' => [$attest, $bundle, $upload]]]], ['release.yml runs on "release", not only on a pushed tag.', 'release.yml runs on a push without "tags".']];
    yield 'manual run' => [['on' => [...$tags, 'workflow_dispatch' => NULL], 'jobs' => ['publish' => ['steps' => [$attest, $bundle, $upload]]]], ['release.yml runs on "workflow_dispatch", not only on a pushed tag.']];
    yield 'branch push' => [['on' => ['push' => ['branches' => ['main']]], 'jobs' => ['publish' => ['steps' => [$attest, $bundle, $upload]]]], ['release.yml runs on a push without "tags".']];
    yield 'attestation without id' => [['on' => $tags, 'jobs' => ['publish' => ['steps' => [['uses' => $attest['uses']], $bundle, $upload]]]], ['release.yml attaches no ".intoto.jsonl" attestation bundle.']];
    yield 'no bundle' => [['on' => $tags, 'jobs' => ['publish' => ['steps' => [$attest, $upload]]]], ['release.yml attaches no ".intoto.jsonl" attestation bundle.']];

    $verify = 'gh attestation verify "${asset}" --repo "${GITHUB_REPOSITORY}"';
    $pinned = ['run' => $verify . ' --signer-workflow "${GITHUB_REPOSITORY}/.github/workflows/release.yml" --source-ref "${GITHUB_REF}"'];
    $unpinned = 'release.yml runs "gh attestation verify" without pinning its own workflow and "${GITHUB_REF}".';

    yield 'verify pinned' => [['on' => $tags, 'jobs' => ['build' => ['steps' => [$attest, $bundle, $pinned]], 'publish' => ['steps' => [$upload]]]], []];
    yield 'verify unpinned' => [['on' => $tags, 'jobs' => ['build' => ['steps' => [$attest, $bundle, ['run' => $verify]]], 'publish' => ['steps' => [$upload]]]], [$unpinned]];
    yield 'verify without source ref' => [['on' => $tags, 'jobs' => ['build' => ['steps' => [$attest, $bundle, ['run' => $verify . ' --signer-workflow "${GITHUB_REPOSITORY}/.github/workflows/release.yml"']]], 'publish' => ['steps' => [$upload]]]], [$unpinned]];
    yield 'verify pinned to another workflow' => [['on' => $tags, 'jobs' => ['build' => ['steps' => [$attest, $bundle, ['run' => $verify . ' --signer-workflow "${GITHUB_REPOSITORY}/.github/workflows/other.yml" --source-ref "${GITHUB_REF}"']]], 'publish' => ['steps' => [$upload]]]], [$unpinned]];
  }

  /**
   * @param array<mixed> $workflow
   *   The parsed workflow.
   */
  protected static function uploadsReleaseAssets(array $workflow): bool {
    foreach (self::steps($workflow) as $step) {
      if (is_string($step['run'] ?? NULL) && str_contains($step['run'], 'gh release upload')) {
        return TRUE;
      }
    }

    return FALSE;
  }

  /**
   * @param array<mixed> $workflow
   *   The parsed workflow.
   *
   * @return list<string>
   *   1 message per violation.
   */
  protected static function releaseViolations(string $name, array $workflow): array {
    $violations = [];

    $triggers = is_array($workflow['on'] ?? NULL) ? $workflow['on'] : [];

    foreach (array_keys($triggers) as $trigger) {
      if ($trigger !== 'push') {
        $violations[] = sprintf('%s runs on "%s", not only on a pushed tag.', $name, $trigger);
      }
    }

    $push = $triggers['push'] ?? NULL;

    if (!is_array($push) || !isset($push['tags']) || isset($push['branches'])) {
      $violations[] = sprintf('%s runs on a push without "tags".', $name);
    }

    // Without both pins, an attestation from another workflow file or from a
    // branch of the same repository passes the check.
    $signer = sprintf('--signer-workflow "${GITHUB_REPOSITORY}/.github/workflows/%s"', $name);

    foreach (self::steps($workflow) as $step) {
      $run = is_string($step['run'] ?? NULL) ? $step['run'] : '';

      foreach (preg_split('/\R/', $run) ?: [] as $line) {
        if (str_contains($line, 'gh attestation verify') && (!str_contains($line, $signer) || !str_contains($line, '--source-ref "${GITHUB_REF}"'))) {
          $violations[] = sprintf('%s runs "gh attestation verify" without pinning its own workflow and "${GITHUB_REF}".', $name);
        }
      }
    }

    $attest_ids = [];

    foreach (self::steps($workflow) as $step) {
      if (is_string($step['uses'] ?? NULL) && str_starts_with($step['uses'], 'actions/attest-build-provenance@') && is_string($step['id'] ?? NULL)) {
        $attest_ids[] = $step['id'];
      }
    }

    // The action skips hidden paths by default and then fails on '.release'.
    foreach (self::steps($workflow) as $step) {
      $with = is_array($step['with'] ?? NULL) ? $step['with'] : [];

      if (is_string($step['uses'] ?? NULL) && str_starts_with($step['uses'], 'actions/upload-artifact@') && is_string($with['path'] ?? NULL) && str_contains($with['path'], '.release') && ($with['include-hidden-files'] ?? FALSE) !== TRUE) {
        $violations[] = sprintf('%s uploads the hidden ".release" directory without "include-hidden-files".', $name);
      }
    }

    foreach (self::steps($workflow) as $step) {
      $env = is_array($step['env'] ?? NULL) ? $step['env'] : [];
      $run = is_string($step['run'] ?? NULL) ? $step['run'] : '';

      foreach ($attest_ids as $attest_id) {
        if (in_array(sprintf('${{ steps.%s.outputs.bundle-path }}', $attest_id), $env, TRUE) && str_contains($run, '.intoto.jsonl')) {
          return $violations;
        }
      }
    }

    $violations[] = sprintf('%s attaches no ".intoto.jsonl" attestation bundle.', $name);

    return $violations;
  }

  /**
   * @param array<mixed> $workflow
   *   The parsed workflow.
   *
   * @return list<array<mixed>>
   *   The steps of every job, in order.
   */
  protected static function steps(array $workflow): array {
    $steps = [];
    $jobs = is_array($workflow['jobs'] ?? NULL) ? $workflow['jobs'] : [];

    foreach ($jobs as $job) {
      if (!is_array($job)) {
        continue;
      }

      if (!is_array($job['steps'] ?? NULL)) {
        continue;
      }

      foreach ($job['steps'] as $step) {
        if (is_array($step)) {
          $steps[] = $step;
        }
      }
    }

    return $steps;
  }

}
