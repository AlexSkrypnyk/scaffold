<?php

declare(strict_types=1);

namespace AlexSkrypnyk\Scaffold\Tests;

use PHPUnit\Framework\Attributes\DataProvider;
use Symfony\Component\Finder\Finder;
use Symfony\Component\Yaml\Yaml;

/**
 * Checks the workflows of the template and of a generated project.
 *
 * Every workflow grants no permissions at the top level, every job declares
 * its own, every action is pinned to a commit SHA, every checkout drops its
 * credentials, every dependency install skips the dependencies' scripts, and
 * a project that commits 'package-lock.json' installs with "npm ci". Every
 * release job waits for the approval of the 'release' environment, and every
 * release secret is read only in the environments that hold it. A pull request
 * from a fork runs no step that reads a secret. A push to a pull request
 * cancels its outdated run, and never a run of another event.
 */
final class WorkflowPolicyTest extends UnitTestCase {

  /**
   * The environments allowed to read each release secret.
   */
  protected const SECRET_ENVIRONMENTS = [
    'GPG_PRIVATE_KEY' => ['release'],
    'GPG_PASSPHRASE' => ['release'],
    'RELEASE_GPG_KEY_EMAIL' => ['release'],
    'DOCKER_USER' => ['release', 'canary'],
    'DOCKER_PASS' => ['release', 'canary'],
  ];

  /**
   * The concurrency settings of a workflow a push to a pull request starts.
   */
  protected const PULL_REQUEST_CONCURRENCY = [
    'group' => '${{ github.workflow }}-${{ github.event.pull_request.number || github.run_id }}',
    'cancel-in-progress' => TRUE,
  ];

  /**
   * @param list<string>|null $arguments
   *   Arguments for install.sh, or NULL to check the template itself.
   */
  #[DataProvider('dataProviderWorkflowPolicy')]
  public function testWorkflowPolicy(?array $arguments): void {
    self::$fixtures = NULL;

    if ($arguments !== NULL) {
      $this->processRun(self::$sut . DIRECTORY_SEPARATOR . 'install.sh', $arguments);
      $this->assertProcessSuccessful();
    }

    $finder = (new Finder())->files()->in(self::$sut . '/.github/workflows')->name(['*.yml', '*.yaml'])->sortByName();
    $this->assertGreaterThan(0, $finder->count());

    $violations = [];
    $npm_locked = file_exists(self::$sut . DIRECTORY_SEPARATOR . 'package-lock.json');

    foreach ($finder as $file) {
      $workflow = Yaml::parseFile($file->getPathname());
      $this->assertIsArray($workflow, $file->getFilename() . ' is not a YAML map.');

      $violations = array_merge($violations, self::workflowViolations($file->getFilename(), $workflow, $npm_locked));
    }

    $this->assertSame([], $violations);
  }

  public static function dataProviderWorkflowPolicy(): \Iterator {
    yield 'template' => [NULL];
    yield 'generated project with every workflow' => [['--namespace=YodasHut', '--name=force-crystal', '--author=Luke Skywalker', '--license=GPL-3.0-or-later', '--php-mutation', '--docker', '--test-actions']];
    yield 'generated project publishing to Docker Hub' => [['--namespace=YodasHut', '--name=force-crystal', '--author=Luke Skywalker', '--license=GPL-3.0-or-later', '--docker', '--docker-registry=dockerhub']];
    yield 'generated Node.js project' => [['--namespace=YodasHut', '--name=force-crystal', '--author=Luke Skywalker', '--license=GPL-3.0-or-later', '--no-php', '--no-shell']];
    yield 'generated Node.js library' => [['--namespace=YodasHut', '--name=force-crystal', '--author=Luke Skywalker', '--license=GPL-3.0-or-later', '--no-php', '--no-shell', '--nodejs-library', '--test-actions']];
    yield 'generated TypeScript project' => [['--namespace=YodasHut', '--name=force-crystal', '--author=Luke Skywalker', '--license=GPL-3.0-or-later', '--no-php', '--no-shell', '--nodejs-typescript', '--test-actions']];
    yield 'generated TypeScript library' => [['--namespace=YodasHut', '--name=force-crystal', '--author=Luke Skywalker', '--license=GPL-3.0-or-later', '--no-php', '--no-shell', '--nodejs-typescript', '--nodejs-library', '--test-actions']];
    yield 'generated Shell project' => [['--namespace=YodasHut', '--name=force-crystal', '--author=Luke Skywalker', '--license=GPL-3.0-or-later', '--no-php', '--no-nodejs', '--test-actions']];
  }

