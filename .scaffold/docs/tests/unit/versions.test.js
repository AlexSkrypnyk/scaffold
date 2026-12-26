/**
 * @jest-environment node
 */

import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import sidebars from '../../sidebars';
import { GENERATED, SIDEBARS, checkoutMajor, clean, defaultMajor, generate, preReleaseTags, rewritePage, stableTags, versionSettings } from '../../scripts/versions';

const TEMP_DIR = path.resolve(__dirname, '../../../../.artifacts/tmp');

const makeTempDir = () => {
  fs.mkdirSync(TEMP_DIR, { recursive: true });

  return fs.mkdtempSync(path.join(TEMP_DIR, 'scaffold-docs-'));
};

const write = (root, file, content) => {
  fs.mkdirSync(path.dirname(path.join(root, file)), { recursive: true });
  fs.writeFileSync(path.join(root, file), content);
};

test.each([
  ['unset', {}, 1],
  ['empty', { DOCS_DEFAULT_MAJOR: '' }, 1],
  ['1', { DOCS_DEFAULT_MAJOR: '1' }, 1],
  ['2', { DOCS_DEFAULT_MAJOR: '2' }, 2],
])('the default major version is read from a variable that is %s', (name, env, expected) => {
  expect(defaultMajor(env)).toBe(expected);
});

test.each([
  ['no variables', {}, 2],
  ['main', { DOCS_BRANCH: 'main' }, 2],
  ['a feature branch', { DOCS_BRANCH: 'feature/1.x' }, 2],
  ['the 1.x branch', { DOCS_BRANCH: '1.x' }, 1],
  ['a 1.x release', { RELEASE_VERSION: '1.10.1' }, 1],
  ['a pre-release', { RELEASE_VERSION: '2.0.0-beta.1' }, 2],
  ['a release over a branch', { RELEASE_VERSION: '1.10.1', DOCS_BRANCH: 'main' }, 1],
])('the major version of the checkout comes from %s', (name, env, expected) => {
  expect(checkoutMajor(env)).toBe(expected);
});

test.each([
  ['DOCS_DEFAULT_MAJOR', () => defaultMajor({ DOCS_DEFAULT_MAJOR: '3' })],
  ['RELEASE_VERSION', () => checkoutMajor({ RELEASE_VERSION: 'v1.0.0' })],
  ['DOCS_BRANCH', () => checkoutMajor({ DOCS_BRANCH: '3.x' })],
])('an unknown major version in %s is rejected', (name, callback) => {
  expect(callback).toThrow(`${name} names major version`);
});

test.each([
  ['no tags', '', 1, []],
  ['numeric order', 'a\trefs/tags/1.9.0\nb\trefs/tags/1.10.0\nc\trefs/tags/1.10.0^{}\nd\trefs/tags/1.2.11\n', 1, ['1.10.0', '1.9.0', '1.2.11']],
  ['pre-releases only', 'a\trefs/tags/2.0.0-beta.1\n', 2, []],
  ['another major version', 'a\trefs/tags/10.0.0\nb\trefs/tags/1.0.0\n', 1, ['1.0.0']],
])('the stable tags are sorted with %s', (name, output, major, expected) => {
  expect(stableTags(output, major)).toEqual(expected);
});

test.each([
  ['none', 'a\trefs/tags/2.0.0\n', []],
  ['numeric order', 'a\trefs/tags/2.0.0-beta.10\nb\trefs/tags/2.0.0-beta.9\nc\trefs/tags/2.0.0-beta.10^{}\n', ['2.0.0-beta.10', '2.0.0-beta.9']],
  ['another major version', 'a\trefs/tags/3.0.0-rc.1\nb\trefs/tags/2.0.0-rc.1\n', ['2.0.0-rc.1']],
])('the pre-releases are sorted with %s', (name, output, expected) => {
  expect(preReleaseTags(output, 2)).toEqual(expected);
});

test.each([
  ['an attribute', '<Player src="/img/a.cast" />', '<Player src="/v1/img/a.cast" />'],
  ['a Markdown image', '![Alt](/img/a.png)', '![Alt](/v1/img/a.png)'],
  ['another path', '[Site](/images/a.png)', '[Site](/images/a.png)'],
  ['a code block', '```html\n<img src="/img/a.png">\n```\n![Alt](/img/a.png)', '```html\n<img src="/img/a.png">\n```\n![Alt](/v1/img/a.png)'],
  ['a nested code block', '````md\n```\n(/img/a)\n```\n(/img/b)\n````', '````md\n```\n(/img/a)\n```\n(/img/b)\n````'],
])('a page keeps the assets of its version in %s', (name, source, expected) => {
  expect(rewritePage(source, '.scaffold/docs/content/a.mdx', 1, ['img'], () => {})).toBe(expected);
});

test('a page without assets is left as written', () => {
  expect(rewritePage('![Alt](/img/a.png)', '.scaffold/docs/content/a.mdx', 1, [], () => {})).toBe('![Alt](/img/a.png)');
});

