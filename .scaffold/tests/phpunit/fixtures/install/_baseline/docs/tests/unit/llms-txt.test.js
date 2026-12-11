/**
 * @jest-environment node
 */

const fs = require('node:fs');
const path = require('node:path');

const llmsTxtPlugin = require('../../plugins/llms-txt');

const { collectSections, firstSentence, renderLlmsTxt } = llmsTxtPlugin;

const SITE_CONFIG = { url: 'https://example.test/', baseUrl: '/', title: 'Example', tagline: 'Example documentation' };

const doc = (id, overrides = {}) => ({ id, title: `Title ${id}`, description: `About ${id}. More text.`, permalink: `/${id}`, ...overrides });

const version = (docs, sidebar, extra = {}) => ({ docs, sidebars: sidebar === undefined ? {} : { main: sidebar }, ...extra });

const allContent = (versions) => ({ 'docusaurus-plugin-content-docs': { default: { loadedVersions: versions } } });

describe('firstSentence()', () => {
  it.each([
    ['A sentence. Another one.', 'A sentence.'],
    ['Question? Answer.', 'Question?'],
    ['Wow! More.', 'Wow!'],
    ['Ends here.', 'Ends here.'],
    ['No stop at all', 'No stop at all'],
    ['  Padded text.  ', 'Padded text.'],
    ['Use e.g. a value. Next.', 'Use e.g. a value.'],
    ['Version __VERSION__ ships. Next.', 'Version __VERSION__ ships.'],
    ['Runs first. `code` follows.', 'Runs first.'],
    ['Runs first. (Aside.)', 'Runs first.'],
    ['Lint it. shfmt formats it.', 'Lint it. shfmt formats it.'],
    ['Line one.\nLine two.', 'Line one.'],
    ['', ''],
    [undefined, ''],
    [null, ''],
  ])('reads %p as %p', (text, expected) => {
    expect(firstSentence(text)).toBe(expected);
  });
});

