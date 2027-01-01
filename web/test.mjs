import {readFile} from 'node:fs/promises';
import {canonicalFor, render, surfaces, validateClaim, validateRenderedPage, validateSourceFiles, validateStaticStylesheet, validateSurfaceRegistry} from './src/site.mjs';

let assertions = 0;
const check = (condition, label) => {
  if (!condition) throw new Error(label);
  assertions += 1;
  console.log(`PASS ${label}`);
};
const rejects = (action, pattern, label) => {
  try { action(); } catch (error) {
    check(pattern.test(error.message), label);
    return;
  }
  throw new Error(`${label}: expected rejection`);
};

validateSurfaceRegistry(surfaces);
check(true, 'production claim registry accepted');

const siteSource = await readFile('src/site.mjs', 'utf8');
const taskSource = await readFile('../tasks.md', 'utf8');
const referencedTasks = [...new Set([...siteSource.matchAll(/\bT-\d{3}\b/g)].map(match => match[0]))];
for (const task of referencedTasks) {
  check(new RegExp(`^##+ ${task}\\b`, 'm').test(taskSource), `site citation exists: ${task}`);
}
check(new Set(Object.values(surfaces).map(surface => surface.glyph)).size === Object.keys(surfaces).length,
  'every surface has a distinct form of the shared glyph skeleton');
for (const surface of Object.keys(surfaces)) {
  const rendered = render(surface, 'index');
  check(rendered.includes(`<body class="surface-${surface}">`), `${surface} renders a stylesheet-owned accent class`);
  check(!rendered.includes('<body style='), `${surface} avoids CSP-blocked inline body styles`);
}
rejects(() => validateClaim('verified', ''), /no source/, 'unsourced claim rejected directly');
rejects(() => validateClaim('built', 'tasks.md'), /refused status/, 'built status rejected directly');
rejects(() => validateClaim('invented', 'tasks.md'), /invalid status/, 'unknown status rejected directly');
rejects(() => validateClaim('verified', '<em>not a source</em>'), /contains markup/,
  'claim source markup rejected');
rejects(() => validateStaticStylesheet('@import "https://example.test/style.css";'), /resource reference/,
  'stylesheet import rejected');
rejects(() => validateStaticStylesheet('.hero{background:url(https://example.test/a.png)}'), /resource reference/,
  'stylesheet URL rejected');

const adjacentSourceTrap = structuredClone(surfaces);
adjacentSourceTrap.tech.facts[0].source = '';
adjacentSourceTrap.tech.facts[1].source = 'later source must not satisfy the first claim';
rejects(() => validateSurfaceRegistry(adjacentSourceTrap), /tech fact 0 has no source/,
  'later claim source cannot satisfy an unsourced earlier claim');
adjacentSourceTrap.tech.facts[0].source = surfaces.tech.facts[0].source;
validateSurfaceRegistry(adjacentSourceTrap);
check(true, 'unsourced claim passes after its own source is restored');

const builtStatusTrap = structuredClone(surfaces);
builtStatusTrap.tech.facts[0].status = 'built';
rejects(() => validateSurfaceRegistry(builtStatusTrap), /refused status/, 'built claim rejected in registry');
builtStatusTrap.tech.facts[0].status = surfaces.tech.facts[0].status;
validateSurfaceRegistry(builtStatusTrap);
check(true, 'built claim passes after approved status is restored');

const validPage = '<!doctype html><html><body><h1>Record</h1></body></html>';
validateRenderedPage(validPage, '/negative-fixture/');
check(true, 'clean rendered-page fixture accepted');
validateRenderedPage(validPage.replace('<body>', '<head><link rel="icon" href="data:image/svg+xml,%3Csvg viewBox=\'0 0 1 1\'/%3E"></head><body>'), '/negative-fixture/');
check(true, 'embedded favicon is accepted without a network dependency');
rejects(
  () => validateRenderedPage(validPage.replace('Record', 'aedae_handoff_v1_3_final.md'), '/negative-fixture/'),
  /prohibited token/,
  'prohibited handoff citation rejected in rendered page'
);
rejects(
  () => validateRenderedPage(validPage.replace('<h1>', '<main data-status="built"><h1>'), '/negative-fixture/'),
  /prohibited pattern/,
  'data-status built rejected in rendered page'
);

const realPage = render('tech', 'index');
const realCanonical = canonicalFor('tech', 'index');
check(realCanonical === 'https://aedae.tech/' && canonicalFor('tech', 'security') === 'https://aedae.tech/tech/security/',
  'canonical addresses use the owning domain');
validateRenderedPage(realPage, '/fixture/', realCanonical);
check(true, 'page with its own canonical link accepted');
rejects(() => validateRenderedPage(realPage, '/fixture/', canonicalFor('world', 'index')), /must have one canonical/, 'canonical link to another domain rejected');
rejects(() => validateRenderedPage(realPage.replace('</head>', `<link rel="canonical" href="${realCanonical}"></head>`), '/fixture/', realCanonical),
  /must have one canonical/, 'second canonical link rejected');