test('the generated sidebar matches the sidebar of the site', () => {
  expect(SIDEBARS).toEqual(sidebars);
});

describe('generate', () => {
  let root;
  let docsDir;

  beforeEach(() => {
    root = makeTempDir();
    const origin = path.join(root, 'origin');
    const git = (...args) => execFileSync('git', ['-C', origin, '-c', 'user.name=Yoda', '-c', 'user.email=yoda@example.com', '-c', 'commit.gpgsign=false', '-c', 'tag.gpgsign=false', '-c', 'core.hooksPath=/dev/null', ...args], { stdio: 'pipe' });

    fs.mkdirSync(origin);
    git('init', '-q', '-b', 'main');
    write(origin, 'box.json', 'box of v1');
    write(origin, '.scaffold/docs/content/README.mdx', '![Alt](/img/a.png)\n');
    write(origin, '.scaffold/docs/content/ci/page.mdx', "import Box from '!!raw-loader!../../../../box.json';\n");
    write(origin, '.scaffold/docs/content/ci/_category_.json', '{}');
    write(origin, '.scaffold/docs/static/img/a.png', Buffer.from([0, 255, 1]));
    write(origin, '.scaffold/docs/static/.nojekyll', '');
    git('add', '.');
    git('commit', '-q', '-m', 'v1');
    git('tag', '1.10.0');
    write(origin, 'box.json', 'box of v2');
    write(origin, '.scaffold/docs/content/README.mdx', 'v2\n');
    git('commit', '-q', '-a', '-m', 'v2');

    execFileSync('git', ['clone', '-q', origin, path.join(root, 'clone')], { stdio: 'pipe' });
    docsDir = path.join(root, 'clone', '.scaffold', 'docs');
  });

  afterEach(() => {
    fs.rmSync(root, { recursive: true, force: true });
  });

  const read = (file) => fs.readFileSync(path.join(docsDir, file), 'utf8');

  test('adds the latest v1 release to a v2 checkout', () => {
    expect(generate({}, docsDir)).toMatchObject({ name: '1.x', ref: 'refs/tags/1.10.0', pages: 3 });

    expect(read('versioned_docs/version-1.x/README.mdx')).toBe('![Alt](/v1/img/a.png)\n');
    expect(read('versioned_docs/version-1.x/ci/page.mdx')).toBe("import Box from '!!raw-loader!@site/versioned_files/box.json';\n");
    expect(read('versioned_docs/version-1.x/ci/_category_.json')).toBe('{}');
    expect(read('versioned_files/box.json')).toBe('box of v1');
    expect(fs.readFileSync(path.join(docsDir, 'static/v1/img/a.png'))).toEqual(Buffer.from([0, 255, 1]));
    expect(fs.existsSync(path.join(docsDir, 'static/v1/.nojekyll'))).toBe(false);
    expect(JSON.parse(read('versioned_sidebars/version-1.x-sidebars.json'))).toEqual(SIDEBARS);
    expect(JSON.parse(read('versions.json'))).toEqual(['1.x']);
    expect(read('content/README.mdx')).toBe('v2\n');
  });

  test('keeps unreleased pages out of a release', () => {
    generate({}, docsDir);

    expect(generate({ RELEASE_VERSION: '1.10.1' }, docsDir)).toBeNull();
    expect(GENERATED.filter((file) => fs.existsSync(path.join(docsDir, file)))).toEqual([]);
  });

  test('adds the v2 pre-release to a v1 release', () => {
    execFileSync('git', ['-C', path.join(root, 'origin'), 'tag', '--no-sign', '2.0.0-beta.1'], { stdio: 'pipe' });

    expect(generate({ RELEASE_VERSION: '1.10.1' }, docsDir)).toMatchObject({ name: '2.x', ref: 'refs/tags/2.0.0-beta.1' });
  });

  test('skips a tag that is on no release branch', () => {
    const git = (...args) => execFileSync('git', ['-C', path.join(root, 'origin'), '-c', 'user.name=Yoda', '-c', 'user.email=yoda@example.com', '-c', 'commit.gpgsign=false', '-c', 'core.hooksPath=/dev/null', ...args], { stdio: 'pipe' });
    git('tag', '--no-sign', '2.0.0');
    git('switch', '-q', '-c', '1.x', '1.10.0');
    git('commit', '-q', '--allow-empty', '-m', 'fix');
    git('tag', '--no-sign', '2.99.0');
    execFileSync('git', ['-C', docsDir, 'fetch', '-q', 'origin'], { stdio: 'pipe' });

    expect(generate({ RELEASE_VERSION: '1.10.1' }, docsDir)).toMatchObject({ name: '2.x', ref: 'refs/tags/2.0.0' });
  });

  test('adds v2 from main to a v1 test build', () => {
    expect(generate({ DOCS_BRANCH: '1.x' }, docsDir)).toMatchObject({ name: '2.x', ref: 'refs/heads/main' });

    expect(read('versioned_docs/version-2.x/README.mdx')).toBe('v2\n');
    expect(read('versioned_files/box.json')).toBe('box of v2');
  });

  test('replaces the version of an earlier run', () => {
    generate({}, docsDir);
    generate({ DOCS_BRANCH: '1.x' }, docsDir);

    expect(fs.existsSync(path.join(docsDir, 'versioned_docs/version-1.x'))).toBe(false);
    expect(fs.existsSync(path.join(docsDir, 'static/v1'))).toBe(false);
  });

  test('clean removes every generated file', () => {
    generate({}, docsDir);
    clean(docsDir);

    expect(GENERATED.filter((file) => fs.existsSync(path.join(docsDir, file)))).toEqual([]);
    expect(fs.existsSync(path.join(docsDir, 'static/img/a.png'))).toBe(true);
  });

  test('fails when the other version holds no pages', () => {
    const run = (command, args) => (args.includes('rev-parse') ? 'abc\n' : '');

    expect(() => generate({}, docsDir, run)).toThrow('refs/heads/1.x holds no pages');
    expect(fs.existsSync(path.join(docsDir, 'versions.json'))).toBe(false);
  });
});

