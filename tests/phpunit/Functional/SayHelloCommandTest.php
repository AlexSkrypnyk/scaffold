<?php

declare(strict_types=1);

namespace YourNamespace\YourProject\Tests\Functional;

use AlexSkrypnyk\PhpunitHelpers\Traits\ApplicationTrait;
use AlexSkrypnyk\PhpunitHelpers\Traits\AssertArrayTrait;
use PHPUnit\Framework\Attributes\CoversMethod;
use PHPUnit\Framework\Attributes\Group;
use PHPUnit\Framework\TestCase;
use YourNamespace\YourProject\Command\SayHelloCommand;

/**
 * Functional test for the SayHelloCommand class.
 */
#[CoversMethod(SayHelloCommand::class, 'execute')]
#[CoversMethod(SayHelloCommand::class, 'configure')]
#[Group('command')]
final class SayHelloCommandTest extends TestCase {

  use ApplicationTrait;
  use AssertArrayTrait;

  public function testExecute(): void {
    $this->applicationInitFromCommand(SayHelloCommand::class);

    $output = $this->applicationRun();
    $this->assertStringContainsString('Hello, Symfony console!', $output);
  }

}
