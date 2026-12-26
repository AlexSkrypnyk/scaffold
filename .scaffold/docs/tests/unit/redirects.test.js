/**
 * @jest-environment node
 */

import fs from 'node:fs';
import path from 'node:path';
import { hashSource, inlineScripts } from '../../plugins/content-security-policy';
import { redirectPage, writeRedirects } from '../../scripts/redirects';

const TEMP_DIR = path.resolve(__dirname, '../../../../.artifacts/tmp');

describe('writeRedirects', () => {
  let buildDir;

  const write = (file, content = file) => {
    fs.mkdirSync(path.dirname(path.join(buildDir, file)), { recursive: true });
    fs.writeFileSync(path.join(buildDir, file), content);
  };

  const read = (file) => fs.readFileSync(path.join(buildDir, file), 'utf8');

  const target = (file) => read(file).match(/rel="canonical" href="([^"]*)"/)[1];

  const writeVersion = (major, pages) => {
    for (const page of ['index.html', 'llms.txt', 'llms-full.txt', ...pages]) {
      write(`v${major}/${page}`);
    }
  };

  beforeEach(() => {
    fs.mkdirSync(TEMP_DIR, { recursive: true });
    buildDir = fs.mkdtempSync(path.join(TEMP_DIR, 'scaffold-docs-'));
    write('index.html');
    write('search/index.html');
  });

  afterEach(() => {
    fs.rmSync(buildDir, { recursive: true, force: true });
  });

  test.each([
    ['unset', {}, 1],
    ['1', { DOCS_DEFAULT_MAJOR: '1' }, 1],
    ['2', { DOCS_DEFAULT_MAJOR: '2' }, 2],
  ])('forwards unversioned addresses when the variable is %s', (name, env, main) => {
    writeVersion(1, ['github/index.html', 'ci/test/index.html', 'old/index.html', 'img/a.png']);
    writeVersion(2, ['github/index.html', 'ci/test/index.html', 'new/index.html']);

    expect(writeRedirects(env, buildDir)).toEqual({ main, count: 5 });

    expect(target('index.html')).toBe(`/v${main}/`);
    expect(target('github/index.html')).toBe(`/v${main}/github/`);
    expect(target('ci/test/index.html')).toBe(`/v${main}/ci/test/`);
    expect(target('old/index.html')).toBe('/v1/old/');
    expect(target('new/index.html')).toBe('/v2/new/');
    expect(read('llms.txt')).toBe(`v${main}/llms.txt`);
    expect(read('llms-full.txt')).toBe(`v${main}/llms-full.txt`);
    expect(read('v1/index.html')).toBe('v1/index.html');
    expect(read('v2/github/index.html')).toBe('v2/github/index.html');
    expect(read('search/index.html')).toBe('search/index.html');
  });

  test.each([
    ['v2 has no release', {}, 1, 2],
    ['the default version is missing', { DOCS_DEFAULT_MAJOR: '2' }, 1, 2],
    ['v1 is missing', {}, 2, 1],
  ])('keeps both prefixes when %s', (name, env, built, missing) => {
    writeVersion(built, ['github/index.html']);

    expect(writeRedirects(env, buildDir)).toEqual({ main: built, count: 2 });

    expect(target('index.html')).toBe(`/v${built}/`);
    expect(target(`v${missing}/index.html`)).toBe(`https://scaffold-docs.netlify.app/v${missing}/`);
  });

  test('fails on a build without documentation', () => {
    expect(() => writeRedirects({}, buildDir)).toThrow('holds no documentation');
  });
});

test('a redirect keeps the query and the anchor, and its policy allows its script', () => {
  const html = redirectPage('/v1/github/');
  const [script] = inlineScripts(html);

  expect(script).toBe('location.replace("/v1/github/" + location.search + location.hash);');
  expect(html).toContain(hashSource(script));
});