  /**
   * Every test workflow runs 1 main job, and the rest only before a release.
   *
   * @param list<string> $arguments
   *   Arguments for install.sh.
   */
  #[DataProvider('dataProviderTestMatrix')]
  public function testTestMatrix(array $arguments, bool $has_windows): void {
    self::$fixtures = NULL;

    $this->processRun(self::$sut . DIRECTORY_SEPARATOR . 'install.sh', $arguments);
    $this->assertProcessSuccessful();

    // The main job and the number of other jobs on Linux and macOS.
    $workflows = [
      'php' => [['php-versions' => '8.6', 'deps' => 'normal', 'os' => 'ubuntu-latest', 'on-push' => TRUE, 'main' => TRUE], 7],
      'nodejs' => [['node' => 26, 'os' => 'ubuntu-latest', 'on-push' => TRUE, 'main' => TRUE], 2],
      'shell' => [['os' => 'ubuntu-latest', 'on-push' => TRUE], 2],
    ];

    foreach ($workflows as $stack => [$main, $others]) {
      $workflow = Yaml::parseFile(sprintf('%s/.github/workflows/test-%s.yml', self::$sut, $stack));
      $this->assertIsArray($workflow);

      $matrix = $workflow;

      foreach (['jobs', 'test-' . $stack, 'strategy', 'matrix'] as $key) {
        $matrix = $matrix[$key] ?? NULL;
        $this->assertIsArray($matrix, $stack);
      }

      $entries = array_filter(is_array($matrix['entry'] ?? NULL) ? $matrix['entry'] : [], is_array(...));

      $this->assertSame([$main], array_values(array_filter($entries, static fn(array $entry): bool => ($entry['on-push'] ?? NULL) !== FALSE)), $stack);
      $this->assertCount(1 + $others + ($has_windows ? 1 : 0), $entries, $stack);
      $this->assertCount($has_windows ? 1 : 0, array_filter($entries, static fn(array $entry): bool => ($entry['os'] ?? NULL) === 'windows-latest'), $stack);

      $exclude = "\${{ (github.event_name == 'workflow_dispatch' || startsWith(github.head_ref, 'release/')) && 'none' || false }}";
      $this->assertSame([['entry' => ['on-push' => $exclude]]], $matrix['exclude'] ?? NULL, $stack);
    }
  }

  public static function dataProviderTestMatrix(): \Iterator {
    $identity = ['--namespace=YodasHut', '--name=force-crystal', '--author=Luke Skywalker', '--license=GPL-3.0-or-later'];

    yield 'without Windows' => [$identity, FALSE];
    yield 'with Windows' => [[...$identity, '--windows'], TRUE];
  }

  /**
   * @param list<string> $expected
   *   The expected violation messages.
   */
  #[DataProvider('dataProviderRunViolations')]
  public function testRunViolations(string $run, array $expected, bool $npm_locked = TRUE): void {
    $this->assertSame($expected, self::runViolations('step', $run, $npm_locked));
  }

  public static function dataProviderRunViolations(): \Iterator {
    yield 'npm with flag' => ['npm ci --ignore-scripts', []];
    yield 'npm without flag' => ['npm ci', ['step runs "npm ci" without "--ignore-scripts".']];
    yield 'npm with prefix' => ['npm --prefix=tests/bats ci', ['step runs "npm --prefix=tests/bats ci" without "--ignore-scripts".']];
    yield 'composer with flag' => ['composer install --no-scripts', []];
    yield 'composer without flag' => ['composer update', ['step runs "composer update" without "--no-scripts".']];
    yield 'unrelated command' => ['composer build', []];
    yield 'chained commands checked separately' => ['composer install --no-scripts && composer update', ['step runs "composer update" without "--no-scripts".']];
    yield 'npm install with flag' => ['npm install --ignore-scripts', ['step runs "npm install --ignore-scripts" instead of "npm ci".']];
    yield 'npm install alias' => ['npm i --ignore-scripts', ['step runs "npm i --ignore-scripts" instead of "npm ci".']];
    yield 'npm global install' => ['npm install --global --ignore-scripts zizmor', []];
    yield 'npm global install short flag' => ['npm i -g --ignore-scripts zizmor', []];
    yield 'npm install without a lock file' => ['npm install --ignore-scripts', [], FALSE];
    yield 'npm install without a lock file or flag' => ['npm install', ['step runs "npm install" without "--ignore-scripts".'], FALSE];
    yield 'commands on separate lines' => ["npm ci --ignore-scripts\nnpm install", ['step runs "npm install" without "--ignore-scripts".', 'step runs "npm install" instead of "npm ci".']];
    yield 'flag on a continued line' => ["composer install \\\n  --no-scripts", []];
    yield 'expression operators ignored' => ["composer install \${{ matrix.php == '8.5' && '--ignore-platform-reqs' || '' }} --no-scripts", []];
  }

