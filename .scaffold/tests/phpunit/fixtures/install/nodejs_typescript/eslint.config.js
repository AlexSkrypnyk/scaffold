@@ -1,16 +1,18 @@
 import js from '@eslint/js';
 import prettierConfig from 'eslint-config-prettier';
+import { defineConfig } from 'eslint/config';
 import globals from 'globals';
+import tseslint from 'typescript-eslint';
 
-export default [
+export default defineConfig([
   {
     ignores: ['docs/**', 'node_modules/**', 'vendor/**', 'dist/**', '.logs/**'],
   },
   {
-    files: ['nodejs-script', 'tests/nodejs/**/*.js', 'eslint.config.js'],
-    ...js.configs.recommended,
+    files: ['nodejs-script.ts', 'tests/nodejs/**/*.js', 'eslint.config.js'],
+    extends: [js.configs.recommended],
     languageOptions: {
-      ecmaVersion: 2022,
+      ecmaVersion: 2023,
       sourceType: 'module',
       globals: {
         ...globals.node,
@@ -17,5 +19,9 @@
       },
     },
   },
+  {
+    files: ['nodejs-script.ts'],
+    extends: [tseslint.configs.recommended],
+  },
   prettierConfig,
-];
+]);
