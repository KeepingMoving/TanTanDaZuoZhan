// The browser's audio thread plays music independently of Godot's render loop.
// Keep the current piece audible while its successor downloads and decodes.
(() => {
    let context, current, retiring, request;
    function wake() {
        const Audio = window.AudioContext || window.webkitAudioContext;
        if (!Audio) return;
        context ||= new Audio();
        if (context.state !== 'running') context.resume().catch(() => {});
    }
    for (const event of ['pointerup', 'touchend', 'keydown']) {
        window.addEventListener(event, wake, {capture: true, passive: true});
    }
    function stop(voice) {
        if (!voice) return;
        voice.source.onended = null;
        voice.source.stop();
        voice.source.disconnect();
        voice.gain.disconnect();
    }
    function url(file) {
        return new URL('music/' + file, document.baseURI).href;
    }
    async function play(file, volume, fade, notify) {
        request?.abort();
        const job = request = new AbortController();
        wake();
        for (const delay of [0, 500, 1500, 3500]) {
            if (delay) await new Promise(resolve => setTimeout(resolve, delay));
            if (job.signal.aborted) return;
            let bytes;
            try {
                const response = await fetch(url(file), {signal: job.signal});
                if (!response.ok) throw Error(response.statusText);
                bytes = await response.arrayBuffer();
            } catch {
                if (job.signal.aborted) return;
                continue;
            }
            let buffer;
            try {
                buffer = await context.decodeAudioData(bytes);
            } catch {
                if (!job.signal.aborted) notify('fallback');
                return;
            }
            if (job.signal.aborted) return;
            stop(retiring);
            retiring = current;
            const source = context.createBufferSource();
            const gain = context.createGain();
            current = {source, gain};
            const now = context.currentTime;
            source.buffer = buffer;
            source.connect(gain).connect(context.destination);
            if (retiring) {
                const old = retiring;
                old.source.onended = () => {
                    old.source.disconnect();
                    old.gain.disconnect();
                    if (retiring === old) retiring = null;
                };
                old.gain.gain.cancelScheduledValues(now);
                old.gain.gain.setValueAtTime(old.gain.gain.value, now);
                old.gain.gain.linearRampToValueAtTime(0, now + fade);
                old.source.stop(now + fade);
            }
            gain.gain.setValueAtTime(retiring ? 0 : volume, now);
            gain.gain.linearRampToValueAtTime(volume, now + fade);
            source.onended = () => {
                source.disconnect();
                gain.disconnect();
                current = null;
                if (!job.signal.aborted) notify('ended');
            };
            source.start();
            notify('started');
            return;
        }
        if (!job.signal.aborted) notify('retry');
    }
    function clear() {
        request?.abort();
        stop(retiring);
        stop(current);
        retiring = current = null;
    }
    window.tantanMusic = {play, clear, url};
})();
