@@ -8,12 +8,12 @@
 
 /** @type {import('@docusaurus/types').Config} */
 const config = {
-  title: 'ForceCrystal',
-  tagline: 'ForceCrystal documentation',
+  title: 'StarForge',
+  tagline: 'StarForge documentation',
   favicon: 'img/logo.svg',
 
   // Set the production url of your site here
-  url: 'https://force-crystal.dev/',
+  url: 'https://star-forge.dev/',
   // Set the /<baseUrl>/ pathname under which your site is served
   // For GitHub pages deployment, it is often '/<projectName>/'
   baseUrl: '/',
@@ -20,7 +20,7 @@
 
   // GitHub pages deployment config.
   organizationName: 'yourorganization',
-  projectName: 'force-crystal',
+  projectName: 'star-forge',
 
   onBrokenLinks: 'throw',
   onBrokenMarkdownLinks: 'warn',
@@ -44,7 +44,7 @@
           path: 'content',
           // Please change this to your repo.
           // Remove this to remove the "edit this page" links.
-          editUrl: 'https://github.com/yodashut/force-crystal/tree/main/docs/',
+          editUrl: 'https://github.com/jeditemple/star-forge/tree/main/docs/',
         },
         blog: false,
         theme: {
@@ -95,7 +95,7 @@
       image: 'img/social-card.jpg',
       navbar: {
         logo: {
-          alt: 'force-crystal Logo',
+          alt: 'star-forge Logo',
           src: 'img/logo.svg',
           srcDark: 'img/logo-dark.svg',
         },
@@ -102,12 +102,12 @@
         items: [
           {
             label: 'Download',
-            href: 'https://github.com/yodashut/force-crystal/releases/latest',
+            href: 'https://github.com/jeditemple/star-forge/releases/latest',
             position: 'right',
             title: 'Download the latest version',
           },
           {
-            href: 'https://github.com/yodashut/force-crystal',
+            href: 'https://github.com/jeditemple/star-forge',
             label: 'GitHub',
             position: 'right',
             title: 'View source on GitHub',
@@ -123,10 +123,10 @@
         links: [
           {
             label: 'GitHub',
-            href: 'https://github.com/yodashut/force-crystal',
+            href: 'https://github.com/jeditemple/star-forge',
           },
         ],
-        copyright: `Version: ${process.env.RELEASE_VERSION || 'development'} <br/> Copyright ©${new Date().getFullYear()} Luke Skywalker. Built with Docusaurus.`,
+        copyright: `Version: ${process.env.RELEASE_VERSION || 'development'} <br/> Copyright ©${new Date().getFullYear()} Obi-Wan Kenobi. Built with Docusaurus.`,
       },
       prism: {
         theme: prismThemes.github,
