// Behavior checks of the exact bundled browser libraries; this VM is a test harness, not a security sandbox.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import test from 'node:test';
const assets = new URL('../sources/Artifacts/Resources/ArtifactPreview/', import.meta.url);
function fixture() {
  const root = { innerHTML:'', textContent:'' };
  const styles = new Map();
  const context = { document:{ getElementById:() => root, documentElement:{ style:{setProperty:(k,v) => styles.set(k,v)} } } };
  context.window = context;
  vm.createContext(context);
  for (const name of ['markdown-it.min.js','katex.min.js','preview.js']) vm.runInContext(readFileSync(new URL(name,assets),'utf8'),context,{filename:name,timeout:2000});
  const render = (source,format='markdown') => context.ArtifactsPreview.render({source,format,palette:{background:'#20201e',foreground:'#f0efe8',secondary:'#b9b9ad',scale:1}});
  return { root, styles, context, render };
}
test('bundled assets match their reviewed manifest and pinned package versions', () => {
  const manifest=JSON.parse(readFileSync(new URL('manifest.json',assets),'utf8'));
  assert.deepEqual(manifest.packages.map(p => [p.name,p.version]),[['markdown-it','14.3.3'],['katex','0.19.1']]);
  for (const [name,digest] of Object.entries(manifest.files_sha256)) assert.equal(createHash('sha256').update(readFileSync(new URL(name,assets))).digest('hex'),digest,name);
});
test('real Markdown structure and TeX math are rendered with the pinned browser assets', () => {
  const f=fixture();
  assert.equal(f.render('# Heading\n\n- First\n  - Nested\n\n| A | B |\n|---|---|\n| 1 | 2 |\n\n```js\nconst x = 1;\n```\n\n$a_i + b_j$\n\n$$\n\\frac{1}{2}\n$$'),'ready');
  for (const tag of ['h1','ul','table','pre']) assert.match(f.root.innerHTML,new RegExp('<'+tag+'\\b'));
  assert.match(f.root.innerHTML,/class="katex"/);
  assert.match(f.root.innerHTML,/class="katex-display"/);
  assert.doesNotMatch(f.root.innerHTML,/class="math-error"/);
});
test('HTML, images and links do not become active document capabilities', () => {
  const f=fixture();
  f.render('<script>window.stolen = true</script>\n\n![remote](https://example.invalid/image.png)\n\n[remote](https://example.invalid/)\n\n<iframe src="file:///etc/passwd"></iframe>');
  assert.doesNotMatch(f.root.innerHTML,/<(?:script|img|iframe|a)\b/i);
  assert.match(f.root.innerHTML,/Image omitted/);
  assert.match(f.root.innerHTML,/&lt;script&gt;/);
  assert.equal(f.context.stolen,undefined);
});
test('reading prose omits complete metadata comments without hiding adjacent content', () => {
  const f=fixture();
  const source='# Product\n\n<!-- impeccable:product-schema 1 -->\n\n## Platform\n\nweb\n\n<!-- internal metadata\n\n# Hidden heading\n<script>window.stolen=true</script>\n-->\n\nBefore <!-- inline marker --> after.\n\n<!-- comment -->Trailing prose\n\nEnd';
  assert.equal(f.render(source),'ready');
  assert.match(f.root.innerHTML,/<h1>Product<\/h1>/);
  assert.match(f.root.innerHTML,/<h2>Platform<\/h2>/);
  assert.match(f.root.innerHTML,/Before  after\./);
  assert.match(f.root.innerHTML,/Trailing prose/);
  assert.match(f.root.innerHTML,/End/);
  assert.doesNotMatch(f.root.innerHTML,/impeccable|metadata|Hidden heading|stolen|inline marker|&lt;!--/);
  assert.equal(f.context.stolen,undefined);
});
test('standalone metadata comments interrupt prose without needing a blank line', () => {
  const f=fixture();
  f.render('Opening prose\n<!-- machine metadata\n# Hidden internal heading\n-->\nClosing prose');
  assert.match(f.root.innerHTML,/Opening prose/);
  assert.match(f.root.innerHTML,/Closing prose/);
  assert.doesNotMatch(f.root.innerHTML,/machine metadata|Hidden internal heading|&lt;!--/);
});
test('comment examples in fenced, indented and inline code or escaped prose remain literal', () => {
  const f=fixture();
  f.render('```html\n<!-- fenced example -->\n```\n\n    <!-- indented example -->\n\n`<!-- inline example -->`\n\n\\<!-- escaped example -->');
  for (const word of ['fenced','indented','inline','escaped']) assert.match(f.root.innerHTML,new RegExp('&lt;!-- '+word+' example --&gt;'));
});
test('comment rules respect containers, CRLF and incomplete input', () => {
  const f=fixture();
  f.render('> <!-- quote metadata -->\r\n> Kept quote\r\n\r\n- <!-- list metadata -->\r\n  Kept item\r\n\r\n<!-- incomplete\r\nKept remainder');
  assert.match(f.root.innerHTML,/Kept quote/);
  assert.match(f.root.innerHTML,/Kept item/);
  assert.match(f.root.innerHTML,/Kept remainder/);
  assert.doesNotMatch(f.root.innerHTML,/quote metadata|list metadata/);
  assert.match(f.root.innerHTML,/&lt;!-- incomplete/);
});
test('math delimiters in fenced code remain literal and untrusted TeX commands stay source', () => {
  const f=fixture();f.render('```tex\n$x^2$\n```\n\n$\\href{javascript:alert(1)}{click}$');
  assert.match(f.root.innerHTML,/<pre><code[^>]*>\$x\^2\$/);
  assert.match(f.root.innerHTML,/math-error/);
  assert.doesNotMatch(f.root.innerHTML,/<a\b|href="javascript:/);
});
test('standalone math is distinct from unsupported full LaTeX documents', () => {
  const f=fixture();assert.equal(f.render('\\frac{a}{b}','tex'),'ready');assert.match(f.root.innerHTML,/katex/);
  assert.equal(f.render('\\documentclass{article}\n\\begin{document}Hello\\end{document}','tex'),'unavailable');
  assert.match(f.root.textContent,/full LaTeX document/);
});
test('oversized input, math expansion and theme input have explicit bounds', () => {
  const f=fixture();assert.equal(f.render('x'.repeat(524289)),'unavailable');
  f.render('$\\def\\x{\\x}\\x$');assert.match(f.root.innerHTML,/math-error/);
  f.context.ArtifactsPreview.theme({background:'url(https://example.invalid)',scale:100});
  assert.equal(f.styles.get('--background'),'#20201e');assert.equal(f.context.document.documentElement.style.fontSize,'26px');
});
test('entry-page CSP and native policy do not grant network or message-bridge access', () => {
  const html=readFileSync(new URL('preview.html',assets),'utf8');
  for (const policy of ["default-src 'none'","connect-src 'none'","img-src 'none'","frame-src 'none'","script-src 'self'"]) assert.ok(html.includes(policy));
  assert.doesNotMatch(html,/https?:\/\//);
  const native=readFileSync(new URL('../sources/Artifacts/ArtifactRenderedPreview.swift',import.meta.url),'utf8');
  assert.match(native,/\.nonPersistent\(\)/);
  assert.match(native,/allowingReadAccessTo: entry\.deletingLastPathComponent\(\)/);
  assert.doesNotMatch(native,/addScriptMessageHandler|WKScriptMessageHandler|Process\(/);
});
