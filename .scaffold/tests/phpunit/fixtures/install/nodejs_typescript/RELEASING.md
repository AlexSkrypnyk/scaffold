@@ -112,6 +112,8 @@
 2. From your machine, publish the version that `package.json` holds. The workflow publishes every later version:
 
    ```bash
+   npm install
+   npm run build
    npm publish --access public
    ```
 