  /**
   * @param array<mixed> $workflow
   *   The parsed workflow.
   *
   * @return list<string>
   *   1 message per violation.
   */
  protected static function workflowViolations(string $name, array $workflow, bool $npm_locked = TRUE): array {
    $violations = [];

    if (!array_key_exists('permissions', $workflow) || $workflow['permissions'] !== []) {
      $violations[] = sprintf('%s: top-level "permissions" is not {}.', $name);
    }

    $jobs = $workflow['jobs'] ?? [];

    if (!is_array($jobs) || $jobs === []) {
      return array_merge($violations, [sprintf('%s: no jobs.', $name)]);
    }

    foreach ($jobs as $job_id => $job) {
      if (!is_array($job)) {
        continue;
      }

      $location = sprintf('%s: job "%s"', $name, $job_id);

      if (!array_key_exists('permissions', $job)) {
        $violations[] = $location . ' declares no "permissions".';
      }

      if (isset($job['uses']) && is_string($job['uses'])) {
        $violations = array_merge($violations, self::usesViolations($location, $job['uses']));
      }

      $steps = is_array($job['steps'] ?? NULL) ? $job['steps'] : [];

      foreach ($steps as $index => $step) {
        if (!is_array($step)) {
          continue;
        }

        $step_location = sprintf('%s step "%s"', $location, is_string($step['name'] ?? NULL) ? $step['name'] : $index);

        if (isset($step['uses']) && is_string($step['uses'])) {
          $violations = array_merge($violations, self::usesViolations($step_location, $step['uses']));

          $with = is_array($step['with'] ?? NULL) ? $step['with'] : [];

          if (str_starts_with($step['uses'], 'actions/checkout@') && ($with['persist-credentials'] ?? NULL) !== FALSE) {
            $violations[] = $step_location . ' checks out without "persist-credentials: false".';
          }
        }

        if (isset($step['run']) && is_string($step['run'])) {
          $violations = array_merge($violations, self::runViolations($step_location, $step['run'], $npm_locked));
        }
      }
    }

    return array_merge($violations, self::environmentViolations($name, $workflow), self::forkViolations($name, $workflow), self::concurrencyViolations($name, $workflow));
  }

  /**
   * @param array<mixed> $workflow
   *   The parsed workflow.
   * @param list<string> $expected
   *   The expected violation messages.
   */
  #[DataProvider('dataProviderEnvironmentViolations')]
  public function testEnvironmentViolations(array $workflow, array $expected): void {
    $this->assertSame($expected, self::environmentViolations('release.yml', $workflow));
  }

