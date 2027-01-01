export const surfaces = {
  tech: {
    name: 'aedae.tech', accent: 'var(--tech)', role: 'product / technical authority',
    glyph: '[æDæ]',
    state: 'specified', stateSource: 'functional.md; security.md',
    title: 'A personal authenticator for This PC',
    lead: 'A Windows personal authenticator being specified with the gates on. Nothing is available to install yet.',
    facts: [
      {heading: 'What is true now', body: 'The repository contains a COM skeleton, a local vault and key protection tested only with made-up data, a management app that shows sample data, and contract checks. It does not contain a working authenticator.', status: 'verified', source: 'tasks.md T-003, T-005, T-006, T-010, T-014'},
      {heading: 'What is specified', body: 'The design calls for Windows Hello verification before assertions and fail-closed authenticated request handling. Those protocol capabilities are not implemented.', status: 'specified', source: 'security.md; functional.md; tasks.md T-007, T-015'},
      {heading: 'What remains open', body: 'The public plugin contract does not define the operation-signing envelope needed to complete request-authentication design.', status: 'research', source: 'tasks.md T-015; reports/operation-signature-gate-design.md'}
    ],
    links: [['this-pc', 'This PC, in plain language'], ['security', 'Security boundaries'], ['build', 'Build gates'], ['colophon', 'Colophon']]
  },
  world: {
    name: 'aedae.world', accent: 'var(--world)', role: 'thesis / research horizon',
    glyph: 'æDæ↗',
    state: 'horizon', stateSource: 'web/spec/08-positioning.md',
    title: 'Tools that leave more of you in your hands',
    lead: 'æDæ begins with identity. Its wider direction is practical capability without needless surrender, extraction, or gatekeeping.',
    facts: [
      {heading: 'The direction', body: 'Local-first tools can make more room for autonomy, dignity, and informed choice. This is an intention, not a product roadmap.', status: 'horizon', source: 'web/spec/08-positioning.md'},
      {heading: 'The test', body: 'A future direction earns its place only if it improves real capability without making access conditional on surveillance or status.', status: 'horizon', source: 'web/spec/08-positioning.md'},
      {heading: 'The limit', body: 'No funding, staffing, launch date, or market outcome is implied here.', status: 'verified', source: 'tasks.md; current repository state'}
    ],
    links: [['horizons', 'Read the horizons'], ['colophon', 'Colophon']]
  },
  life: {
    name: 'aedae.life', accent: 'var(--life)', role: 'practical capability / practice',
    glyph: 'æDæ+',
    state: 'practice', stateSource: 'general practice, not an aeDae product claim',
    title: 'Small practices for keeping agency close',
    lead: 'Vendor-neutral notes about recovery, access, and understanding your own systems. These are practices, not æDæ product claims.',
    facts: [
      {heading: 'Keep recovery legible', body: 'Write down which recovery paths you control, then test one before you need it.', status: 'practice', source: 'general account-recovery practice, not sourced from the aeDae repository'},
      {heading: 'Separate convenience from custody', body: 'A convenient sign-in flow may still depend on someone else holding the recovery path. Learn which is which.', status: 'practice', source: 'general digital-literacy practice, not sourced from the aeDae repository'},
      {heading: 'Name the blind spots', body: 'No dashboard can automatically show every credential held by every provider. Treat a missing view as a limit, not proof.', status: 'practice', source: 'general passkey ecosystem limitation, not sourced from the aeDae repository'}
    ],
    links: [['colophon', 'Colophon']]
  },
  live: {
    name: 'aedae.live', accent: 'var(--live)', role: 'field notes / experiments',
    glyph: 'æDæ:',
    state: 'research', stateSource: 'tasks.md T-015; reports/operation-signature-gate-design.md',
    title: 'A place for work in motion',
    lead: 'Experiments, decisions, and interruptions. This surface does not pretend that activity is progress.',
    facts: [
      {heading: 'First note', body: 'The authenticator protocol lane is paused pending a stable, public answer about operation signing. Stopping is part of the record.', status: 'research', source: 'tasks.md T-015; reports/operation-signature-gate-design.md'},
      {heading: 'What belongs here', body: 'Real notes: decisions, test results, reversals, and unanswered questions.', status: 'horizon', source: 'web/spec/01-information-architecture.md'},
      {heading: 'What does not', body: 'Artificial cadence, manufactured demos, or a feed maintained only to appear alive.', status: 'verified', source: 'web/spec/01-information-architecture.md'}
    ],
    links: [['n001-stopping', 'Note 001: stopping'], ['colophon', 'Colophon']]
  },
  online: {
    name: 'aedae.online', accent: 'var(--online)', role: 'directory / entry point',
    glyph: 'æDæ→',
    state: 'horizon', stateSource: 'web/spec/01-information-architecture.md',
    title: 'Find the right aeDae surface',
    lead: 'A quiet directory for an institution that may grow in several directions without becoming several disconnected brands.',
    facts: [
      {heading: 'Technical product state', body: 'Product, security, and build claims are authoritative on aedae.tech only.', status: 'verified', source: 'web/spec/01-information-architecture.md'},
      {heading: 'The present directory', body: 'The five surfaces are public roles, not five independent products.', status: 'verified', source: 'web/spec/01-information-architecture.md'},
      {heading: 'The future', body: 'This may become a platform entry point only if a real platform exists and earns the added complexity.', status: 'horizon', source: 'web/spec/01-information-architecture.md'}
    ],
    links: [['colophon', 'Colophon']]
  }
};

