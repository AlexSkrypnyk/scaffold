/**
 * @file
 * Docusaurus plugin that writes 'llms.txt' at the root of the built site.
 *
 * The file follows the https://llmstxt.org shape: an H1 title, a blockquote
 * summary, then sections of '- [Title](URL): note' links. Sections follow the
 * first docs sidebar, and titles and notes come from the docs metadata.
 *
 * The docs are read in 'allContentLoaded', the only hook that sees another
 * plugin's content. The file is written in 'postBuild', so the development
 * server does not serve it.
 */

const fs = require('node:fs');
const path = require('node:path');

const FILE = 'llms.txt';

const TOP_LEVEL_SECTION = 'Docs';

const UNLISTED_SECTION = 'Other';

// Requires a capital, a backtick or a parenthesis after the stop, so 'e.g.
// a value' and '__VERSION__' do not end the sentence.
const SENTENCE = /^.*?[.!?](?=\s+[A-Z`(]|$)/s;

const firstSentence = (text) => {
  const trimmed = (text ?? '').trim();
  const match = SENTENCE.exec(trimmed);

  return match === null ? trimmed : match[0];
};

const currentVersion = (allContent) => {
  const versions = allContent?.['docusaurus-plugin-content-docs']?.default?.loadedVersions;

  if (!Array.isArray(versions) || versions.length === 0) {
    throw new Error('The docs plugin content is not loaded, so llms.txt has no pages to list.');
  }

  return versions.find((version) => version.isLast) ?? versions[0];
};

const docEntry = (doc, siteUrl) => ({ title: doc.title, url: new URL(doc.permalink, siteUrl).href, note: firstSentence(doc.description) });

// Matches the sidebar's 'Link' rendering: a root-relative 'href' gains the
// base URL unless it already starts with it or 'autoAddBaseUrl' is false.
const linkHref = (item, baseUrl) => {
  const relative = item.href.startsWith('/') && !item.href.startsWith('//');

  if (!relative || item.autoAddBaseUrl === false || item.href.startsWith(baseUrl)) {
    return item.href;
  }

  return `${baseUrl}${item.href.slice(1)}`;
};

const linkEntry = (item, context) => ({ title: item.label, url: new URL(linkHref(item, context.baseUrl), context.siteUrl).href, note: firstSentence(item.description) });

const generatedIndexEntry = (category, siteUrl) => ({ title: category.link.title ?? category.label, url: new URL(category.link.permalink, siteUrl).href, note: firstSentence(category.link.description ?? category.description) });

// Flattens a sidebar subtree in sidebar order, a category's index page first.
const collectItems = (items, context) => {
  const entries = [];

  for (const item of items) {
    if (item.type === 'category') {
      if (item.link?.type === 'doc') {
        entries.push(...collectItems([{ type: 'doc', id: item.link.id }], context));
      }

      if (item.link?.type === 'generated-index') {
        entries.push(generatedIndexEntry(item, context.siteUrl));
      }

      entries.push(...collectItems(item.items, context));
      continue;
    }

    if (item.type === 'link') {
      entries.push(linkEntry(item, context));
      continue;
    }

    const doc = item.type === 'doc' || item.type === 'ref' ? context.docs.get(item.id) : undefined;

    if (doc === undefined || doc.unlisted || context.seen.has(doc.id)) {
      continue;
    }

    context.seen.add(doc.id);
    entries.push(docEntry(doc, context.siteUrl));
  }

  return entries;
};

/**
 * Builds the sections of the index from a loaded docs version.
 *
 * @param {object} version
 *   A loaded docs version with 'docs' and processed 'sidebars'.
 * @param {string} siteUrl
 *   The site origin, 'siteConfig.url'.
 * @param {string} baseUrl
 *   The base path, 'siteConfig.baseUrl', with a trailing slash.
 *
 * @return {Array<{title: string, entries: Array<{title: string, url: string, note: string}>}>}
 *   Sections in sidebar order, without empty sections.
 *
 * @throws {Error}
 *   When no section has an entry.
 */
const collectSections = (version, siteUrl, baseUrl = '/') => {
  const docs = new Map(version.docs.map((doc) => [doc.id, doc]));
  const context = { docs, siteUrl, baseUrl, seen: new Set() };
  const sidebar = Object.values(version.sidebars ?? {})[0] ?? [];
  const topLevel = { title: TOP_LEVEL_SECTION, entries: [] };
  const sections = [topLevel];

  for (const item of sidebar) {
    if (item.type === 'category') {
      sections.push({ title: item.label, entries: collectItems([item], context) });
    }
    else {
      topLevel.entries.push(...collectItems([item], context));
    }
  }

  const unlisted = version.docs.filter((doc) => !doc.unlisted && !context.seen.has(doc.id));
  sections.push({ title: UNLISTED_SECTION, entries: unlisted.map((doc) => docEntry(doc, siteUrl)) });

  const filled = sections.filter((section) => section.entries.length > 0);

  if (filled.length === 0) {
    throw new Error('llms.txt lists no pages, because the docs have no listed page.');
  }

  return filled;
};

// Escapes the characters that end or nest a Markdown link label.
const escapeLabel = (text) => text.replace(/[\\[\]]/g, '\\$&');

/**
 * Renders the 'llms.txt' document.
 */
const renderLlmsTxt = ({ title, description, sections }) => {
  const blocks = [`# ${title}`];

  if (description) {
    blocks.push(`> ${description}`);
  }

  for (const section of sections) {
    const lines = section.entries.map((entry) => `- [${escapeLabel(entry.title)}](${entry.url})${entry.note ? `: ${entry.note}` : ''}`);
    blocks.push(`## ${section.title}`, lines.join('\n'));
  }

  return `${blocks.join('\n\n')}\n`;
};

/**
 * The plugin.
 *
 * @param {object} context
 *   The Docusaurus load context.
 * @param {object} options
 *   'description' replaces the site tagline as the blockquote summary.
 */
const llmsTxtPlugin = (context, options = {}) => {
  let version = null;

  return {
    name: 'llms-txt',

    allContentLoaded({ allContent }) {
      version = currentVersion(allContent);
    },

    postBuild({ outDir, siteConfig }) {
      if (version === null) {
        throw new Error('llms.txt is written after the docs content loads, and it has not loaded.');
      }

      const sections = collectSections(version, siteConfig.url, siteConfig.baseUrl);
      const description = options.description ?? siteConfig.tagline;

      fs.writeFileSync(path.join(outDir, FILE), renderLlmsTxt({ title: siteConfig.title, description, sections }));
    },
  };
};

module.exports = llmsTxtPlugin;
module.exports.FILE = FILE;
module.exports.collectSections = collectSections;
module.exports.firstSentence = firstSentence;
module.exports.renderLlmsTxt = renderLlmsTxt;
