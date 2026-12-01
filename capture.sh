#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"

run_timed() {
  echo "[timing] $*"
  /usr/bin/time -p "$@"
}

: "${CAPTURE_URL:?Set CAPTURE_URL}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR}"

run_timed mkdir -p "$CAPTURE_DIR"

cat > "$CAPTURE_DIR/capture.mjs" <<'EOF'
import { createRequire } from 'node:module';
import { mkdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

const runtime = join(process.env.HOME, '.local/share/omgithub-playwright');
const require = createRequire(join(runtime, 'package.json'));
const { chromium } = require('playwright');
const config = JSON.parse(await import('node:fs').then(fs => fs.readFileSync(join(runtime, 'linux.json'), 'utf8')));
process.env.DISPLAY ||= ':' + require('node:fs').readFileSync(join(runtime, 'display'), 'utf8').trim();

const url = process.env.CAPTURE_URL;
const output = process.env.CAPTURE_DIR;
mkdirSync(output, { recursive: true });
let browser;
let code = 0;

try {
  try {
    browser = await chromium.launch({ ...config.browser.launchOptions, timeout: 30000 });
  } catch (error) {
    console.error('Browser infrastructure failure:', error.message);
    code = 75;
    process.exit(code);
  }

  for (const [name, width, height] of [['desktop', 1440, 900], ['mobile', 390, 844]]) {
    const context = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: 1 });
    const page = await context.newPage();
    page.setDefaultTimeout(30000);
    const pageErrors = [];

    page.on('pageerror', error => pageErrors.push(error.message));

    let response;
    try {
      response = await page.goto(url, { waitUntil: 'networkidle', timeout: 45000 });
    } catch (error) {
      console.error(`Navigation infrastructure failure (${name}):`, error.message);
      code = 75;
      break;
    }

    if (!response || !response.ok()) {
      const status = response?.status() || 0;
      console.error(`HTTP rendering failure (${name}): ${status}`);
      code = [408, 429, 500, 502, 503, 504].includes(status) ? 75 : 1;
      break;
    }

    try {
      await page.locator('.app').waitFor({ state: 'visible', timeout: 30000 });
      await page.locator('#gameCanvas').waitFor({ state: 'visible', timeout: 30000 });
      await page.locator('.brand-name').waitFor({ state: 'visible', timeout: 30000 });
      await page.waitForTimeout(2500);
    } catch (error) {
      console.error(`Rendering defect (${name}):`, error.message);
      code = 1;
      break;
    }

    if (pageErrors.length) {
      console.error(`Page JavaScript errors (${name}): ${pageErrors.join('; ')}`);
      code = 1;
      break;
    }

    await page.screenshot({ path: join(output, `final-${name}.png`), fullPage: true });
    const bytes = statSync(join(output, `final-${name}.png`)).size;
    if (bytes < 10000) {
      console.error(`Rendering defect (${name}): screenshot is too small (${bytes} bytes)`);
      code = 1;
      break;
    }
    console.log(`Captured ${name}: ${width}x${height}, ${bytes} bytes`);
    await context.close();
  }
} catch (error) {
  console.error('Capture script defect:', error);
  code = 1;
} finally {
  await browser?.close().catch(error => console.error('Browser close failure:', error));
}

process.exit(code);
EOF

echo "[timing] playwright capture"
/usr/bin/time -p node "$CAPTURE_DIR/capture.mjs"
