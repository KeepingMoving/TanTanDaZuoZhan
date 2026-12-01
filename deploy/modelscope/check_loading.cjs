// Run with Playwright installed: node check_loading.cjs <playable URL> [msedge]
const assert = require('node:assert/strict');
const { chromium } = require('playwright');

async function verify(url, channel) {
    const browser = await chromium.launch({ channel });
    try {
        const page = await browser.newPage({
            viewport: { width: 360, height: 670 }, deviceScaleFactor: 3, isMobile: true, hasTouch: true,
        });
        await page.addInitScript(() => {
            document.addEventListener('DOMContentLoaded', () => {
                const splash = document.getElementById('status');
                const percent = document.getElementById('percent');
                if (!splash || !percent) return;
                const times = window.lobbyTiming = {};
                function sample() {
                    if (times.full === undefined && percent.textContent === '100%') times.full = performance.now();
                    if (times.revealed === undefined && !splash.isConnected) times.revealed = performance.now();
                }
                const observer = new MutationObserver(sample);
                observer.observe(percent, { childList: true, subtree: true });
                observer.observe(splash.parentElement, { childList: true });
                window.addEventListener('tantan-lobby-drawn', () => {
                    times.drawn = performance.now();
                    requestAnimationFrame(() => {
                        sample();
                        observer.disconnect();
                        times.nextFrame = performance.now();
                    });
                }, { once: true });
                sample();
            }, { once: true });
        });
        await page.goto(url, { waitUntil: 'domcontentloaded' });
        // ModelScope's public player embeds the game in a cross-origin frame.
        let game;
        const deadline = Date.now() + 90000;
        while (!game && Date.now() < deadline) {
            for (const frame of page.frames()) {
                if (await frame.locator('canvas#canvas').count().catch(() => 0)) {
                    game = frame;
                    break;
                }
            }
            if (!game) await new Promise(resolve => setTimeout(resolve, 100));
        }
        assert.ok(game, 'Game frame missing');
        await game.waitForFunction(() => window.lobbyTiming?.nextFrame > 0, null, { timeout: 120000 });
        const times = await game.evaluate(() => window.lobbyTiming);
        assert.ok(Number.isFinite(times.full) && Number.isFinite(times.revealed), 'Missing completion or reveal');
        assert.ok(times.full >= times.drawn, '100% was displayed before the lobby rendered');
        assert.ok(times.revealed - times.full <= 1000, 'Loading overlay obscured the ready lobby for over one second');
        assert.ok(times.nextFrame - times.full <= 1000, 'No browser frame within one second of completion');
        console.log(JSON.stringify(times));
    } finally {
        await browser.close();
    }
}

verify(process.argv[2], process.argv[3]).catch(error => {
    console.error(error);
    process.exitCode = 1;
});
