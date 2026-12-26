/**
 * @file
 * Forward every address without a version to the default major version.
 *
 * The site serves each major version under its own prefix, such as '/v1/'.
 * This script runs after each build. It adds a page at '/' and at each other
 * unversioned address, which forwards to the same page of the major version in
 * DOCS_DEFAULT_MAJOR. GitHub Pages has no server-side redirects.
 */

const fs = require('node:fs');
const path = require('node:path');
const { addPolicy, buildPolicy, hashSource } = require('../plugins/content-security-policy');
const { BRANCHES, DEVELOPMENT_URL, defaultMajor } = require('./versions');

const BUILD_DIR = path.resolve(__dirname, '..', 'build');

const LLMS_FILES = ['llms.txt', 'llms-full.txt'];

// The script keeps the query and the anchor, which a refresh tag drops.
const redirectPage = (target) => {
  const script = `location.replace(${JSON.stringify(target)} + location.search + location.hash);`;
  const html = `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<title>Scaffold</title>
<link rel="canonical" href="${target}">
<script>${script}</script>
<noscript><meta http-equiv="refresh" content="0; url=${target}"></noscript>
</head>
<body><a href="${target}">Continue to the documentation</a></body>
</html>
`;

  return addPolicy(html, buildPolicy([hashSource(script)]));
};

// Returns the page directories of a major version, with '' for its first page.
const pageDirs = (buildDir, major) => {
  const root = path.join(buildDir, `v${major}`);

  if (!fs.existsSync(path.join(root, 'index.html'))) {
    return [];
  }

  return fs.readdirSync(root, { recursive: true })
    .map((file) => file.split(path.sep).join('/'))
    .filter((file) => file === 'index.html' || file.endsWith('/index.html'))
    .map((file) => file.slice(0, -'index.html'.length));
};

const writeRedirects = (env, buildDir = BUILD_DIR) => {
  const main = defaultMajor(env);
  const majors = Object.keys(BRANCHES).map(Number).sort((a, b) => (b === main) - (a === main));
  const pages = new Map(majors.map((major) => [major, pageDirs(buildDir, major)]));
  const built = majors.filter((major) => pages.get(major).length > 0);

  if (built.length === 0) {
    throw new Error(`${buildDir} holds no documentation.`);
  }

  const write = (dir, target) => {
    fs.mkdirSync(path.join(buildDir, dir), { recursive: true });
    fs.writeFileSync(path.join(buildDir, dir, 'index.html'), redirectPage(target));
  };

  // A page that the default major version lacks forwards to the other one.
  const targets = new Map();

  for (const major of built) {
    for (const dir of pages.get(major)) {
      if (!targets.has(dir)) {
        targets.set(dir, `/v${major}/${dir}`);
      }
    }
  }

  for (const [dir, target] of targets) {
    write(dir, target);
  }

  for (const file of LLMS_FILES) {
    fs.copyFileSync(path.join(buildDir, `v${built[0]}`, file), path.join(buildDir, file));
  }

  for (const major of majors.filter((candidate) => !built.includes(candidate))) {
    write(`v${major}`, `${DEVELOPMENT_URL}/v${major}/`);
  }

  return { main: built[0], count: targets.size };
};

module.exports = { redirectPage, writeRedirects };

/* istanbul ignore next */
if (require.main === module) {
  const { main, count } = writeRedirects(process.env);
  console.log(`Forwarded ${count} addresses to v${main}.`);
}
