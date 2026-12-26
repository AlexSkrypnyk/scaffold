/**
 * @file
 * Unit tests for nodejs-script.
 */

import assert from 'node:assert';
import { test } from 'node:test';
import { runMain } from './_helper.js';

const cases = [
  { args: 'help', expected: 'NodeJS CLI script template.' },
  { args: '--help', expected: 'NodeJS CLI script template.' },
  { args: '-h', expected: 'NodeJS CLI script template.' },
  { args: '-?', expected: 'NodeJS CLI script template.' },
  {
    args: '-help',
    expected: 'Would execute script business logic with argument -help.',
  },
  { args: '', error: 'Please provide a value of the first argument.' },
  {
    args: 'testarg1',
    expected: 'Would execute script business logic with argument testarg1.',
  },
  {
    args: ['testarg1', 'testarg2'],
    error: 'Please provide a value of the first argument.',
  },
];

for (const item of cases) {
  test(`main() with ${JSON.stringify(item.args)}`, async () => {
    if (item.error) {
      await assert.rejects(runMain(item.args), { message: item.error });

      return;
    }

    const output = await runMain(item.args);
    assert.ok(
      output.some((line) => line.includes(item.expected)),
      `Expected output to contain "${item.expected}".`,
    );
  });
}
