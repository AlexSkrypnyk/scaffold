<?php

declare(strict_types=1);

namespace AlexSkrypnyk\Scaffold\Tests;

use AlexSkrypnyk\File\File;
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
 *
 * The job that publishes the release first checks every asset on the draft
 * with the "Check release assets" step, whose script is the same in every
 * workflow.
 */
final class ReleaseWorkflowTest extends UnitTestCase {

  protected const CHECK_STEP = 'Check release assets';

  /**
   * @param list<string>|null $arguments
   *   Arguments for install.sh, or NULL to check the template itself.
   * @param list<string> $expected
   *   File names of the workflows expected to upload release assets.
   * @param list<string> $expected_publishing
   *   File names of the workflows expected to publish the release.
   */
  #[DataProvider('dataProviderReleaseWorkflows')]
  public function testReleaseWorkflows(?array $arguments, array $expected, array $expected_publishing): void {
    self::$fixtures = NULL;

    if ($arguments !== NULL) {
      $this->processRun(self::$sut . DIRECTORY_SEPARATOR . 'install.sh', $arguments);
      $this->assertProcessSuccessful();
    }

    $finder = (new Finder())->files()->in(self::$sut . '/.github/workflows')->name(['*.yml', '*.yaml'])->sortByName();

    $uploading = [];
    $publishing = [];
    $check_scripts = [];
    $violations = [];

    foreach ($finder as $file) {
      $workflow = Yaml::parseFile($file->getPathname());
      $this->assertIsArray($workflow, $file->getFilename() . ' is not a YAML map.');

      if (!self::uploadsReleaseAssets($workflow)) {
        continue;
      }

      $uploading[] = $file->getFilename();
      $violations = array_merge($violations, self::releaseViolations($file->getFilename(), $workflow), self::publishViolations($file->getFilename(), $workflow));

      if (self::publishesRelease($workflow)) {
        $publishing[] = $file->getFilename();
      }

      $check_scripts = array_merge($check_scripts, self::checkScripts($workflow));
    }

    $this->assertSame($expected, $uploading);
    $this->assertSame($expected_publishing, $publishing);
    $this->assertSame([], $violations);
    $this->assertCount(1, array_unique($check_scripts), sprintf('The "%s" steps differ between workflows.', self::CHECK_STEP));
  }

  public static function dataProviderReleaseWorkflows(): \Iterator {
    $identity = ['--namespace=YodasHut', '--name=force-crystal', '--author=Luke Skywalker'];

    yield 'template' => [NULL, ['release-nodejs.yml', 'release-php.yml', 'scaffold-release-installer.yml'], ['release-nodejs.yml', 'release-php.yml', 'scaffold-release-installer.yml']];
    yield 'generated project' => [$identity, ['release-nodejs.yml', 'release-php.yml'], ['release-nodejs.yml']];
    yield 'generated project without nodejs' => [[...$identity, '--no-nodejs'], ['release-php.yml'], ['release-php.yml']];
  }

  /**
   * @param array<mixed> $workflow
   *   The parsed workflow.
   * @param list<string> $expected
   *   The expected violation messages.
   */
  #[DataProvider('dataProviderPublishViolations')]
  public function testPublishViolations(array $workflow, array $expected): void {
    $this->assertSame($expected, self::publishViolations('release.yml', $workflow));
  }

  public static function dataProviderPublishViolations(): \Iterator {
    $check = ['name' => self::CHECK_STEP, 'run' => 'gh release download "${TAG}"'];
    $publish = ['run' => 'gh release edit "${TAG}" --draft=false'];
    $unchecked = 'release.yml publishes the release in job "publish" without a "Check release assets" step before it.';
    $any_draft = 'release.yml accepts a draft that Release Drafter didn\'t create.';

    yield 'check before publish' => [['jobs' => ['publish' => ['steps' => [$check, $publish]]]], []];
    yield 'no check' => [['jobs' => ['publish' => ['steps' => [$publish]]]], [$unchecked]];
    yield 'check after publish' => [['jobs' => ['publish' => ['steps' => [$publish, $check]]]], [$unchecked]];
    yield 'check in another job' => [['jobs' => ['build' => ['steps' => [$check]], 'publish' => ['steps' => [$publish]]]], [$unchecked]];
    yield 'no publish' => [['jobs' => ['publish' => ['steps' => [['run' => 'gh release upload "${TAG}" .release/*']]]]], []];
    yield 'Release Drafter draft' => [['jobs' => ['publish' => ['steps' => [['run' => 'gh api "repos/${GH_REPO}/releases" --jq \'.[] | select(.draft and .author.login == "github-actions[bot]") | .tag_name\'']]]]], []];
    yield 'any draft by the REST API' => [['jobs' => ['publish' => ['steps' => [['run' => 'gh api "repos/${GH_REPO}/releases" --jq \'.[] | select(.draft) | .tag_name\'']]]]], [$any_draft]];
    yield 'any draft by the CLI' => [['jobs' => ['publish' => ['steps' => [['run' => "gh release list --json tagName,isDraft --jq '.[] | select(.isDraft) | .tagName'"]]]]], [$any_draft]];
  }