  public static function dataProviderEnvironmentViolations(): \Iterator {
    $tags = ['push' => ['tags' => ['[0-9]+.[0-9]+.[0-9]+']]];
    $branches = ['push' => ['branches' => ['main']]];
    $upload = ['run' => 'gh release upload "${TAG}" .release/*'];
    $publish_npm = ['run' => 'npm publish --ignore-scripts'];
    $push_image = ['uses' => 'docker/build-push-action@0000000000000000000000000000000000000000', 'with' => ['push' => TRUE]];
    $build_image = ['uses' => 'docker/build-push-action@0000000000000000000000000000000000000000', 'with' => ['push' => FALSE]];
    $docker_login = ['uses' => 'docker/login-action@0000000000000000000000000000000000000000', 'with' => ['username' => '${{ secrets.DOCKER_USER }}', 'password' => '${{ secrets.DOCKER_PASS }}']];
    $sign = ['env' => ['GPG_PRIVATE_KEY' => '${{ secrets.GPG_PRIVATE_KEY }}'], 'run' => 'gpg --import'];
    $unapproved = 'release.yml: job "publish" publishes without waiting for the approval of the "release" environment.';

    yield 'upload in the release environment' => [['on' => $tags, 'jobs' => ['publish' => ['environment' => 'release', 'steps' => [$upload]]]], []];
    yield 'upload in the release environment as a map' => [['on' => $tags, 'jobs' => ['publish' => ['environment' => ['name' => 'release'], 'steps' => [$upload]]]], []];
    yield 'upload without an environment' => [['on' => $tags, 'jobs' => ['publish' => ['steps' => [$upload]]]], [$unapproved]];
    yield 'upload in another environment' => [['on' => $tags, 'jobs' => ['publish' => ['environment' => 'docker', 'steps' => [$upload]]]], [$unapproved]];
    yield 'upload after an approved job' => [['on' => $tags, 'jobs' => ['build' => ['environment' => 'release', 'steps' => []], 'publish' => ['needs' => 'build', 'steps' => [$upload]]]], []];
    yield 'upload after a chain from an approved job' => [['on' => $tags, 'jobs' => ['publish' => ['needs' => ['check'], 'steps' => [$upload]], 'check' => ['needs' => ['build'], 'steps' => []], 'build' => ['environment' => 'release', 'steps' => []]]], []];
    yield 'upload after an unapproved job' => [['on' => $tags, 'jobs' => ['build' => ['steps' => []], 'publish' => ['needs' => 'build', 'steps' => [$upload]]]], [$unapproved]];
    yield 'npm publish without an environment' => [['on' => $tags, 'jobs' => ['publish' => ['steps' => [$publish_npm]]]], [$unapproved]];
    yield 'image push without an environment' => [['on' => $tags, 'jobs' => ['publish' => ['steps' => [$push_image]]]], [$unapproved]];
    yield 'image build without a push' => [['on' => $tags, 'jobs' => ['publish' => ['steps' => [$build_image]]]], []];
    yield 'image push on a branch' => [['on' => $branches, 'jobs' => ['publish' => ['steps' => [$push_image]]]], []];
    yield 'Docker Hub credentials in the canary environment' => [['on' => $branches, 'jobs' => ['canary' => ['environment' => 'canary', 'steps' => [$docker_login, $push_image]]]], []];
    yield 'Docker Hub credentials without an environment' => [['on' => $branches, 'jobs' => ['canary' => ['steps' => [$docker_login]]]], ['release.yml: job "canary" reads "DOCKER_USER" outside the "release" or "canary" environment.', 'release.yml: job "canary" reads "DOCKER_PASS" outside the "release" or "canary" environment.']];
    yield 'signing key in the canary environment' => [['on' => $branches, 'jobs' => ['canary' => ['environment' => 'canary', 'steps' => [$sign]]]], ['release.yml: job "canary" reads "GPG_PRIVATE_KEY" outside the "release" environment.']];
    yield 'upload after an approved job that may be skipped' => [['on' => $tags, 'jobs' => ['build' => ['environment' => 'release', 'steps' => []], 'publish' => ['needs' => 'build', 'if' => '${{ always() }}', 'steps' => [$upload]]]], [$unapproved]];
    yield 'upload after an approved job that may fail' => [['on' => $tags, 'jobs' => ['build' => ['environment' => 'release', 'steps' => []], 'publish' => ['needs' => 'build', 'if' => 'failure() || success()', 'steps' => [$upload]]]], [$unapproved]];
    yield 'upload after an approved job with a plain condition' => [['on' => $tags, 'jobs' => ['build' => ['environment' => 'release', 'steps' => []], 'publish' => ['needs' => 'build', 'if' => "github.ref_type == 'tag'", 'steps' => [$upload]]]], []];
    yield 'signing key by index' => [['on' => $branches, 'jobs' => ['test' => ['steps' => [['env' => ['KEY' => "\${{ secrets['GPG_PRIVATE_KEY'] }}"], 'run' => 'true']]]]], ['release.yml: job "test" reads "GPG_PRIVATE_KEY" outside the "release" environment.']];
    yield 'signing key in workflow env' => [['on' => $branches, 'env' => ['KEY' => '${{ secrets.GPG_PRIVATE_KEY }}'], 'jobs' => ['test' => ['steps' => [['run' => 'true']]]]], ['release.yml: job "test" reads "GPG_PRIVATE_KEY" outside the "release" environment.']];
    yield 'similar secret name' => [['on' => $branches, 'jobs' => ['test' => ['steps' => [['env' => ['TOKEN' => '${{ secrets.DOCKER_USERNAME }}'], 'run' => 'true']]]]], []];
    yield 'upload after an approved job with an overriding success condition' => [['on' => $tags, 'jobs' => ['build' => ['environment' => 'release', 'steps' => []], 'publish' => ['needs' => 'build', 'if' => '${{ success() || true }}', 'steps' => [$upload]]]], [$unapproved]];
    yield 'upload on an unfiltered push' => [['on' => 'push', 'jobs' => ['publish' => ['steps' => [$upload]]]], [$unapproved]];
    yield 'upload on a push in an event list' => [['on' => ['push', 'pull_request'], 'jobs' => ['publish' => ['steps' => [$upload]]]], [$unapproved]];
    yield 'upload on a push without filters' => [['on' => ['push' => NULL], 'jobs' => ['publish' => ['steps' => [$upload]]]], [$unapproved]];
    yield 'upload on a push with ignored tags' => [['on' => ['push' => ['tags-ignore' => ['v*']]], 'jobs' => ['publish' => ['steps' => [$upload]]]], [$unapproved]];
    yield 'upload on a push with ignored branches' => [['on' => ['push' => ['branches-ignore' => ['main']]], 'jobs' => ['publish' => ['steps' => [$upload]]]], []];
    yield 'image push by expression' => [['on' => $tags, 'jobs' => ['publish' => ['steps' => [['uses' => $push_image['uses'], 'with' => ['push' => '${{ true }}']]]]]], [$unapproved]];
    yield 'image build by default' => [['on' => $tags, 'jobs' => ['publish' => ['steps' => [['uses' => $push_image['uses'], 'with' => ['load' => TRUE]]]]]], []];
  }

