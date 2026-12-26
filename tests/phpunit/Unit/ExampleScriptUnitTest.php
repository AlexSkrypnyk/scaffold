<?php

declare(strict_types=1);

namespace YourNamespace\YourProject\Tests\Unit;

use PHPUnit\Framework\Attributes\CoversFunction;
use PHPUnit\Framework\Attributes\DataProvider;
use PHPUnit\Framework\Attributes\Group;

/**
 * Unit tests for php-script.
 */
#[CoversFunction('main')]
#[CoversFunction('print_help')]
#[CoversFunction('verbose')]
#[Group('scripts')]
final class ExampleScriptUnitTest extends ScriptUnitTestCase {

  #[DataProvider('dataProviderMain')]
  public function testMain(string|array $args = [], array|string $expected_output = [], string|null $expected_exception_message = NULL): void {
    if ($expected_exception_message) {
      $this->expectException(\Exception::class);
      $this->expectExceptionMessage($expected_exception_message);
    }

    $output = $this->runMain($args);

    $expected_output = is_array($expected_output) ? $expected_output : [$expected_output];
    foreach ($expected_output as $expected_output_string) {
      $this->assertArrayContainsString($expected_output_string, $output);
    }
  }

  public static function dataProviderMain(): \Iterator {
    yield ['help', 'PHP CLI script template.'];
    yield ['--help', 'PHP CLI script template.'];
    yield ['-h', 'PHP CLI script template.'];
    yield ['-?', 'PHP CLI script template.'];
    yield ['-help', 'Would execute script business logic with argument -help.'];
    yield ['', [], 'Please provide a value of the first argument.'];
    yield ['testarg1', 'Would execute script business logic with argument testarg1.'];
    yield ['50%s', 'Would execute script business logic with argument 50%s.'];
    yield [['testarg1', 'testarg2'], [], 'Please provide a value of the first argument.'];
  }

  #[DataProvider('dataProviderVerbose')]
  public function testVerbose(string $message, array $args, string $expected): void {
    $output = verbose($message, ...$args);

    $this->assertSame($expected, end($output));
  }

  public static function dataProviderVerbose(): \Iterator {
    yield 'plain message' => ['message', [], 'message'];
    yield 'placeholder without arguments' => ['copied 50%s', [], 'copied 50%s'];
    yield 'percent sign without arguments' => ['ERROR: disk 95% full', [], 'ERROR: disk 95% full'];
    yield 'escaped percent sign without arguments' => ['100%%', [], '100%%'];
    yield 'placeholders with arguments' => ['copied %d of %s', [2, 'many'], 'copied 2 of many'];
    yield 'escaped percent sign with arguments' => ['disk %d%% full', [95], 'disk 95% full'];
    yield 'percent sign in an argument' => ['value %s', ['50%s'], 'value 50%s'];
  }

}
