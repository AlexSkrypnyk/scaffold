@@ -7,12 +7,12 @@
 
 /** @type {import('@docusaurus/types').Config} */
 const config = {
-  title: 'ForceCrystal',
-  tagline: 'ForceCrystal documentation',
+  title: 'StarForge',
+  tagline: 'StarForge documentation',
   favicon: 'img/logo.svg',
 
   // The production URL of the site.
-  url: 'https://force-crystal.dev/',
+  url: 'https://star-forge.dev/',
   // The pathname that serves the site. A GitHub Pages site without a custom
   // domain uses '/<projectName>/'.
   baseUrl: '/',
@@ -19,7 +19,7 @@
 
   // GitHub pages deployment config.
   organizationName: 'yourorganization',
-  projectName: 'force-crystal',
+  projectName: 'star-forge',
 
   onBrokenLinks: 'throw',
   onBrokenMarkdownLinks: 'warn',
@@ -39,7 +39,7 @@
           sidebarPath: './sidebars.js',
           path: 'content',
           // Without this value, pages have no "Edit this page" link.
-          editUrl: 'https://github.com/yodashut/force-crystal/tree/main/docs/',
+          editUrl: 'https://github.com/jeditemple/star-forge/tree/main/docs/',
         },
         blog: false,
         theme: {
@@ -89,7 +89,7 @@
       image: 'img/social-card.jpg',
       navbar: {
         logo: {
-          alt: 'force-crystal Logo',
+          alt: 'star-forge Logo',
           src: 'img/logo.svg',
           srcDark: 'img/logo-dark.svg',
         },
@@ -96,12 +96,12 @@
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
@@ -117,10 +117,10 @@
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
