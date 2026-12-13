import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import contentSecurityPolicyPlugin, { DIRECTIVES, PLAYER_SOURCE, addPolicy, applyPolicy, buildPolicy, hashSource, inlineScripts } from '../../plugins/content-security-policy';

const sha256 = (body) => `'sha256-${crypto.createHash('sha256').update(body, 'utf8').digest('base64')}'`;

describe('inlineScripts', () => {
  test.each([
    ['a script with no type', '<script>a()</script>', ['a()']],
    ['a script with attributes', '<script data-rh="true">a()</script>', ['a()']],
    ['a text/javascript script', '<script type="text/javascript">a()</script>', ['a()']],
    ['an application/javascript script', "<script type='application/javascript'>a()</script>", ['a()']],
    ['a module script', '<script type=module>a()</script>', ['a()']],
    ['an upper-case type', '<script type="TEXT/JAVASCRIPT">a()</script>', ['a()']],
    ['an upper-case tag', '<SCRIPT>a()</SCRIPT>', ['a()']],
    ['a multi-line body', '<script>\na();\nb();\n</script>', ['\na();\nb();\n']],
    ['a body with HTML entities kept raw', '<script>a("&amp;")</script>', ['a("&amp;")']],
    ['a script with a src', '<script async src="https://example.com/a.js"></script>', []],
    ['a script with a src and a body', '<script src="/a.js">a()</script>', []],
    ['a JSON-LD data block', '<script type="application/ld+json">{"a":1}</script>', []],
    ['a JSON data block', '<script type="application/json">{"a":1}</script>', []],
    ['an empty script', '<script></script>', []],
    ['no script', '<p>a()</p>', []],
    ['several scripts in order', '<script>a()</script><script src="/b.js"></script><script>c()</script>', ['a()', 'c()']],
  ])('handles %s', (name, html, expected) => {
    expect(inlineScripts(html)).toEqual(expected);
  });

  test.each([
    ['application/ecmascript'],
    ['application/javascript'],
    ['application/x-ecmascript'],
    ['application/x-javascript'],
    ['text/ecmascript'],
    ['text/javascript'],
    ['text/javascript1.0'],
    ['text/javascript1.1'],
    ['text/javascript1.2'],
    ['text/javascript1.3'],
    ['text/javascript1.4'],
    ['text/javascript1.5'],
    ['text/jscript'],
    ['text/livescript'],
    ['text/x-ecmascript'],
    ['text/x-javascript'],
    ['module'],
    ['importmap'],
    ['speculationrules'],
  ])('hashes a script of the type %s', (type) => {
    expect(inlineScripts(`<script type="${type}">a()</script>`)).toEqual(['a()']);
  });

  test.each([
    ['text/plain'],
    ['text/template'],
    ['text/javascript; charset=utf-8'],
  ])('skips a script of the type %s', (type) => {
    expect(inlineScripts(`<script type="${type}">{"a":1}</script>`)).toEqual([]);
  });
});

describe('hashSource', () => {
  test.each([
    ['a()'],
    ['\na();\n'],
    ['é'],
  ])('hashes %j as a quoted SHA-256 source', (body) => {
    expect(hashSource(body)).toBe(sha256(body));
    expect(hashSource(body)).toMatch(/^'sha256-[A-Za-z0-9+/]+=*'$/);
  });
});

describe('buildPolicy', () => {
  const directive = (policy, name) => policy.split('; ').find((entry) => entry.startsWith(`${name} `));

  test('lists every directive once, in order', () => {
    const policy = buildPolicy([]);

    expect(policy.split('; ').map((entry) => entry.split(' ')[0])).toEqual(Object.keys(DIRECTIVES));
  });

  test('puts the hashes after the self source of script-src', () => {
    const policy = buildPolicy(["'sha256-a'", "'sha256-b'"]);

    expect(directive(policy, 'script-src')).toBe(["script-src 'self' 'sha256-a' 'sha256-b'", ...DIRECTIVES['script-src'].slice(1)].join(' '));
  });

  test('adds the hashes to script-src only', () => {
    const policy = buildPolicy(["'sha256-a'"]);

    expect(policy.match(/'sha256-a'/g)).toHaveLength(1);
  });

  test.each([
    ['script-src', "'unsafe-inline'"],
    ['script-src', "'unsafe-eval'"],
    ['script-src', 'https:'],
    ['script-src', '*'],
    ['default-src', '*'],
  ])('never allows %s %s', (name, source) => {
    expect(directive(buildPolicy([]), name).split(' ')).not.toContain(source);
  });

  test.each([
    ['object-src', "object-src 'none'"],
    ['base-uri', "base-uri 'self'"],
    ['form-action', "form-action 'self'"],
  ])('restricts %s', (name, expected) => {
    expect(directive(buildPolicy([]), name)).toBe(expected);
  });

  test('holds no double quote, so it fits a quoted attribute', () => {
    expect(buildPolicy(["'sha256-a'"])).not.toContain('"');
  });
});

