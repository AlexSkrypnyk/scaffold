@@ -76,10 +76,12 @@
 | `--option1` | `default1`    | Option with a default value.       |
 | `--option2` | None          | Flag that takes no value.          |
 
-Run the Node.js script:
+Compile and run the Node.js script:
 
 ```bash
-./nodejs-script value/of/argument
+npm install
+npm run build
+node dist/nodejs-script.js value/of/argument
 ```
 
 Run the shell script:
