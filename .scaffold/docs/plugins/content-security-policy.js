/**
 * @file
 * Docusaurus plugin that adds a Content Security Policy to every built page.
 *
 * GitHub Pages sets no response headers, so the policy is a meta tag. It
 * allows each inline script by the SHA-256 hash of its body.
 */

const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');

// Must match PLAYER_BASE_URL in the AsciinemaPlayer component.
const PLAYER_SOURCE = 'https://cdn.jsdelivr.net/npm/asciinema-player@3.19.0/';

const GTAG_SCRIPT_SOURCE = 'https://www.googletagmanager.com';

const DIRECTIVES = {
  'default-src': ["'self'"],
  // The asciinema player compiles its terminal emulator from WebAssembly.
  'script-src': ["'self'", "'wasm-unsafe-eval'", GTAG_SCRIPT_SOURCE, PLAYER_SOURCE],
  'style-src': ["'self'", "'unsafe-inline'", PLAYER_SOURCE],
  'img-src': ["'self'", 'data:', 'https://*.google-analytics.com', 'https://*.googletagmanager.com'],
  'font-src': ["'self'", 'data:'],
  'connect-src': ["'self'", 'https://*.google-analytics.com', 'https://*.analytics.google.com', 'https://*.googletagmanager.com'],
  'object-src': ["'none'"],
  'base-uri': ["'self'"],
  'form-action': ["'self'"],
};

// The script types a policy checks against 'script-src': the JavaScript MIME
// type essences of the HTML standard, 'module', 'importmap' and
// 'speculationrules'.
const SCRIPT_TYPES = [
  '',
  'module',
  'importmap',
  'speculationrules',
  'application/ecmascript',
  'application/javascript',
  'application/x-ecmascript',
  'application/x-javascript',
  'text/ecmascript',
  'text/javascript',
  'text/javascript1.0',
  'text/javascript1.1',
  'text/javascript1.2',
  'text/javascript1.3',
  'text/javascript1.4',
  'text/javascript1.5',
  'text/jscript',
  'text/livescript',
  'text/x-ecmascript',
  'text/x-javascript',
];

// Returns the bodies of the inline scripts a browser executes. A script with
// a 'src' or a data block such as 'application/ld+json' needs no hash.
const inlineScripts = (html) => {
  const bodies = [];

  for (const [, attributes, body] of html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script\s*>/gi)) {
    if (/\ssrc\s*=/i.test(attributes) || body === '') {
      continue;
    }

    const type = attributes.match(/\stype\s*=\s*["']?([^"'\s>]*)/i);

    if (SCRIPT_TYPES.includes(type ? type[1].toLowerCase() : '')) {
      bodies.push(body);
    }
  }

  return bodies;
};

const hashSource = (body) => `'sha256-${crypto.createHash('sha256').update(body, 'utf8').digest('base64')}'`;

const buildPolicy = (hashes) => Object.entries(DIRECTIVES)
  .map(([name, sources]) => [name, ...(name === 'script-src' ? [sources[0], ...hashes, ...sources.slice(1)] : sources)].join(' '))
  .join('; ');

// A meta policy governs only the elements after it, so it goes right after
// the charset declaration, before any script.
const addPolicy = (html, policy) => {
  const tag = `<meta http-equiv="Content-Security-Policy" content="${policy}">`;
  const anchor = html.match(/<meta charset=[^>]*>/i) || html.match(/<head\b[^>]*>/i);

  if (!anchor) {
    throw new Error('The page has no <head> to hold the Content Security Policy.');
  }

  const end = anchor.index + anchor[0].length;

  return html.slice(0, end) + tag + html.slice(end);
};

// Every page carries the hashes of every page: Docusaurus renders later pages
// client-side, under the policy of the page that loaded first.
const applyPolicy = (outDir) => {
  const files = fs.readdirSync(outDir, { recursive: true })
    .filter((file) => file.endsWith('.html'))
    .map((file) => path.join(outDir, file));

  const pages = files.map((file) => ({ file, html: fs.readFileSync(file, 'utf8') }));

  const hashes = Array.from(new Set(pages.flatMap(({ html }) => inlineScripts(html)).map(hashSource))).sort();
  const policy = buildPolicy(hashes);

  for (const { file, html } of pages) {
    fs.writeFileSync(file, addPolicy(html, policy));
  }

  return { pages: pages.length, hashes, policy };
};

const contentSecurityPolicyPlugin = () => ({
  name: 'content-security-policy',
  async postBuild({ outDir }) {
    const { pages, hashes } = applyPolicy(outDir);
    console.log(`[content-security-policy] Added the policy to ${pages} pages with ${hashes.length} inline script hashes.`);
  },
});

module.exports = contentSecurityPolicyPlugin;
Object.assign(module.exports, { DIRECTIVES, PLAYER_SOURCE, addPolicy, applyPolicy, buildPolicy, hashSource, inlineScripts });
