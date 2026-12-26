import js from '@eslint/js';
import prettierConfig from 'eslint-config-prettier';
import { defineConfig } from 'eslint/config';
import globals from 'globals';
import tseslint from 'typescript-eslint';

export default defineConfig([
  {
    ignores: ['docs/**', 'node_modules/**', 'vendor/**', 'dist/**', '.logs/**'],
  },
  {
    files: ['nodejs-script.ts', 'tests/nodejs/**/*.js', 'eslint.config.js'],
    extends: [js.configs.recommended],
    languageOptions: {
      ecmaVersion: 2023,
      sourceType: 'module',
      globals: {
        ...globals.node,
      },
    },
  },
  {
    files: ['nodejs-script.ts'],
    extends: [tseslint.configs.recommended],
  },
  prettierConfig,
]);
