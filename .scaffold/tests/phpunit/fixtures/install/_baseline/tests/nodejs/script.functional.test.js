/**
 * @file
 * Functional tests for nodejs-script.
 */

import assert from 'node:assert';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { test } from 'node:test';
import { pathToFileURL } from 'node:url';
import { SCRIPT, runScript } from './_helper.js';

const EXIT_SUCCESS = 0;
const EXIT_ERROR = 1;

const TMP = path.join(import.meta.dirname, '..', '..', '.artifacts', 'tmp');

/**
 * Create a temporary directory and remove it after the test.
 *
 * @param {import('node:test').TestContext} t
 *   Test context.
 *
 * @return {string}
 *   Path to the directory.
 */
function createTmpDir(t) {
  fs.mkdirSync(TMP, { recursive: true });
  const dir = fs.mkdtempSync(path.join(TMP, 'nodejs-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));

  return dir;
}

const cases = [
  { args: 'help', code: EXIT_SUCCESS, expected: 'NodeJS CLI script template.' },
  {
    args: '--help',
    code: EXIT_SUCCESS,
    expected: 'NodeJS CLI script template.',
  },
  { args: '-h', code: EXIT_SUCCESS, expected: 'NodeJS CLI script template.' },
  { args: '-?', code: EXIT_SUCCESS, expected: 'NodeJS CLI script template.' },
  {
    args: '-help',
    code: EXIT_SUCCESS,
    expected: 'Would execute script business logic with argument -help.',
  },
  {
    args: '',
    code: EXIT_ERROR,
    expected: 'Please provide a value of the first argument.',
  },
  {
    args: 'testarg1',
    code: EXIT_SUCCESS,
    expected: 'Would execute script business logic with argument testarg1.',
  },
  {
    args: ['testarg1', 'testarg2'],
    code: EXIT_ERROR,
    expected: 'Please provide a value of the first argument.',
  },
];

for (const item of cases) {
  test(`nodejs-script with ${JSON.stringify(item.args)}`, () => {
    const result = runScript(item.args);
    assert.strictEqual(result.code, item.code);
    assert.ok(
      result.output.includes(item.expected),
      `Expected output to contain "${item.expected}".`,
    );
  });
}

test('nodejs-script runs on its own outside the project', (t) => {
  const dir = createTmpDir(t);
  const script = path.join(dir, 'nodejs-script');

  fs.copyFileSync(SCRIPT, script);
  // Node.js treats a manifest without a "type" like a missing one, so this file
  // hides the project manifest that declares ES modules.
  fs.writeFileSync(path.join(dir, 'package.json'), '{}');

  const result = runScript('testarg1', { script });
  assert.strictEqual(result.code, EXIT_SUCCESS);
  assert.ok(result.output.includes('with argument testarg1.'));
});

test(
  'nodejs-script runs through a symbolic link',
  { skip: process.platform === 'win32' },
  (t) => {
    const script = path.join(createTmpDir(t), 'linked-script');
    fs.symlinkSync(SCRIPT, script);

    const result = runScript('testarg1', { script });
    assert.strictEqual(result.code, EXIT_SUCCESS);
    assert.ok(result.output.includes('with argument testarg1.'));
  },
);

test('nodejs-script does not run with SCRIPT_RUN_SKIP', () => {
  const result = runScript('testarg1', { env: { SCRIPT_RUN_SKIP: '1' } });
  assert.strictEqual(result.code, EXIT_SUCCESS);
  assert.strictEqual(result.output, '');
});

test('nodejs-script does not run when Node.js has no entry file', () => {
  const url = JSON.stringify(pathToFileURL(SCRIPT).href);
  const result = spawnSync('node', ['--eval', `import(${url})`], {
    encoding: 'utf8',
    env: { ...process.env, SCRIPT_RUN_SKIP: '0', SCRIPT_QUIET: '0' },
  });

  assert.strictEqual(result.status, EXIT_SUCCESS, result.stderr);
  assert.strictEqual(result.stdout, '');
});