  /**
   * @param array<string, string|null> $draft_changes
   *   Draft assets to add or replace, or to remove with NULL.
   * @param array<string, string> $built_changes
   *   Assets to add to the publishing job's own build.
   * @param list<string> $expected
   *   Messages expected in the output, or an empty list when the check passes.
   */
  #[DataProvider('dataProviderCheckReleaseAssets')]
  public function testCheckReleaseAssets(array $draft_changes, array $built_changes, array $expected): void {
    $workflow = Yaml::parseFile(self::$sut . '/.github/workflows/release-php.yml');
    $this->assertIsArray($workflow);
    $scripts = self::checkScripts($workflow);
    $this->assertCount(1, $scripts);

    $work = self::$tmp . '/check';
    $runner = $work . '/runner';

    $built = [
      'install.sh' => 'installer',
      'SHA256SUMS' => hash('sha256', 'installer') . "  install.sh\n",
      'scaffold-installer-1.2.3.intoto.jsonl' => 'installer bundle',
    ];
    $built['SHA256SUMS.asc'] = hash('sha256', $built['SHA256SUMS']);
    $built = array_merge($built, $built_changes);

    $sibling = [
      'php-script' => 'script',
      'scaffold-php-1.2.3.sha256' => hash('sha256', 'script') . "  php-script\n",
      'scaffold-php-1.2.3.intoto.jsonl' => 'php bundle',
    ];

    $draft = array_merge($built, $sibling, ['scaffold-php-1.2.3.sha256.asc' => hash('sha256', $sibling['scaffold-php-1.2.3.sha256'])]);

    foreach ($draft_changes as $name => $content) {
      if ($content === NULL) {
        unset($draft[$name]);
        continue;
      }

      $draft[$name] = $content;
    }

    self::dumpFiles($work . '/.release', $built);
    self::dumpFiles($runner . '/sibling-assets/release-php', $sibling);
    self::dumpFiles($work . '/draft', $draft);

    // 'gh release download TAG --dir DIR' copies the draft fixture, and 'gpgv'
    // accepts a signature that holds the checksum of the signed file.
    self::dumpFiles($work . '/bin', [
      'gh' => "#!/usr/bin/env bash\n[ \"\$1 \$2 \$3 \$4\" = 'release download 1.2.3 --dir' ] || exit 1\ncp \"\${DRAFT_FIXTURE}\"/* \"\$5\"/\n",
      'gpgv' => "#!/usr/bin/env bash\n[ -f \"\$4\" ] && [ \"\$(cat \"\$3\")\" = \"\$(sha256sum < \"\$4\" | cut -d ' ' -f 1)\" ]\n",
    ]);
    chmod($work . '/bin/gh', 0755);
    chmod($work . '/bin/gpgv', 0755);

    self::dumpFiles($work, ['check.sh' => $scripts[0]]);

    $this->processCwd = $work;
    $this->processRun('bash', ['-e', $work . '/check.sh'], [], [
      'PATH' => $work . '/bin:' . getenv('PATH'),
      'RUNNER_TEMP' => $runner,
      'TAG' => '1.2.3',
      'DRAFT_FIXTURE' => $work . '/draft',
    ]);

    if ($expected === []) {
      $this->assertProcessSuccessful();
      $this->assertProcessOutputContains("Every asset on draft release '1.2.3' was built for the tag and matches a signed checksum.");

      return;
    }

    $this->assertProcessFailed();

    foreach ($expected as $message) {
      $this->assertProcessOutputContains('::error::' . $message);
    }
  }