  /**
   * @param array<mixed> $workflow
   *   The parsed workflow.
   *
   * @return list<string>
   *   1 message per violation.
   */
  protected static function environmentViolations(string $name, array $workflow): array {
    $jobs = is_array($workflow['jobs'] ?? NULL) ? $workflow['jobs'] : [];
    $on_tag = self::runsOnTagPush(self::triggers($workflow));

    // A job that needs an approved job runs only after the approval, unless a
    // status function in its condition lets it run after a skipped or failed
    // dependency.
    $approved = [];

    do {
      $count = count($approved);

      foreach ($jobs as $job_id => $job) {
        if (!is_array($job) || in_array($job_id, $approved, TRUE)) {
          continue;
        }

        $needs = is_array($job['needs'] ?? NULL) ? $job['needs'] : [$job['needs'] ?? NULL];
        $needs = array_filter($needs, is_string(...));

        $condition = is_string($job['if'] ?? NULL) ? $job['if'] : '';
        $waits = preg_match('/\b(always|failure|cancelled|success)\(\)/', $condition) !== 1 && array_intersect($needs, $approved) !== [];

        if (self::environmentName($job) === 'release' || $waits) {
          $approved[] = $job_id;
        }
      }
    } while (count($approved) > $count);

    $violations = [];

    foreach ($jobs as $job_id => $job) {
      if (!is_array($job)) {
        continue;
      }

      $location = sprintf('%s: job "%s"', $name, $job_id);

      if ($on_tag && self::publishes($job) && !in_array($job_id, $approved, TRUE)) {
        $violations[] = $location . ' publishes without waiting for the approval of the "release" environment.';
      }

      // A workflow-level env value reaches every job.
      $encoded = json_encode($workflow['env'] ?? []) . json_encode($job);

      foreach (self::SECRET_ENVIRONMENTS as $secret => $environments) {
        if (preg_match('/secrets(\.' . $secret . '\b|\[\W*' . $secret . '\W*\])/', $encoded) === 1 && !in_array(self::environmentName($job), $environments, TRUE)) {
          $violations[] = sprintf('%s reads "%s" outside the "%s" environment.', $location, $secret, implode('" or "', $environments));
        }
      }
    }

    return $violations;
  }

  /**
   * @param array<mixed> $workflow
   *   The parsed workflow.
   * @param list<string> $expected
   *   The expected violation messages.
   */
  #[DataProvider('dataProviderForkViolations')]
  public function testForkViolations(array $workflow, array $expected): void {
    $this->assertSame($expected, self::forkViolations('test.yml', $workflow));
  }