rejects(() => validateRenderedPage(realPage.replace('</main>', '<a href="https://aedae.tech/">x</a></main>'), '/fixture/', realCanonical),
  /prohibited/, 'external link rejected beside a valid canonical link');
const missing = render('tech', '404');
validateRenderedPage(missing, '/fixture/');
check(missing.includes('<meta name="robots" content="noindex">') && !missing.includes('rel="canonical"'), '404 page is noindex and has no canonical link');
const added = markup => realPage.replace('</main>', `${markup}</main>`);
for (const [label, markup] of [
  ['click handler', '<p onclick="x()">x</p>'], ['javascript: link', '<a href="javascript:x()">x</a>'],
  ['protocol-relative link', '<a href="//example.test/">x</a>'], ['backslash link', '<a href="/\\example.test/">x</a>'],
  ['iframe', '<iframe srcdoc="x"></iframe>'], ['unquoted remote image', '<img src=https://example.test/a>'],
  ['inline style', '<p style="color:red">x</p>'], ['svg handler', '<svg onload=x()>'],
  ['meta refresh', '<meta http-equiv="refresh" content="0">'], ['form control', '<input>'],
  ['unquoted built status', '<p data-status=built>x</p>'], ['chip without a source', '<span class="status verified">verified</span>'],
  ['chip with single quotes', "<span class='status built'>built</span>"], ['chip with reordered classes', '<span class="x status">built</span>']
]) rejects(() => validateRenderedPage(added(markup), '/fixture/', realCanonical), /not allowed|not internal|malformed|unpaired|prohibited/, `rendered page rejects ${label}`);
rejects(() => validateRenderedPage(realPage.replace('<span class="status specified">specified', '<span class="status specified">verified'), '/fixture/', realCanonical),
  /shows status/, 'rendered page rejects a chip whose label differs from its status');
rejects(() => validateSourceFiles('horizon', 'web/missing.md', () => false), /missing file/, 'missing source file rejected');
for (const status of ['verified', 'specified', 'research', 'horizon']) {
  rejects(() => validateSourceFiles(status, 'see claim registry', () => true), /no repository file/, `${status} claim without a file rejected`);
}
validateSourceFiles('practice', 'general practice', () => false);
check(true, 'practice claim may cite general practice');
rejects(() => validateStaticStylesheet('a{background:image-set("https://example.test/a" 1x)}'), /resource reference/, 'stylesheet image-set rejected');
rejects(() => validateStaticStylesheet('a{background:u\\72l(x)}'), /resource reference/, 'escaped stylesheet URL rejected');
check(realPage.includes('aria-current="page"') && render('tech', 'security').includes('aria-current="true"'),
  'only a surface homepage is marked as the current page');

const css = await readFile('src/styles.css', 'utf8');
for (const selector of ['.mark', '.nav a']) {
  const rule = css.match(new RegExp(`\\${selector.replace(' ', '\\s+')}\\{([^}]*)\\}`));
  const minimum = rule?.[1].match(/min-height:\s*(\d+)px/);
  check(minimum && Number(minimum[1]) >= 44, `${selector} declares at least a 44px minimum target`);
}

check(/\.specimen\{[^}]*container-type:inline-size/.test(css) && /\.glyph\{[^}]*font-size:min\([^)]*cqi\)/.test(css),
  'glyph size follows its frame');

for (const selector of ['hero', 'section']) {
  const height = css.match(new RegExp(`\\.${selector} h1\\{[^}]*line-height:([\\d.]+)`));
  check(height && Number(height[1]) >= 1.05, `${selector} heading lines do not touch`);
}

const luminance = hex => {
  const channels = hex.match(/[0-9a-f]{2}/gi).map(value => parseInt(value, 16) / 255)
    .map(value => value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4);
  return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2];
};
const contrast = (a, b) => {
  const values = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (values[0] + 0.05) / (values[1] + 0.05);
};
const root = css.match(/:root\{([^}]*)\}/)[1];
const dark = css.match(/@media \(prefers-color-scheme:dark\)\{\s*:root\{([^}]*)\}/)[1];
const token = (block, name) => block.match(new RegExp(`--${name}:\\s*(#[0-9a-fA-F]{6})`))[1];
for (const status of ['verified', 'specified', 'research', 'horizon', 'practice']) {
  check(contrast(token(root, `status-${status}`), token(root, 'mineral')) >= 4.5,
    `${status} status meets light-mode text contrast`);
  check(contrast(token(dark, `status-${status}`), token(dark, 'mineral')) >= 4.5,
    `${status} status meets dark-mode text contrast`);
}
for (const surface of ['tech', 'world', 'life', 'live', 'online']) {
  check(contrast(token(root, surface), token(root, 'mineral')) >= 4.5,
    `${surface} accent meets light-mode small-text contrast`);
  check(contrast(token(dark, surface), token(dark, 'mineral')) >= 4.5,
    `${surface} accent meets dark-mode small-text contrast`);
}

console.log(`${assertions} focused website assertions passed`);
