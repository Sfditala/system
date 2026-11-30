const { chromium } = require('playwright'); const fs = require('fs'); const path = require('path');
(async () => {
  const dir = process.argv[2]; const spec = JSON.parse(fs.readFileSync(path.join(dir, 'items.json')));
  const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: spec.W, height: spec.H } });
  for (const it of spec.items) {
    await p.setContent(it.html, { waitUntil: 'networkidle' }); await p.evaluate(() => document.fonts.ready);
    await p.screenshot({ path: path.join(dir, it.name + '.png'), omitBackground: !!it.transparent });
  }
  await b.close();
})();