describe('collectSections()', () => {
  it('puts top-level docs in a Docs section and each category in its own section', () => {
    const docs = [doc('intro'), doc('guide'), doc('php/README', { permalink: '/php/' }), doc('php/lint'), doc('php/deep/test')];
    const sidebar = [
      { type: 'doc', id: 'intro' },
      {
        type: 'category',
        label: 'PHP',
        link: { type: 'doc', id: 'php/README' },
        items: [{ type: 'doc', id: 'php/lint' }, { type: 'category', label: 'Deep', items: [{ type: 'doc', id: 'php/deep/test' }] }],
      },
      { type: 'doc', id: 'guide' },
    ];

    expect(collectSections(version(docs, sidebar), 'https://example.test/')).toEqual([
      {
        title: 'Docs',
        entries: [
          { title: 'Title intro', url: 'https://example.test/intro', note: 'About intro.' },
          { title: 'Title guide', url: 'https://example.test/guide', note: 'About guide.' },
        ],
      },
      {
        title: 'PHP',
        entries: [
          { title: 'Title php/README', url: 'https://example.test/php/', note: 'About php/README.' },
          { title: 'Title php/lint', url: 'https://example.test/php/lint', note: 'About php/lint.' },
          { title: 'Title php/deep/test', url: 'https://example.test/php/deep/test', note: 'About php/deep/test.' },
        ],
      },
    ]);
  });

  it('lists sidebar links with an absolute URL and an optional note', () => {
    const sidebar = [
      { type: 'link', label: 'GitHub', href: 'https://github.com/example/example', description: 'The source. More.' },
      { type: 'link', label: 'Changelog', href: '/changelog' },
      { type: 'html', value: '<hr/>' },
    ];

    expect(collectSections(version([], sidebar), 'https://example.test/')).toEqual([
      {
        title: 'Docs',
        entries: [
          { title: 'GitHub', url: 'https://github.com/example/example', note: 'The source.' },
          { title: 'Changelog', url: 'https://example.test/changelog', note: '' },
        ],
      },
    ]);
  });

  it.each([
    ['https://github.com/example/example', undefined, 'https://github.com/example/example'],
    ['//cdn.example.test/file.txt', undefined, 'https://cdn.example.test/file.txt'],
    ['/changelog', undefined, 'https://example.test/project/changelog'],
    ['/changelog', true, 'https://example.test/project/changelog'],
    ['/project/changelog', undefined, 'https://example.test/project/changelog'],
    ['/changelog', false, 'https://example.test/changelog'],
    ['changelog', undefined, 'https://example.test/changelog'],
  ])('resolves the sidebar link %p with autoAddBaseUrl %p under a base path', (href, autoAddBaseUrl, expected) => {
    const sections = collectSections(version([], [{ type: 'link', label: 'Link', href, autoAddBaseUrl }]), 'https://example.test/', '/project/');

    expect(sections[0].entries[0].url).toBe(expected);
  });

  it('lists a generated category index first, with its own title and description', () => {
    const sidebar = [
      {
        type: 'category',
        label: 'Guides',
        description: 'Category description. More.',
        link: { type: 'generated-index', slug: '/category/guides', permalink: '/category/guides', title: 'All guides', description: 'Every guide. More.' },
        items: [{ type: 'doc', id: 'guide' }],
      },
      {
        type: 'category',
        label: 'Recipes',
        description: 'Short recipes. More.',
        link: { type: 'generated-index', slug: '/category/recipes', permalink: '/category/recipes' },
        items: [],
      },
      {
        type: 'category',
        label: 'Bare',
        link: { type: 'generated-index', slug: '/category/bare', permalink: '/category/bare' },
        items: [],
      },
    ];

    expect(collectSections(version([doc('guide')], sidebar), 'https://example.test/')).toEqual([
      {
        title: 'Guides',
        entries: [
          { title: 'All guides', url: 'https://example.test/category/guides', note: 'Every guide.' },
          { title: 'Title guide', url: 'https://example.test/guide', note: 'About guide.' },
        ],
      },
      { title: 'Recipes', entries: [{ title: 'Recipes', url: 'https://example.test/category/recipes', note: 'Short recipes.' }] },
      { title: 'Bare', entries: [{ title: 'Bare', url: 'https://example.test/category/bare', note: '' }] },
    ]);
  });

  it('lists a doc once, at its first place in the sidebar', () => {
    const sidebar = [
      { type: 'doc', id: 'intro' },
      { type: 'category', label: 'More', link: { type: 'doc', id: 'intro' }, items: [{ type: 'ref', id: 'intro' }, { type: 'doc', id: 'extra' }] },
    ];

    const sections = collectSections(version([doc('intro'), doc('extra')], sidebar), 'https://example.test/');

    expect(sections.map((section) => [section.title, section.entries.map((entry) => entry.title)])).toEqual([
      ['Docs', ['Title intro']],
      ['More', ['Title extra']],
    ]);
  });

  it('lists docs missing from the sidebar in an Other section and skips unlisted docs', () => {
    const docs = [doc('intro'), doc('orphan'), doc('hidden', { unlisted: true }), doc('hidden-in-sidebar', { unlisted: true })];
    const sidebar = [{ type: 'doc', id: 'intro' }, { type: 'doc', id: 'hidden-in-sidebar' }, { type: 'doc', id: 'missing' }];

    expect(collectSections(version(docs, sidebar), 'https://example.test/')).toEqual([
      { title: 'Docs', entries: [{ title: 'Title intro', url: 'https://example.test/intro', note: 'About intro.' }] },
      { title: 'Other', entries: [{ title: 'Title orphan', url: 'https://example.test/orphan', note: 'About orphan.' }] },
    ]);
  });

  it.each([
    ['an empty sidebar map', version([doc('a'), doc('b')])],
    ['no sidebar map', { docs: [doc('a'), doc('b')] }],
  ])('lists every doc in the Other section when the version has %s', (label, input) => {
    expect(collectSections(input, 'https://example.test/')).toEqual([
      {
        title: 'Other',
        entries: [
          { title: 'Title a', url: 'https://example.test/a', note: 'About a.' },
          { title: 'Title b', url: 'https://example.test/b', note: 'About b.' },
        ],
      },
    ]);
  });

  it('drops a category section that lists nothing', () => {
    const sidebar = [{ type: 'doc', id: 'intro' }, { type: 'category', label: 'Empty', items: [] }];

    expect(collectSections(version([doc('intro')], sidebar), 'https://example.test/').map((section) => section.title)).toEqual(['Docs']);
  });

  it.each([
    ['https://example.test/', '/docs/intro', 'https://example.test/docs/intro'],
    ['https://example.test', '/docs/intro', 'https://example.test/docs/intro'],
    ['https://example.github.io', '/project/intro', 'https://example.github.io/project/intro'],
  ])('resolves the permalink against %p', (siteUrl, permalink, expected) => {
    const sections = collectSections(version([doc('intro', { permalink })], [{ type: 'doc', id: 'intro' }]), siteUrl);

    expect(sections[0].entries[0].url).toBe(expected);
  });

  it.each([
    ['', ''],
    [undefined, ''],
    ['Only text', 'Only text'],
  ])('reads the description %p as the note %p', (description, expected) => {
    const sections = collectSections(version([doc('intro', { description })], [{ type: 'doc', id: 'intro' }]), 'https://example.test/');

    expect(sections[0].entries[0].note).toBe(expected);
  });

  it.each([
    ['no docs', version([], [])],
    ['only unlisted docs', version([doc('hidden', { unlisted: true })], [{ type: 'doc', id: 'hidden' }])],
  ])('fails when the version has %s', (label, input) => {
    expect(() => collectSections(input, 'https://example.test/')).toThrow('llms.txt lists no pages, because the docs have no listed page.');
  });
});