  public static function dataProviderForkViolations(): \Iterator {
    $pull_request = ['pull_request' => ['branches' => ['main']], 'push' => ['branches' => ['main']]];
    $upload = ['name' => 'Upload', 'env' => ['CODECOV_TOKEN' => '${{ secrets.CODECOV_TOKEN }}'], 'run' => 'true'];
    $runs_on_forks = 'test.yml: job "test" step "Upload" reads a secret on a pull request from a fork.';

    yield 'step skips forks' => [['on' => $pull_request, 'jobs' => ['test' => ['steps' => [[...$upload, 'if' => "matrix.os == 'ubuntu-latest' && !github.event.pull_request.head.repo.fork"]]]]], []];
    yield 'job skips forks' => [['on' => $pull_request, 'jobs' => ['test' => ['if' => '${{ !github.event.pull_request.head.repo.fork }}', 'steps' => [$upload]]]], []];
    yield 'step runs on forks' => [['on' => $pull_request, 'jobs' => ['test' => ['steps' => [$upload]]]], [$runs_on_forks]];
    yield 'step with another condition runs on forks' => [['on' => $pull_request, 'jobs' => ['test' => ['steps' => [[...$upload, 'if' => "env.CODECOV_TOKEN != ''"]]]]], [$runs_on_forks]];
    yield 'pull_request_target' => [['on' => ['pull_request_target' => NULL], 'jobs' => ['test' => ['steps' => [$upload]]]], [$runs_on_forks]];
    yield 'no pull request trigger' => [['on' => ['push' => ['branches' => ['main']]], 'jobs' => ['test' => ['steps' => [$upload]]]], []];
    yield 'GITHUB_TOKEN only' => [['on' => $pull_request, 'jobs' => ['test' => ['steps' => [['name' => 'Upload', 'uses' => 'a/b@0000000000000000000000000000000000000000', 'with' => ['token' => '${{ secrets.GITHUB_TOKEN }}']]]]]], []];
    yield 'secret in job env' => [['on' => $pull_request, 'jobs' => ['test' => ['env' => ['TOKEN' => '${{ secrets.CODECOV_TOKEN }}'], 'steps' => [['name' => 'Build', 'run' => 'true']]]]], ['test.yml: job "test" reads a secret on a pull request from a fork.']];
    yield 'job on push events only' => [['on' => $pull_request, 'jobs' => ['test' => ['if' => "github.event_name == 'push'", 'steps' => [$upload]]]], []];
    yield 'job on push events to 1 branch' => [['on' => $pull_request, 'jobs' => ['test' => ['if' => "github.event_name == 'push' && github.ref_name == 'main'", 'steps' => [$upload]]]], []];
    yield 'job on push events to 1 branch or another event' => [['on' => $pull_request, 'jobs' => ['test' => ['if' => "github.event_name == 'push' && github.ref_name == 'main' || github.actor == 'yoda'", 'steps' => [$upload]]]], [$runs_on_forks]];
    yield 'job on push or another event' => [['on' => $pull_request, 'jobs' => ['test' => ['if' => "github.event_name == 'push' || github.event_name == 'pull_request'", 'steps' => [$upload]]]], [$runs_on_forks]];
    yield 'secret by index' => [['on' => $pull_request, 'jobs' => ['test' => ['steps' => [['name' => 'Upload', 'env' => ['TOKEN' => "\${{ secrets['CODECOV_TOKEN'] }}"], 'run' => 'true']]]]], [$runs_on_forks]];
    yield 'single pull request event' => [['on' => 'pull_request', 'jobs' => ['test' => ['steps' => [$upload]]]], [$runs_on_forks]];
    yield 'pull request in an event list' => [['on' => ['push', 'pull_request'], 'jobs' => ['test' => ['steps' => [$upload]]]], [$runs_on_forks]];
    yield 'secret in workflow env' => [['on' => $pull_request, 'env' => ['TOKEN' => '${{ secrets.CODECOV_TOKEN }}'], 'jobs' => ['test' => ['steps' => [['name' => 'Build', 'run' => 'true']]]]], ['test.yml: job "test" reads a secret on a pull request from a fork.']];
    yield 'fork guard defeated by another condition' => [['on' => $pull_request, 'jobs' => ['test' => ['steps' => [[...$upload, 'if' => "!github.event.pull_request.head.repo.fork || github.event_name == 'pull_request'"]]]]], [$runs_on_forks]];
  }

  /**
   * Checks that a pull request from a fork runs no step that reads a secret.
   *
   * GitHub passes no secrets to a pull request from a fork, so such a step
   * fails or runs without its secret.
   *
   * @param array<mixed> $workflow
   *   The parsed workflow.
   *
   * @return list<string>
   *   1 message per violation.
   */
  protected static function forkViolations(string $name, array $workflow): array {
    $triggers = self::triggers($workflow);

    if (!array_key_exists('pull_request', $triggers) && !array_key_exists('pull_request_target', $triggers)) {
      return [];
    }

    $jobs = is_array($workflow['jobs'] ?? NULL) ? $workflow['jobs'] : [];
    $violations = [];

    foreach ($jobs as $job_id => $job) {
      if (!is_array($job) || self::skipsForks($job)) {
        continue;
      }

      $location = sprintf('%s: job "%s"', $name, $job_id);

      // A workflow-level env value reaches every job.
      if (self::readsSecret(['workflow_env' => $workflow['env'] ?? [], 'env' => $job['env'] ?? [], 'secrets' => $job['secrets'] ?? []])) {
        $violations[] = $location . ' reads a secret on a pull request from a fork.';
        continue;
      }

      $steps = is_array($job['steps'] ?? NULL) ? $job['steps'] : [];

      foreach ($steps as $index => $step) {
        if (!is_array($step) || self::skipsForks($step) || !self::readsSecret($step)) {
          continue;
        }

        $violations[] = sprintf('%s step "%s" reads a secret on a pull request from a fork.', $location, is_string($step['name'] ?? NULL) ? $step['name'] : $index);
      }
    }

    return $violations;
  }

  /**
   * @param array<mixed> $workflow
   *   The parsed workflow.
   * @param list<string> $expected
   *   The expected violation messages.
   */
  #[DataProvider('dataProviderConcurrencyViolations')]
  public function testConcurrencyViolations(array $workflow, array $expected): void {
    $this->assertSame($expected, self::concurrencyViolations('test.yml', $workflow));
  }

