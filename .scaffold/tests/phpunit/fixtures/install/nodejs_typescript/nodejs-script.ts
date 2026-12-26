#!/usr/bin/env node

/**
 * @file
 * NodeJS CLI script template.
 *
 * -----------------------------------------------------------------------------
 * TypeScript script template for single-file CLI scripts without dependency on
 * external packages.
 *
 * To adopt script template:
 * - Replace "NodeJS CLI script template" with the script's human name.
 * - Replace "nodejs-script" with the script's file name.
 * - Update the argument count check as needed.
 * - Update the printHelp() content.
 * - Copy '/tests/nodejs' directory into the project and update
 *   script.test.js to the script's file name.
 * - Remove this block of comments.
 * -----------------------------------------------------------------------------
 *
 * Environment variables:
 * - SCRIPT_QUIET: Set to '1' to suppress verbose messages.
 * - SCRIPT_RUN_SKIP: Set to '1' to skip running of the script. Useful when
 *   unit-testing or importing this file from other files.
 *
 * Usage:
 * @code
 * npm run build
 * node dist/nodejs-script.js value/of/argument
 * @endcode
 */

import { existsSync, realpathSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

/**
 * Internal buffer of verbose messages.
 */
const buffer: string[] = [];

/**
 * Main functionality.
 *
 * @param argv
 *   Array of arguments.
 * @param argc
 *   Number of arguments.
 */
export function main(argv: string[], argc: number): void {
  if (['help', '--help', '-h', '-?'].some((flag) => argv.includes(flag))) {
    printHelp();

    return;
  }

  if (argc < 2 || argc > 2) {
    throw new Error('Please provide a value of the first argument.');
  }

  // Add the script logic here.
  verbose(`Would execute script business logic with argument ${argv[1]}.`);
}

/**
 * Print help.
 */
export function printHelp(): void {
  const scriptName = path.basename(fileURLToPath(import.meta.url));
  const out = `NodeJS CLI script template.
---------------------------

Arguments:
  value/of/argument     Value of the first argument.

Options:
  --help                This help.

Examples:
  node ${scriptName} value/of/argument
`;

  verbose(out);
}

/**
 * Show a verbose message and record messages into internal buffer.
 *
 * @param string
 *   Message to print.
 *
 * @return
 *   Array of messages.
 */
export function verbose(string: string): string[] {
  buffer.push(string);

  // Treat an unset or '0' value as not quiet, so only an explicit non-'0'
  // value suppresses the output.
  const quiet = process.env.SCRIPT_QUIET;
  if (!quiet || quiet === '0') {
    /* c8 ignore next */
    process.stdout.write(buffer[buffer.length - 1]);
  }

  return buffer;
}

/**
 * Check whether Node.js runs this file directly.
 *
 * npm links the script into 'node_modules/.bin', so both paths are resolved
 * before they are compared.
 *
 * @return
 *   True when this file is the entry point, false when it is imported.
 */
function isEntryPoint(): boolean {
  const entry = process.argv[1];

  if (!entry || !existsSync(entry)) {
    return false;
  }

  return realpathSync(entry) === realpathSync(fileURLToPath(import.meta.url));
}

/* c8 ignore start */
if (isEntryPoint() && process.env.SCRIPT_RUN_SKIP !== '1') {
  try {
    // Drop the Node executable and keep the script path as the first element,
    // so that argv[1] is the first user-provided argument.
    const argv = process.argv.slice(1);
    // main() throws on error instead of returning an exit code.
    main(argv, argv.length);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    verbose(`\nERROR: ${message}\n`);
    process.exitCode = 1;
  }
}
/* c8 ignore stop */
