import {existsSync} from 'node:fs';
import {mkdir, readFile, rm, writeFile} from 'node:fs/promises';
import {dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {canonicalFor, render, renderedClaims, surfaces, validateRenderedPage, validateSourceFiles, validateStaticStylesheet, validateSurfaceRegistry} from './src/site.mjs';

process.chdir(dirname(fileURLToPath(import.meta.url)));

const pages = {
  tech: ['index', 'this-pc', 'security', 'build', 'colophon'],
  world: ['index', 'horizons', 'colophon'],
  life: ['index', 'colophon'],
  live: ['index', 'n001-stopping', 'colophon'],
  online: ['index', 'colophon']
};
validateSurfaceRegistry(surfaces);
await rm('dist', {recursive: true, force: true});
await mkdir('dist/assets', {recursive: true});
const stylesheet = await readFile('src/styles.css');
validateStaticStylesheet(stylesheet.toString('utf8'));
await writeFile('dist/assets/styles.css', stylesheet);

const outputRoutes = new Set(['/assets/styles.css']);
const renderedPages = [];
const titles = new Set();
for (const [surface, names] of Object.entries(pages)) {
  for (const page of names) {
    const route = `/${surface}/${page === 'index' ? '' : `${page}/`}`;
    const html = render(surface, page);
    validateRenderedPage(html, route, canonicalFor(surface, page));
    for (const {status, source} of renderedClaims(html)) validateSourceFiles(status, source, file => existsSync(`../${file}`), route);
    titles.add(html.match(/<title>([^<]+)<\/title>/)[1]);
    const directory = `dist/${surface}/${page === 'index' ? '' : page}`;
    await mkdir(directory, {recursive: true});
    await writeFile(`${directory}/index.html`, html);
    outputRoutes.add(route);
    renderedPages.push([route, html]);
  }
}

// Files each domain serves from its own root. prepare.ps1 copies them into that domain's bundle.
const notFoundPages = [];
for (const [surface, names] of Object.entries(pages)) {
  const html = render(surface, '404');
  validateRenderedPage(html, `${surface} 404`);
  notFoundPages.push([`${surface} 404`, html]);
  const directory = `dist/_root/${surface}`;
  await mkdir(directory, {recursive: true});
  await writeFile(`${directory}/404.html`, html);
  await writeFile(`${directory}/robots.txt`, `User-agent: *\nAllow: /\n\nSitemap: ${canonicalFor(surface, 'index')}sitemap.xml\n`);
  const urls = names.map(page => `  <url><loc>${canonicalFor(surface, page)}</loc></url>\n`).join('');
  await writeFile(`${directory}/sitemap.xml`, `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls}</urlset>\n`);
}

for (const [route, page] of [...renderedPages, ...notFoundPages]) {
  const html = page.replace(/<link rel="canonical" [^>]*>/, '');
  for (const [, href] of html.matchAll(/href="([^"]+)"/g)) {
    if (href.startsWith('#') || href.startsWith('data:image/svg+xml,')) continue;
    if (/^[a-z][a-z0-9+.-]*:/i.test(href) || href.startsWith('//')) throw new Error(`${route} has external link: ${href}`);
    const target = href.split('#', 1)[0];
    if (!outputRoutes.has(target)) throw new Error(`${route} has broken internal link: ${href}`);
  }
}

if (titles.size !== renderedPages.length) throw new Error('Two pages share a title');
if (renderedPages.length !== 15 || outputRoutes.size !== 16) throw new Error('Unexpected generated route count');
console.log(`Built and validated ${renderedPages.length} pages across ${Object.keys(pages).length} surfaces`);
