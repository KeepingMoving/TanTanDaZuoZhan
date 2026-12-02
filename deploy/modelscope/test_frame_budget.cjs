// Replay browser refresh intervals against the touch match policy in the export shell.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const html = fs.readFileSync(path.join(__dirname, '../../新建游戏项目/ui/boot/loading.html'), 'utf8');
const policy = html.match(/<script id="match-frame-budget">([\s\S]*?)<\/script>/)[1];

function browser(hz, touch = true) {
    const window = new EventTarget();
    const document = new EventTarget();
    const pending = new Map();
    let now = 0, id = 0, scale = 1;
    window.tantanSetRenderScale = value => { scale = value; };
    vm.runInNewContext(policy, {
        window, document, matchMedia: () => ({matches: touch}),
        requestAnimationFrame: fn => { pending.set(++id, fn); return id; },
        cancelAnimationFrame: key => pending.delete(key),
    });
    function frames(count, rate = hz) {
        for (let i = 0; i < count; i++) {
            now += 1000 / rate;
            const callbacks = [...pending.values()];
            pending.clear();
            callbacks.forEach(fn => fn(now));
        }
    }
    const event = (name, fields) => window.dispatchEvent(Object.assign(new Event(name), fields));
    frames(60);
    assert.equal(pending.size, 0, 'Sampling must stop in an idle lobby');
    event('tantan-match-rendering', {detail: true});
    return {frames, event, scale: () => scale};
}

for (const hz of [60, 90, 120]) {
    const game = browser(hz);
    game.frames(240);
    assert.equal(game.scale(), 1, 'Native cadence should keep the full pixel budget');
    game.frames(1, 10);
    game.frames(240);
    assert.equal(game.scale(), 1, 'One hitch must not lower quality');
    game.event('pointerdown', {pointerId: 1});
    game.frames(200, hz / 2);
    assert.equal(game.scale(), 1, 'Keep the drag coordinate system stable');
    game.event('pointerup', {pointerId: 1});
    game.frames(240, hz / 2);
    assert.equal(game.scale(), 0.72, 'Repeated missed refreshes should use both tiers');
    game.event('tantan-match-rendering', {detail: false});
    assert.equal(game.scale(), 1, 'Restore the menu at full density');
}
const desktop = browser(120, false);
desktop.frames(400, 30);
assert.equal(desktop.scale(), 1);

for (const hz of [60, 90, 120]) {
    const game = browser(hz);
    game.event('pointerdown', {pointerId: 1});
    for (let sequence = 0; sequence < 60; sequence++) {
        game.frames(4);
        game.frames(1, hz / 2);
    }
    assert.equal(game.scale(), 1, 'Keep the current aim stable when a quality change is due');
    game.event('pointerup', {pointerId: 1});
    game.frames(1);
    assert.equal(game.scale(), 0.85, 'One recurring missed refresh in five frames should lower one tier after release');
    game.frames(240);
    assert.equal(game.scale(), 0.85, 'Keep readable text when the new tier meets the frame budget');
}
console.log('Touch frame budget passed at 60, 90 and 120 Hz.');