  public static function dataProviderCheckReleaseAssets(): \Iterator {
    yield 'clean draft' => [[], [], []];
    yield 'extra asset' => [['payload.sh' => 'payload'], [], ["Draft release '1.2.3' holds 'payload.sh', which no release workflow of the tag built."]];
    yield 'replaced asset' => [['php-script' => 'payload'], [], ["'php-script' on draft release '1.2.3' doesn't match its checksum in 'scaffold-php-1.2.3.sha256'."]];
    yield 'replaced asset and checksum file' => [['php-script' => 'payload', 'scaffold-php-1.2.3.sha256' => hash('sha256', 'payload') . "  php-script\n"], [], ["'scaffold-php-1.2.3.sha256.asc' on draft release '1.2.3' is not a signature of 'scaffold-php-1.2.3.sha256' by the release signing key.", "'php-script' on draft release '1.2.3' is in no signed checksum file."]];
    yield 'missing asset' => [['install.sh' => NULL], [], ["Draft release '1.2.3' lacks 'install.sh', which a release workflow of the tag built.", "'SHA256SUMS' lists 'install.sh', which draft release '1.2.3' doesn't hold."]];
    yield 'missing sibling signature' => [['scaffold-php-1.2.3.sha256.asc' => NULL], [], ["Draft release '1.2.3' lacks 'scaffold-php-1.2.3.sha256.asc', which a release workflow of the tag built.", "'php-script' on draft release '1.2.3' is in no signed checksum file."]];
    $old_checksums = hash('sha256', 'old script') . "  php-script\n";
    yield 'asset of another build with its signed checksum' => [['php-script' => 'old script', 'scaffold-php-1.2.3.sha256' => $old_checksums, 'scaffold-php-1.2.3.sha256.asc' => hash('sha256', $old_checksums)], [], ["'php-script' on draft release '1.2.3' differs from the file the release workflow built.", "'scaffold-php-1.2.3.sha256' on draft release '1.2.3' differs from the file the release workflow built."]];
    yield 'replaced attestation bundle' => [['scaffold-php-1.2.3.intoto.jsonl' => 'old bundle'], [], ["'scaffold-php-1.2.3.intoto.jsonl' on draft release '1.2.3' differs from the file the release workflow built."]];
    yield 'built asset in no checksum file' => [['notes.txt' => 'notes'], ['notes.txt' => 'notes'], ["'notes.txt' on draft release '1.2.3' is in no signed checksum file."]];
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
   */
  protected static function publishesRelease(array $workflow): bool {
    foreach (self::steps($workflow) as $step) {
      if (str_contains(self::stepScript($step), '--draft=false')) {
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
  protected static function publishViolations(string $name, array $workflow): array {
    $violations = [];

    foreach (self::jobSteps($workflow) as $job => $steps) {
      $checked = FALSE;

      foreach ($steps as $step) {
        if (($step['name'] ?? NULL) === self::CHECK_STEP) {
          $checked = TRUE;
        }

        if (!$checked && str_contains(self::stepScript($step), '--draft=false')) {
          $violations[] = sprintf('%s publishes the release in job "%s" without a "%s" step before it.', $name, $job, self::CHECK_STEP);
        }

        foreach (preg_split('/\R/', self::stepScript($step)) ?: [] as $line) {
          if (preg_match('/select\(\.(isDraft|draft)\b/', $line) && !str_contains($line, '.author.login == "github-actions[bot]"')) {
            $violations[] = sprintf("%s accepts a draft that Release Drafter didn't create.", $name);
          }
        }
      }
    }

    return $violations;
  }

  /**
   * @param array<mixed> $workflow
   *   The parsed workflow.
   *
   * @return list<string>
   *   The script of every "Check release assets" step.
   */
  protected static function checkScripts(array $workflow): array {
    $scripts = [];

    foreach (self::steps($workflow) as $step) {
      if (($step['name'] ?? NULL) === self::CHECK_STEP) {
        $scripts[] = self::stepScript($step);
      }
    }

    return $scripts;
  }

  /**
   * @param array<mixed> $step
   *   The parsed step.
   */
  protected static function stepScript(array $step): string {
    return is_string($step['run'] ?? NULL) ? $step['run'] : '';
  }

  /**
   * @param array<string, string> $files
   *   File contents keyed by file name.
   */
  protected static function dumpFiles(string $dir, array $files): void {
    foreach ($files as $name => $content) {
      File::dump($dir . '/' . $name, $content);
    }
  }

  /**
   * @param array<mixed> $workflow
   *   The parsed workflow.
   *
   * @return list<array<mixed>>
   *   The steps of every job, in order.
   */
  protected static function steps(array $workflow): array {
    return array_merge([], ...array_values(self::jobSteps($workflow)));
  }

  /**
   * @param array<mixed> $workflow
   *   The parsed workflow.
   *
   * @return array<string, list<array<mixed>>>
   *   The steps of each job, in order, keyed by job ID.
   */
  protected static function jobSteps(array $workflow): array {
    $job_steps = [];
    $jobs = is_array($workflow['jobs'] ?? NULL) ? $workflow['jobs'] : [];

    foreach ($jobs as $id => $job) {
      if (!is_array($job)) {
        continue;
      }

      if (!is_array($job['steps'] ?? NULL)) {
        continue;
      }

      $job_steps[(string) $id] = [];

      foreach ($job['steps'] as $step) {
        if (is_array($step)) {
          $job_steps[(string) $id][] = $step;
        }
      }
    }

    return $job_steps;
  }

}
