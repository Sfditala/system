const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1920, height: 1080 } });
  await p.goto('file://' + process.argv[2], { waitUntil: 'networkidle' });
  await p.evaluate(() => document.fonts.ready);
  await p.pdf({ path: process.argv[3], width: '1920px', height: '1080px', printBackground: true });
  for (let i = 0; i < 5; i++) { await p.evaluate((y) => window.scrollTo(0, y), i * 1080); await p.screenshot({ path: `qa-p${i + 1}.png`, clip: { x: 0, y: i * 1080, width: 1920, height: 1080 }, fullPage: true }); }
  await b.close();
})();