describe('versionSettings', () => {
  let docsDir;

  beforeEach(() => {
    docsDir = makeTempDir();
  });

  afterEach(() => {
    fs.rmSync(docsDir, { recursive: true, force: true });
  });

  test.each([
    ['main', {}, 2, { label: 'v1', href: 'https://scaffold-docs.netlify.app/v1/' }],
    ['a 1.x release', { RELEASE_VERSION: '1.10.1' }, 1, { label: 'v2 (unreleased)', href: 'https://scaffold-docs.netlify.app/v2/' }],
    ['a 1.x release, v2 default', { RELEASE_VERSION: '1.10.1', DOCS_DEFAULT_MAJOR: '2' }, 1, { label: 'v2', href: 'https://scaffold-docs.netlify.app/v2/' }],
  ])('links to the missing version from %s', (name, env, own, link) => {
    const { docs, homePath, navbarItems } = versionSettings(env, docsDir);

    expect(docs.lastVersion).toBe('current');
    expect(docs.versions).toEqual({ current: { label: `v${own}`, path: `v${own}`, banner: 'none', badge: false } });
    expect(homePath).toBe(`/v${own}/`);
    expect(navbarItems).toEqual([{ type: 'dropdown', label: `v${own}`, position: 'right', items: [{ label: `v${own}`, to: `/v${own}/` }, link] }]);
  });

  const V1 = { label: 'v1', path: 'v1', banner: 'none', badge: false };
  const V1_OLD = { label: 'v1', path: 'v1', banner: 'unmaintained', badge: true };
  const V2 = { label: 'v2', path: 'v2', banner: 'none', badge: false };
  const V2_NEXT = { label: 'v2', path: 'v2', banner: 'unreleased', badge: true };

  test.each([
    ['main, v1 default', {}, '1.x', '1.x', { current: V2_NEXT, '1.x': V1 }],
    ['main, v2 default', { DOCS_DEFAULT_MAJOR: '2' }, '1.x', 'current', { current: V2, '1.x': V1_OLD }],
    ['1.x, v1 default', { DOCS_BRANCH: '1.x' }, '2.x', 'current', { current: V1, '2.x': V2_NEXT }],
    ['1.x, v2 default', { DOCS_BRANCH: '1.x', DOCS_DEFAULT_MAJOR: '2' }, '2.x', '2.x', { current: V1_OLD, '2.x': V2 }],
  ])('serves both versions from %s', (name, env, generated, lastVersion, versions) => {
    write(docsDir, 'versions.json', JSON.stringify([generated]));

    const { docs, homePath, navbarItems } = versionSettings(env, docsDir);

    expect(docs.lastVersion).toBe(lastVersion);
    expect(docs.versions).toEqual(versions);
    expect(navbarItems).toEqual([{ type: 'docsVersionDropdown', position: 'right' }]);
    expect(homePath).toBe(`/v${env.DOCS_DEFAULT_MAJOR || 1}/`);
  });

  test('rejects docs generated for another checkout', () => {
    write(docsDir, 'versions.json', '["1.x"]');

    expect(() => versionSettings({ DOCS_BRANCH: '1.x' }, docsDir)).toThrow('this build needs 2.x');
  });

  test.each([
    ['current', 'main'],
    ['1.x', '1.x'],
  ])('links the %s version to its branch', (version, branch) => {
    const { docs } = versionSettings({}, docsDir);

    expect(docs.editUrl({ version, docPath: 'ci/release.mdx' })).toBe(`https://github.com/AlexSkrypnyk/scaffold/tree/${branch}/.scaffold/docs/content/ci/release.mdx`);
  });
});