export const allowedStatuses = new Set(['verified', 'specified', 'research', 'horizon', 'practice']);

export function validateClaim(status, source, context = 'claim') {
  if (status === 'built') throw new Error(`${context} uses refused status "built"`);
  if (!allowedStatuses.has(status)) throw new Error(`${context} has invalid status: ${status}`);
  if (typeof source !== 'string' || !source.trim()) throw new Error(`${context} has no source`);
  if (/[<>]/.test(source)) throw new Error(`${context} source contains markup`);
}

// Only "practice" is general guidance. Every other claim must cite a file in this repository.
export function validateSourceFiles(status, source, fileExists, context = 'claim') {
  const files = source.match(/[\w./-]+\.(?:md|mjs|json)\b/g) ?? [];
  if (!files.length && status !== 'practice') throw new Error(`${context} cites no repository file`);
  for (const file of files) if (!fileExists(file)) throw new Error(`${context} cites a missing file: ${file}`);
}

export function validateStaticStylesheet(css) {
  // Backslash escapes could spell any of these another way, so none are allowed.
  if (/@import\b|url\s*\(|image-set\s*\(|\/\/|\\/i.test(css)) throw new Error('stylesheet contains an external-capable resource reference');
}

export function validateSurfaceRegistry(registry) {
  for (const [surfaceKey, surface] of Object.entries(registry)) {
    validateClaim(surface.state, surface.stateSource, `${surfaceKey} state`);
    if (typeof surface.glyph !== 'string' || !surface.glyph.includes('æDæ')) {
      throw new Error(`${surfaceKey} has no shared glyph skeleton`);
    }
    if (!Array.isArray(surface.facts) || !surface.facts.length) throw new Error(`${surfaceKey} has no facts`);
    surface.facts.forEach((fact, index) => {
      if (!fact || typeof fact.heading !== 'string' || !fact.heading.trim() ||
          typeof fact.body !== 'string' || !fact.body.trim()) {
        throw new Error(`${surfaceKey} fact ${index} is incomplete`);
      }
      validateClaim(fact.status, fact.source, `${surfaceKey} fact ${index}`);
    });
  }
}

const forbiddenPageText = ['aedae_handoff_v1_3_final.md', 'handoff §'];
const forbiddenPagePatterns = [
  /<script\b/i,
  /<form\b/i,
  /\blocalStorage\b/i,
  /\bsessionStorage\b/i,
  /data-status\s*=\s*["']built["']/i,
  /\b(?:href|src)\s*=\s*["'](?:https?:)?\/\//i
];

// Pages may use only the markup listed here, so scripts, embeds and remote loads need no separate rules.
const allowedTags = new Set(['html', 'head', 'meta', 'title', 'link', 'body', 'a', 'div', 'nav', 'main', 'footer',
  'section', 'article', 'h1', 'h2', 'h3', 'p', 'span', 'code']);
const allowedAttributes = new Set(['lang', 'charset', 'name', 'content', 'rel', 'href', 'class', 'id', 'role',
  'aria-label', 'aria-current', 'aria-hidden']);

function validateMarkup(html, route) {
  const rest = html.replace(/^<!doctype html>/i, '').replace(/<\/?([a-z][a-z0-9]*)((?:\s+[a-z-]+="[^"<>]*")*)\s*>/g, (_, tag, attributes) => {
    if (!allowedTags.has(tag)) throw new Error(`${route} uses an element that is not allowed: ${tag}`);
    for (const [, name, value] of attributes.matchAll(/([a-z-]+)="([^"]*)"/g)) {
      if (!allowedAttributes.has(name)) throw new Error(`${route} uses an attribute that is not allowed: ${name}`);
      const icon = tag === 'link' && value.startsWith('data:image/svg+xml,');
      if (name === 'href' && !icon && !/^(?:#|\/(?![\/\\]))/.test(value)) throw new Error(`${route} has a link that is not internal: ${value}`);
    }
    return '';
  });
  if (/[<>]/.test(rest)) throw new Error(`${route} contains malformed markup`);
}

export const renderedClaims = html =>
  [...html.matchAll(/<div class="claim"><span class="status ([^" ]+)">([^<]+)<\/span><p class="source">source: ([^<]+)<\/p><\/div>/g)]
    .map(([, status, label, source]) => ({status, label, source}));

// Every bundle carries all five surfaces, so each page names the one domain it belongs to.
export const canonicalFor = (surfaceKey, page) =>
  `https://${surfaces[surfaceKey].name}/${page === 'index' ? '' : `${surfaceKey}/${page}/`}`;

// The expected canonical link is the only external address a page may contain.
export function validateRenderedPage(html, route = 'rendered page', canonical = '') {
  if (canonical) {
    const parts = html.split(`<link rel="canonical" href="${canonical}">`);
    if (parts.length !== 2) throw new Error(`${route} must have one canonical link to ${canonical}`);
    html = parts.join('');
  }
  const h1Count = [...html.matchAll(/<h1(?:\s[^>]*)?>/g)].length;
  if (h1Count !== 1) throw new Error(`${route} has ${h1Count} h1 elements; expected exactly one`);
  for (const token of forbiddenPageText) {
    if (html.includes(token)) throw new Error(`${route} contains prohibited token: ${token}`);
  }
  for (const pattern of forbiddenPagePatterns) {
    if (pattern.test(html)) throw new Error(`${route} matches prohibited pattern: ${pattern}`);
  }
  validateMarkup(html, route);
  const statuses = [...html.matchAll(/class="(?:[^"]*\s)?status(?:\s[^"]*)?"/g)].length;
  const claims = renderedClaims(html);
  if (claims.length !== statuses) throw new Error(`${route} contains an unpaired rendered claim`);
  for (const {status, label, source} of claims) {
    validateClaim(status, source, `${route} rendered claim`);
    if (label !== status) throw new Error(`${route} shows status "${label}" for a ${status} claim`);
  }
}

const chip = (status, source) => {
  validateClaim(status, source);
  return `<div class="claim"><span class="status ${status}">${status}</span><p class="source">source: ${source}</p></div>`;
};

const body = (surfaceKey, surface, page, title, content) => `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="description" content="${surface.lead}"><title>${title}</title>${page === '404' ? '<meta name="robots" content="noindex">' : `<link rel="canonical" href="${canonicalFor(surfaceKey, page)}">`}
<link rel="icon" href="data:image/svg+xml,%3Csvg viewBox='0 0 1 1'/%3E"><link rel="stylesheet" href="/assets/styles.css"></head>
<body class="surface-${surfaceKey}"><a class="skip" href="#main">Skip to content</a><div class="shell">
<nav class="nav" aria-label="aeDae surfaces"><a class="mark" href="/${surfaceKey}/" aria-label="${surface.name} home">æDæ</a>${Object.entries(surfaces).map(([key, item]) => `<a${key === surfaceKey ? ` aria-current="${page === 'index' ? 'page' : 'true'}"` : ''} href="/${key}/">${item.name}</a>`).join('')}</nav>
<main id="main">${content}</main>
<footer>Product state, security claims, and build status are authoritative on <a href="/tech/">aedae.tech</a> only. This site sets no cookies, uses no analytics, and has no third-party embeds.</footer>
</div></body></html>`;

export function render(surfaceKey, page) {
  const surface = surfaces[surfaceKey];
  if (!surface) throw new Error(`Unknown surface: ${surfaceKey}`);
  let extra = '';
  if (page === 'security') extra = '<section class="section"><h1>Security boundaries</h1><p>The authenticator does not yet handle private keys, call Windows Hello, register credentials, or sign anything. When those paths are built, they must fail closed.</p>' + chip('specified', 'security.md; tasks.md') + '</section><section class="section continuation"><h2>What the header proves</h2><p>The locked local Windows SDK exposes <code>webauthnplugin.h</code>. Header presence does not establish a supported operation-signing envelope.</p>' + chip('verified', 'reports/sample-mapping.md; reports/webauthnplugin-contract.md') + '</section>';
  if (page === 'build') extra = '<section class="section"><h1>Gates before protocol work</h1><p>The local vault, key protection, and sample-data screens are built and tested with made-up data only. Protocol work is paused at T-015 because the reviewed contract does not define the required signing envelope, and Microsoft has not yet confirmed one. A pause is not a delivery date.</p>' + chip('research', 'tasks.md T-005, T-006, T-010, T-015, T-019; reports/T-019-operation-signing-envelope-finding.md') + '</section><section class="section continuation"><h2>What the contract verifier proves</h2><p>The verifier checks the locked plugin headers and the build files against recorded hashes. That verifies the build contract only; it does not resolve operation signing.</p>' + chip('verified', 'reports/webauthnplugin-contract.md; reports/webauthnplugin-abi-manifest.json') + '</section>';
  if (page === 'this-pc') extra = '<section class="section"><h1>Where it would sit</h1><p>Browser → Windows WebAuthn broker → æDæ plugin → Windows verification → local vault. This is the intended architecture, not a live flow.</p>' + chip('specified', 'architecture.md; functional.md') + '</section>';
  if (page === 'horizons') extra = '<section class="section"><h1>What would have to be true</h1><p>A stable platform path, demonstrated user need, maintainable security practice, and a way to extend capability without making people surrender data or agency.</p>' + chip('horizon', 'web/spec/08-positioning.md') + '</section>';
  if (page === 'n001-stopping') extra = '<section class="section"><h1>Note 001: stopping</h1><p>The public headers do not define the operation-signing envelope. The responsible action is to keep protocol work paused until the question is resolved or recorded as unavailable.</p>' + chip('research', 'tasks.md T-015; reports/operation-signature-gate-design.md') + '</section>';
  if (page === 'colophon') extra = '<section class="section"><h1>Colophon</h1><p>This website is static. It sets no cookies, writes no local storage, runs no analytics, and embeds no third-party content. That describes this website, not unshipped software.</p>' + chip('verified', 'web/README.md; web/build.mjs') + '</section>';

  if (page === '404') extra = `<section class="section"><h1>Page not found</h1><p>There is nothing at this address. <a href="/${surfaceKey}/">Go to the ${surface.name} home page</a>.</p></section>`;

  const home = `<section class="hero"><div><p class="kicker">${surface.name} / ${surface.role}</p><h1>${surface.title}</h1><p>${surface.lead}</p>${chip(surface.state, surface.stateSource)}</div><div><div class="specimen" role="img" aria-label="${surface.name} glyph construction specimen"><span class="glyph glyph-${surfaceKey}" aria-hidden="true">${surface.glyph}</span></div><p class="metrics">role: ${surface.role} / anchors: 24·56·104 / state: ${surface.state}</p></div></section><section class="section"><h2>What is on the record</h2><div class="grid">${surface.facts.map(fact => `<article class="item"><h3>${fact.heading}</h3><p>${fact.body}</p>${chip(fact.status, fact.source)}</article>`).join('')}</div></section><section class="section"><h2>Continue</h2><p class="continue-links">${surface.links.map(([path, label]) => `<a href="/${surfaceKey}/${path === 'colophon' ? 'colophon/' : `${path}/`}">${label}</a>`).join(' · ')}</p></section>`;
  if (page === 'index') return body(surfaceKey, surface, page, `${surface.name} — ${surface.title}`, home);
  if (!extra) throw new Error(`Unknown page: ${surfaceKey}/${page}`);
  const heading = extra.match(/<h1>([^<]+)<\/h1>/)[1];
  return body(surfaceKey, surface, page, `${heading} — ${surface.name}`, extra);
}