  public static function dataProviderConcurrencyViolations(): \Iterator {
    $concurrency = self::PULL_REQUEST_CONCURRENCY;
    $violation = 'test.yml: "concurrency" does not cancel only the outdated run of a pull request.';

    yield 'pull request with the settings' => [['on' => ['pull_request' => ['branches' => ['main']]], 'concurrency' => $concurrency], []];
    yield 'pull request without the settings' => [['on' => ['pull_request' => ['branches' => ['main']]]], [$violation]];
    yield 'pull request in an event list' => [['on' => ['push', 'pull_request']], [$violation]];
    yield 'pull_request_target without the settings' => [['on' => ['pull_request_target' => NULL]], [$violation]];
    yield 'group shared by the runs of a branch' => [['on' => 'pull_request', 'concurrency' => ['group' => '${{ github.workflow }}-${{ github.ref }}'] + $concurrency], [$violation]];
    yield 'outdated run not cancelled' => [['on' => 'pull_request', 'concurrency' => ['cancel-in-progress' => FALSE] + $concurrency], [$violation]];
    yield 'group only' => [['on' => 'pull_request', 'concurrency' => $concurrency['group']], [$violation]];
    yield 'settings in another order' => [['on' => 'pull_request', 'concurrency' => array_reverse($concurrency)], []];
    yield 'pull request types with a push' => [['on' => ['pull_request' => ['types' => ['opened', 'synchronize']]]], [$violation]];
    yield 'single pull request type with a push' => [['on' => ['pull_request' => ['types' => 'synchronize']]], [$violation]];
    yield 'pull request types without a push' => [['on' => ['pull_request' => ['types' => ['opened', 'reopened']]]], []];
    yield 'no pull request trigger' => [['on' => ['push' => ['branches' => ['main']]]], []];
  }

  /**
   * Checks that a push to a pull request cancels only its outdated run.
   *
   * @param array<mixed> $workflow
   *   The parsed workflow.
   *
   * @return list<string>
   *   1 message per violation.
   */
  protected static function concurrencyViolations(string $name, array $workflow): array {
    $triggers = self::triggers($workflow);

    foreach (['pull_request', 'pull_request_target'] as $event) {
      if (!array_key_exists($event, $triggers)) {
        continue;
      }

      // GitHub includes "synchronize", the push event, in the default types.
      $types = is_array($triggers[$event]) ? $triggers[$event]['types'] ?? 'synchronize' : 'synchronize';

      if (!in_array('synchronize', (array) $types, TRUE)) {
        continue;
      }

      $concurrency = is_array($workflow['concurrency'] ?? NULL) ? $workflow['concurrency'] : [];
      ksort($concurrency);

      $expected = self::PULL_REQUEST_CONCURRENCY;
      ksort($expected);

      return $concurrency === $expected ? [] : [sprintf('%s: "concurrency" does not cancel only the outdated run of a pull request.', $name)];
    }

    return [];
  }

  /**
   * @param array<mixed> $item
   *   A parsed job or step.
   */
  protected static function skipsForks(array $item): bool {
    $condition = is_string($item['if'] ?? NULL) ? $item['if'] : '';

    // An "||" can make the condition true on a fork whatever the guard says.
    if (str_contains($condition, '!github.event.pull_request.head.repo.fork') && !str_contains($condition, '||')) {
      return TRUE;
    }

    // A job limited to push events never runs for a pull request.
    return preg_match("/^(\\$\\{\\{\\s*)?github\\.event_name == 'push'( && [^|]+?)?(\\s*\\}\\})?$/", trim($condition)) === 1;
  }

  /**
   * Checks whether a job or step reads a secret other than 'GITHUB_TOKEN'.
   *
   * @param array<mixed> $item
   *   A parsed job or step.
   */
  protected static function readsSecret(array $item): bool {
    preg_match_all('/secrets(?:\.(\w+)|\[\W*(\w+)\W*\])/', (string) json_encode($item), $matches, PREG_SET_ORDER);

    foreach ($matches as $match) {
      if (($match[1] ?? '') . ($match[2] ?? '') !== 'GITHUB_TOKEN') {
        return TRUE;
      }
    }

    return FALSE;
  }

  /**
   * Reads the events of a workflow as a map of event name to its filters.
   *
   * The "on" key takes a single event, a list of events or a map.
   *
   * @param array<mixed> $workflow
   *   The parsed workflow.
   *
   * @return array<string, mixed>
   *   The filters of each event, or NULL for an event without filters.
   */
  protected static function triggers(array $workflow): array {
    $on = $workflow['on'] ?? NULL;

    if (is_string($on)) {
      return [$on => NULL];
    }

    if (!is_array($on)) {
      return [];
    }

    if (array_is_list($on)) {
      return array_fill_keys(array_filter($on, is_string(...)), NULL);
    }

    return array_filter($on, is_string(...), ARRAY_FILTER_USE_KEY);
  }

