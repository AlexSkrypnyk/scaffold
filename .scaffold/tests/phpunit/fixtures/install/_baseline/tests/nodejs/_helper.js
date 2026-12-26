/**
 * @file
 * Shared helpers for the nodejs-script tests.
 */

import { spawnSync } from 'node:child_process';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

/**
 * Absolute path to the script under test.
 *
 * @type {string}
 */
export const SCRIPT = path.join(
  import.meta.dirname,
  '..',
  '..',
  'nodejs-script',
);

/**
 * Number of times the script was imported.
 *
 * @type {number}
 */
let imports = 0;

/**
 * Restore an environment variable to a previous value.
 *
 * @param {string} name
 *   Environment variable name.
 * @param {string|undefined} value
 *   Value to restore, or undefined to unset it.
 */
function restoreEnv(name, value) {
  if (value === undefined) {
    delete process.env[name];
  } else {
    process.env[name] = value;
  }
}

/**
 * Run main() in-process with optional arguments and return the verbose buffer.
 *
 * The script is imported rather than executed, so main() can be invoked
 * directly and its buffered output asserted without spawning a process. A fresh
 * copy is loaded on every call so the internal buffer does not accumulate output
 * across invocations, and the environment is restored afterwards.
 *
 * @param {string|string[]} args
 *   Optional arguments to pass to the script.
 *
 * @return {Promise<string[]>}
 *   Array of output messages.
 */
export async function runMain(args = []) {
  const previousRunSkip = process.env.SCRIPT_RUN_SKIP;
  const previousQuiet = process.env.SCRIPT_QUIET;

  try {
    // Prevent the script from running on import and log output into the
    // internal buffer instead of stdout so it can be asserted.
    process.env.SCRIPT_RUN_SKIP = '1';
    process.env.SCRIPT_QUIET = '1';

    // Node.js caches a module by its URL, so a new query loads a new copy.
    imports += 1;
    const script = await import(`${pathToFileURL(SCRIPT)}?import=${imports}`);

    args = Array.isArray(args) ? args : [args];
    const argv = [SCRIPT, ...args].filter(Boolean);
    script.main(argv, argv.length);

    return script.verbose('');
  } finally {
    restoreEnv('SCRIPT_RUN_SKIP', previousRunSkip);
    restoreEnv('SCRIPT_QUIET', previousQuiet);
  }
}

/**
 * Run the script as a separate process with optional arguments.
 *
 * @param {string|string[]} args
 *   Optional arguments to pass to the script.
 * @param {{script?: string, env?: Object<string, string>}} options
 *   Optional path to run the script from and environment variables to set.
 *
 * @return {{code: number, output: string}}
 *   The exit code and the captured stdout.
 */
export function runScript(args = [], { script = SCRIPT, env = {} } = {}) {
  args = Array.isArray(args) ? args : [args];

  const result = spawnSync('node', [script, ...args.filter(Boolean)], {
    encoding: 'utf8',
    env: { ...process.env, SCRIPT_RUN_SKIP: '0', SCRIPT_QUIET: '0', ...env },
  });

  return { code: result.status, output: result.stdout };
}