describe('addPolicy', () => {
  const tag = '<meta http-equiv="Content-Security-Policy" content="default-src \'self\'">';

  test.each([
    ['after the charset declaration', '<html><head><meta charset="UTF-8"><title>A</title><script>a()</script></head></html>', `<html><head><meta charset="UTF-8">${tag}<title>A</title><script>a()</script></head></html>`],
    ['after the head tag without a charset', '<html><head lang="en"><script>a()</script></head></html>', `<html><head lang="en">${tag}<script>a()</script></head></html>`],
  ])('inserts the policy %s', (name, html, expected) => {
    expect(addPolicy(html, "default-src 'self'")).toBe(expected);
  });

  test('ignores a header element when looking for the head', () => {
    expect(() => addPolicy('<header></header>', "default-src 'self'")).toThrow('The page has no <head>');
  });

  test('throws when the page has no head', () => {
    expect(() => addPolicy('<p>a</p>', "default-src 'self'")).toThrow('The page has no <head> to hold the Content Security Policy.');
  });
});

describe('applyPolicy', () => {
  const pages = {
    [path.join('/out', 'index.html')]: '<html><head><meta charset="UTF-8"><script>a()</script></head></html>',
    [path.join('/out', 'docs', 'index.html')]: '<html><head><meta charset="UTF-8"><script>b()</script><script>a()</script></head></html>',
  };

  let read;
  let write;
  let list;

  beforeEach(() => {
    list = jest.spyOn(fs, 'readdirSync').mockReturnValue(['index.html', path.join('docs', 'index.html'), 'llms.txt', path.join('assets', 'main.js'), 'docs']);
    read = jest.spyOn(fs, 'readFileSync').mockImplementation((file) => pages[file]);
    write = jest.spyOn(fs, 'writeFileSync').mockImplementation(() => {});
  });

  afterEach(() => {
    list.mockRestore();
    read.mockRestore();
    write.mockRestore();
  });

  test('writes 1 policy holding the hashes of every page into every page', () => {
    const result = applyPolicy('/out');
    const hashes = [sha256('a()'), sha256('b()')].sort();

    expect(list).toHaveBeenCalledWith('/out', { recursive: true });
    expect(result).toEqual({ pages: 2, hashes, policy: buildPolicy(hashes) });
    expect(write.mock.calls).toEqual(Object.entries(pages).map(([file, html]) => [file, addPolicy(html, buildPolicy(hashes))]));
  });

  test('reads and writes only HTML files', () => {
    applyPolicy('/out');

    expect(read.mock.calls.map(([file]) => file)).toEqual(Object.keys(pages));
  });

  test('runs through the plugin postBuild hook', async () => {
    const log = jest.spyOn(console, 'log').mockImplementation(() => {});
    const plugin = contentSecurityPolicyPlugin();

    await plugin.postBuild({ outDir: '/out' });

    expect(plugin.name).toBe('content-security-policy');
    expect(write).toHaveBeenCalledTimes(2);
    expect(log).toHaveBeenCalledWith('[content-security-policy] Added the policy to 2 pages with 2 inline script hashes.');
    log.mockRestore();
  });
});

describe('allowed sources', () => {
  test('the player source covers the URL the AsciinemaPlayer component loads', () => {
    const component = fs.readFileSync(path.join(__dirname, '..', '..', 'src', 'components', 'AsciinemaPlayer', 'AsciinemaPlayer.js'), 'utf8');
    const url = component.match(/PLAYER_BASE_URL\s*=\s*'([^']+)'/)[1];

    expect(PLAYER_SOURCE).toMatch(/\/$/);
    expect(`${url}/`.startsWith(PLAYER_SOURCE)).toBe(true);
    expect(DIRECTIVES['script-src']).toContain(PLAYER_SOURCE);
    expect(DIRECTIVES['style-src']).toContain(PLAYER_SOURCE);
  });

  test('the gtag script host is allowed', () => {
    const config = fs.readFileSync(path.join(__dirname, '..', '..', 'docusaurus.config.js'), 'utf8');

    expect(config).toContain('gtag: {');
    expect(DIRECTIVES['script-src']).toContain('https://www.googletagmanager.com');
  });

  test.each([
    ['the getscaffold.dev site', path.join(__dirname, '..', '..', 'docusaurus.config.js'), "'./plugins/content-security-policy.js'"],
    ['the docs site in the template repository', path.join(__dirname, '..', '..', '..', '..', 'docs', 'docusaurus.config.js'), "'../.scaffold/docs/plugins/content-security-policy.js'"],
  ])('%s loads the plugin', (name, file, reference) => {
    expect(fs.readFileSync(file, 'utf8')).toContain(reference);
  });
});