  /**
   * Checks whether a push of a tag starts the workflow.
   *
   * A push without filters, or with only tag filters, runs on a tag too.
   *
   * @param array<string, mixed> $triggers
   *   The events from triggers().
   */
  protected static function runsOnTagPush(array $triggers): bool {
    if (!array_key_exists('push', $triggers)) {
      return FALSE;
    }

    $push = $triggers['push'];

    if (!is_array($push)) {
      return TRUE;
    }

    if (isset($push['tags']) || isset($push['tags-ignore'])) {
      return TRUE;
    }

    return !isset($push['branches']) && !isset($push['branches-ignore']);
  }

  /**
   * @param array<mixed> $job
   *   The parsed job.
   */
  protected static function environmentName(array $job): ?string {
    $environment = $job['environment'] ?? NULL;

    if (is_array($environment)) {
      $environment = $environment['name'] ?? NULL;
    }

    return is_string($environment) ? $environment : NULL;
  }

  /**
   * Checks whether a job publishes a release, a package or an image.
   *
   * @param array<mixed> $job
   *   The parsed job.
   */
  protected static function publishes(array $job): bool {
    $steps = is_array($job['steps'] ?? NULL) ? $job['steps'] : [];

    foreach ($steps as $step) {
      if (!is_array($step)) {
        continue;
      }

      $run = is_string($step['run'] ?? NULL) ? $step['run'] : '';

      if (preg_match('/gh release (upload|edit|create)|npm publish/', $run) === 1) {
        return TRUE;
      }

      $with = is_array($step['with'] ?? NULL) ? $step['with'] : [];

      if (is_string($step['uses'] ?? NULL) && str_starts_with($step['uses'], 'docker/build-push-action@') && !in_array($with['push'] ?? FALSE, [FALSE, 'false'], TRUE)) {
        return TRUE;
      }
    }

    return FALSE;
  }

  /**
   * @return list<string>
   *   1 message per violation.
   */
  protected static function usesViolations(string $location, string $uses): array {
    if (str_starts_with($uses, './') || str_starts_with($uses, 'docker://')) {
      return [];
    }

    if (preg_match('/^[^@\s]+@[0-9a-f]{40}$/', $uses) === 1) {
      return [];
    }

    return [sprintf('%s uses "%s", which is not pinned to a commit SHA.', $location, $uses)];
  }

  /**
   * @return list<string>
   *   1 message per violation.
   */
  protected static function runViolations(string $location, string $run, bool $npm_locked = TRUE): array {
    $violations = [];

    foreach (self::shellCommands($run) as $command) {
      $words = preg_split('/\s+/', $command) ?: [];

      if (in_array('npm', $words, TRUE) && array_intersect($words, ['install', 'i', 'ci', 'add']) !== [] && !in_array('--ignore-scripts', $words, TRUE)) {
        $violations[] = sprintf('%s runs "%s" without "--ignore-scripts".', $location, $command);
      }

      // A global install fetches a tool, not the project's locked dependencies,
      // and 'npm ci' refuses to run without a lock file.
      if ($npm_locked && in_array('npm', $words, TRUE) && array_intersect($words, ['install', 'i', 'add']) !== [] && array_intersect($words, ['-g', '--global']) === []) {
        $violations[] = sprintf('%s runs "%s" instead of "npm ci".', $location, $command);
      }

      if (in_array('composer', $words, TRUE) && array_intersect($words, ['install', 'update', 'require']) !== [] && !in_array('--no-scripts', $words, TRUE)) {
        $violations[] = sprintf('%s runs "%s" without "--no-scripts".', $location, $command);
      }
    }

    return $violations;
  }

  /**
   * Splits a "run" script into its separate shell commands.
   *
   * Expressions are blanked first, as their "&&" and "||" are not shell
   * operators, and continued lines are joined into 1 command.
   *
   * @return list<string>
   *   The trimmed, non-empty commands.
   */
  protected static function shellCommands(string $run): array {
    $script = (string) preg_replace('/\$\{\{.*?\}\}/s', 'EXPRESSION', $run);
    $script = (string) preg_replace('/\\\\\R/', ' ', $script);

    $commands = preg_split('/&&|\|\||[;|]|\R/', $script) ?: [];

    return array_values(array_filter(array_map(trim(...), $commands), static fn(string $command): bool => $command !== ''));
  }

}