describe('renderLlmsTxt()', () => {
  it('renders the title, the summary and every section', () => {
    const sections = [
      { title: 'Docs', entries: [{ title: 'Intro', url: 'https://example.test/', note: 'Start here.' }, { title: 'Bare', url: 'https://example.test/bare', note: '' }] },
      { title: 'PHP', entries: [{ title: 'Lint', url: 'https://example.test/php/lint', note: 'Lint it.' }] },
    ];

    expect(renderLlmsTxt({ title: 'Example', description: 'A summary.', sections })).toBe(
      '# Example\n\n'
      + '> A summary.\n\n'
      + '## Docs\n\n'
      + '- [Intro](https://example.test/): Start here.\n'
      + '- [Bare](https://example.test/bare)\n\n'
      + '## PHP\n\n'
      + '- [Lint](https://example.test/php/lint): Lint it.\n',
    );
  });

  it.each([
    ['Plain title', 'Plain title'],
    ['Escape [ in Markdown', 'Escape \\[ in Markdown'],
    ['Arrays [] and ]', 'Arrays \\[\\] and \\]'],
    ['Back\\slash', 'Back\\\\slash'],
  ])('escapes the link label %p as %p', (title, expected) => {
    const sections = [{ title: 'Docs', entries: [{ title, url: 'https://example.test/', note: '' }] }];

    expect(renderLlmsTxt({ title: 'Example', sections })).toBe(`# Example\n\n## Docs\n\n- [${expected}](https://example.test/)\n`);
  });

  it.each([[''], [undefined]])('omits the summary when the description is %p', (description) => {
    const sections = [{ title: 'Docs', entries: [{ title: 'Intro', url: 'https://example.test/', note: 'Start here.' }] }];

    expect(renderLlmsTxt({ title: 'Example', description, sections })).toBe('# Example\n\n## Docs\n\n- [Intro](https://example.test/): Start here.\n');
  });
});

describe('llmsTxtPlugin()', () => {
  let writeFileSync;

  beforeEach(() => {
    writeFileSync = jest.spyOn(fs, 'writeFileSync').mockImplementation(() => {});
  });

  afterEach(() => {
    writeFileSync.mockRestore();
  });

  const build = (options, versions = [version([doc('intro')], [{ type: 'doc', id: 'intro' }])]) => {
    const plugin = llmsTxtPlugin({}, options);

    plugin.allContentLoaded({ allContent: allContent(versions) });
    plugin.postBuild({ outDir: 'build', siteConfig: SITE_CONFIG });

    return plugin;
  };

  it('writes llms.txt at the root of the build output', () => {
    const plugin = build(undefined);

    expect(plugin.name).toBe('llms-txt');
    expect(writeFileSync).toHaveBeenCalledTimes(1);
    expect(writeFileSync).toHaveBeenCalledWith(path.join('build', 'llms.txt'), '# Example\n\n> Example documentation\n\n## Docs\n\n- [Title intro](https://example.test/intro): About intro.\n');
  });

  it.each([
    ['the description option', { description: 'A custom summary.' }, '> A custom summary.'],
    ['the tagline without options', undefined, '> Example documentation'],
    ['the tagline with empty options', {}, '> Example documentation'],
  ])('summarises the site with %s', (label, options, expected) => {
    build(options);

    expect(writeFileSync.mock.calls[0][1]).toContain(`\n\n${expected}\n\n`);
  });

  it('resolves sidebar links against the site base path', () => {
    const plugin = llmsTxtPlugin({}, {});

    plugin.allContentLoaded({ allContent: allContent([version([], [{ type: 'link', label: 'Changelog', href: '/changelog' }])]) });
    plugin.postBuild({ outDir: 'build', siteConfig: { ...SITE_CONFIG, baseUrl: '/project/' } });

    expect(writeFileSync.mock.calls[0][1]).toContain('- [Changelog](https://example.test/project/changelog)\n');
  });

  it('reads the last version when the site has several', () => {
    const older = version([doc('old')], [{ type: 'doc', id: 'old' }]);
    const current = version([doc('new')], [{ type: 'doc', id: 'new' }], { isLast: true });

    build(undefined, [older, current]);

    expect(writeFileSync.mock.calls[0][1]).toContain('[Title new]');
    expect(writeFileSync.mock.calls[0][1]).not.toContain('[Title old]');
  });

  it('refuses to write before the docs content loads', () => {
    expect(() => llmsTxtPlugin({}, {}).postBuild({ outDir: 'build', siteConfig: SITE_CONFIG })).toThrow('llms.txt is written after the docs content loads, and it has not loaded.');
    expect(writeFileSync).not.toHaveBeenCalled();
  });

  it.each([
    ['no docs plugin', {}],
    ['no loaded versions', { 'docusaurus-plugin-content-docs': { default: {} } }],
    ['an empty version list', allContent([])],
  ])('fails when the content has %s', (label, content) => {
    expect(() => llmsTxtPlugin({}, {}).allContentLoaded({ allContent: content })).toThrow('The docs plugin content is not loaded, so llms.txt has no pages to list.');
  });
});
