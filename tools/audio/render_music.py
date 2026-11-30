"""Perform the editable scores as GM MIDI and print game-ready stereo Vorbis masters."""

import argparse
import json
from pathlib import Path
import re
import struct
import subprocess

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

from music_scores import SCORES


PPQ = 480
RATE = 44100
PITCH = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
SCALE = {"major": (0, 2, 4, 5, 7, 9, 11), "minor": (0, 2, 3, 5, 7, 8, 10),
         "dorian": (0, 2, 3, 5, 7, 9, 10), "mixolydian": (0, 2, 4, 5, 7, 9, 10)}
CHORDS = {"": (0, 4, 7), "m": (0, 3, 7), "7": (0, 4, 7, 10), "9": (0, 4, 7, 10, 14),
          "13": (0, 4, 7, 10, 21), "6": (0, 4, 7, 9), "69": (0, 4, 7, 9, 14),
          "maj7": (0, 4, 7, 11), "maj9": (0, 4, 7, 11, 14),
          "m7": (0, 3, 7, 10), "m9": (0, 3, 7, 10, 14)}

# Each groove has its own bass line, comping rhythm, arpeggio and kit. Bass keys
# R/3/5/8 are chord degrees and a approaches the next root. On the drum grids
# digits are velocities, not MIDI pitches. The sixteenths divide a whole bar.
# Notes can be tied with '-' or followed by an explicit rest '.'.
GROOVES = {
    # bass, comp, figure, kick, snare, hat, auxiliary pitch/grid, swing delay
    "pocket": ("R--.5.Ra", ".c..c.c.", "0.2.13.2", "8.....5.7..5....", "....8.......8..3", "7464646474646456", 37, "...3......4.....", .055),
    "waltz": ("R--.5.", "..c.c.", "0.2312", "7.........4.", "....5...5...", "5.344.5.344.", 80, ".........3..", .025),
    "samba": ("R..55.Ra", "c..c..c.", ".12.03.1", "7..4....7..5....", "..4....5....6..3", "5474547454745474", 67, "..5...4..5..6...", 0),
    "breaks": ("RR..5R.a", "..c..c.c", "0..1.2.1", "8..4..6...7..4..", "....8..2....9.3.", "7.45.5647.547.65", 54, "....4.......5...", .025),
    "disco": ("R858R53a", ".c.c.c.c", ".2.1.3.2", "8...7...8...7...", "....8.......8...", "..8...7...8...76", 70, "4.254.254.254.25", 0),
    "parade": ("R.R.5.5a", "c..c..c.", "0.201.32", "8.....5.7..5....", "3.348.3.3.348..4", "6...5.3.6...5.4.", 77, "..6..3...5...4..", 0),
    "bossa": ("R--55--a", "c..c..c.", "0.12..21", "6.....4.6.....5.", "....5..4....5...", "5.345.445.345.44", 37, "...4......5....3", .013),
    "ripples": ("R--.5-", "c...c.", "012310", "7.......4...", "......5.....", "5.34.45.34.4", 76, "...5.....4..", 0),
    "island": ("R.5R..5a", ".c.c..c.", "0.2.1..3", "7.....6.7....6..", "....6.......7...", "546.546.546.546.", 75, "...6..4...6..4..", .025),
    "chase": ("R.R85.Ra", "c...c.c.", "02031213", "8..4..6.8...6...", "....8..3....8.4.", "6556655665566556", 50, "......5.......6.", 0),
    "garage": ("R..5.R3a", "..c..c..", "0..21.3.", "8.....5...7...5.", "....8.......8..4", "6.546.457.546.45", 70, "..4..4....4..4..", .12),
    "skate": ("RR5RR53a", "c.c.c.cc", "0.2.1.31", "8...5.7.8..5..6.", "....8.......9..4", "7.5.7.5.7.5.7.56", 54, "....5.......5...", .015),
}

# Pan, MIDI channel volume and reverb send for each chair, independent of velocity.
CHAIRS = (
    ("Lead", 0, 63, 100, 19),
    ("Answer", 1, 83, 74, 24),
    ("Comp", 2, 43, 79, 21),
    ("Figure", 3, 88, 65, 27),
    ("Bass", 4, 63, 95, 5),
    ("Kit", 9, 61, 100, 10),
)


def note_name(name):
    match = re.fullmatch(r"([A-G])([b#]?)(-?\d+)", name)
    letter, accidental, octave = match.groups()
    return 12 * (int(octave) + 1) + PITCH[letter] + {"": 0, "#": 1, "b": -1}[accidental]


def chord(name):
    letter, accidental, quality = re.fullmatch(r"([A-G])([#b]?)(.*)", name).groups()
    root = (PITCH[letter] + {"": 0, "#": 1, "b": -1}[accidental]) % 12
    return root, CHORDS[quality]


def in_register(pitch_class, center):
    return pitch_class + 12 * round((center - pitch_class) / 12)


def voice_chord(root, intervals, previous):
    # Four-note comp voicings. Omit the fifth when a ninth or thirteenth is present.
    tones = [root + i for i in intervals if len(intervals) < 5 or i != 7]
    candidates = []
    for inversion in range(len(tones)):
        stack = sorted((n - tones[inversion]) % 12 + tones[inversion] for n in tones)
        for octave in range(3, 6):
            notes = [n + 12 * octave for n in stack]
            if notes[0] < 48 or notes[-1] > 76:
                continue
            distance = sum(min(abs(n - p) for p in previous) for n in notes)
            candidates.append((distance + abs(np.mean(notes) - 61.5) * .7, notes))
    return min(candidates, key=lambda pair: pair[0])[1]


def grid_notes(grid, beats):
    cells = grid.split() if " " in grid else list(grid)
    unit = beats / len(cells)
    for index, cell in enumerate(cells):
        if cell in (".", "-"):
            continue
        end = index + 1
        while end < len(cells) and cells[end] == "-":
            end += 1
        yield index * unit, (end - index) * unit, cell


def make_parts(song):
    head = [bar.strip() for bar in song.head.split("|")]
    bridge = [bar.strip() for bar in song.bridge.split("|")]
    tag = [bar.strip() for bar in song.tag.split("|")]
    assert len(head) == len(bridge) == 8 and len(tag) == 2
    chords = [chord(c) for c in song.harmony.replace("|", "").split()]
    assert len(chords) == 16
    chords += chords[:8]
    line = head + bridge + head[:6] + tag
    assert all(len(b.split()) in (song.meter * 2, song.meter * 4) for b in line)
    bass, comp, figure, kick, snare, hat, aux_pitch, aux, swing = GROOVES[song.groove]
    beats = song.meter
    tonic = note_name(song.tonic)
    scale = SCALE[song.mode]
    rng = np.random.default_rng(sum(map(ord, song.title)))
    parts = [[] for _ in CHAIRS]
    previous = [55, 59, 62, 66]

    def scale_note(degree):
        return tonic + scale[(degree - 1) % 7] + 12 * ((degree - 1) // 7)

    def add(part, pos, duration, pitch, velocity):
        if abs(pos * 2 % 2 - 1) < .01:
            pos += swing
        jitter = rng.uniform(-.009, .009) if part != 5 else rng.uniform(-.004, .004)
        start = max(0, round((pos + jitter) * PPQ))
        finish = min(24 * beats * PPQ, max(start + 1, round((pos + duration + jitter) * PPQ)))
        if start < finish:
            parts[part].append((start, finish, int(pitch), min(122, max(1, round(velocity + rng.uniform(-3, 3))))))

    for bar, (root, intervals) in enumerate(chords):
        start = bar * beats
        bridge_bar = 8 <= bar < 16
        return_bar = bar >= 16
        turn = bar % 8 == 7
        lift = (bar % 4) * 1.7 + (5 if return_bar else 0)
        low = in_register(root, 40)
        notes = voice_chord(root, intervals, previous)
        previous = notes
        melody = list(grid_notes(line[bar], beats))
        for index, (at, width, degree) in enumerate(melody):
            pitch = scale_note(int(degree))
            # B opens the register and trades its second and fourth phrases to the reply chair.
            chair = 1 if bridge_bar and bar % 4 in (1, 3) else 0
            gate = .93 if width >= 1 else (.83 if index % 2 == 0 else .73)
            velocity = (89 if index == 0 else 80) + lift + min(width, 2) * 3
            add(chair, start + at, width * gate, pitch, velocity)
        # Phrase-end answers in a lower register leave the foreground clear.
        if bar % 4 in (1, 3) and not bridge_bar:
            free = melody[-1][0] + melody[-1][1]
            if beats - free >= .48:
                target_pc = (root + intervals[1]) % 12
                add(1, start + free + .04, min(.66, beats - free - .05),
                    in_register(target_pc, tonic + 4), 81 + lift * .3)
        if return_bar and bar % 4 == 2:
            for at, width, degree in melody[:2]:
                # Double the return's rhythmic motif in diatonic thirds, below the lead.
                add(1, start + at + .015, width * .72, scale_note(int(degree) - 2), 65)
        next_low = in_register(chords[(bar + 1) % 24][0], 40)
        bass_tones = {"R": low, "3": low + intervals[1], "5": low + 7, "8": low + 12,
                      "a": next_low + (1 if low > next_low else -1)}
        bass_grid = "R---5---" if bridge_bar and bar % 4 in (0, 2) and beats == 4 else bass
        for at, width, token in grid_notes(bass_grid, beats):
            add(4, start + at, width * (.68 if token == "a" else .88), bass_tones[token],
                92 + (6 if at == 0 else -4) + lift * .45)
        for at, width, _ in grid_notes(comp, beats):
            if bridge_bar and bar % 4 == 0 and at > 1:
                continue
            length = width * .75 if song.groove not in ("chase", "garage", "ripples") else min(width * 1.7, beats - at)
            for step, pitch in enumerate(notes):
                add(2, start + at + .012 * step, length, pitch, 67 + 3 * step + lift * .4)
        # The figure enters after the hook is established; later the bridge thins back down.
        if 2 <= bar < 8 or 12 <= bar < 23:
            ladder = [in_register(root, 66)]
            ladder.extend(ladder[0] + i for i in intervals[1:3])
            ladder.append(ladder[0] + 12)
            for at, width, step in grid_notes(figure, beats):
                add(3, start + at, width * .76, ladder[int(step)], 61 + (int(at) % 3) * 4 + lift * .3)
        cymbal = 51 if bridge_bar else 42
        for pitch, grid, base in [(36, kick, 41), (38, snare, 34), (cymbal, hat, 23), (aux_pitch, aux, 30)]:
            for at, _, velocity in grid_notes(grid, beats):
                if (bar == 8 and at < 1.5 and pitch != 36) or (turn and at > beats - .82 and pitch != 36):
                    continue
                if pitch == aux_pitch and bar < 2:
                    continue
                add(5, start + at, .13, pitch, base + int(velocity) * 6 + lift * .3)
        if bar in (7, 15, 23):
            fill = [45, 47, 50] if song.groove in ("breaks", "parade", "skate", "chase") else [64, 62, 54]
            for index, pitch in enumerate(fill):
                add(5, start + beats - .75 + .25 * index, .17, pitch, 65 + index * 7)
        if bar in (8, 16) and beats == 4:
            add(5, start, .5, 49, 64 if bar == 8 else 79)
    return parts


def varint(value):
    out = [value & 127]
    while value > 127:
        value >>= 7
        out.append((value & 127) | 128)
    return bytes(reversed(out))


def write_midi(path, song, parts, cycles=1):
    def chunk(events, end):
        data = bytearray()
        last = 0
        for tick, order, event in sorted(events):
            data.extend(varint(tick - last) + event)
            last = tick
        data.extend(varint(max(0, end - last)) + b"\xff\x2f\x00")
        return b"MTrk" + struct.pack(">I", len(data)) + data

    tempo = round(60_000_000 / song.bpm)
    period = 24 * song.meter * PPQ
    tracks = [chunk([(0, 0, b"\xff\x51\x03" + tempo.to_bytes(3, "big")),
                     (0, 1, bytes([255, 88, 4, song.meter, 2, 24, 8]))], period * cycles)]
    for i, (name, channel, pan, volume, reverb) in enumerate(CHAIRS):
        events = [(0, 0, bytes([255, 3, len(name)]) + name.encode("ascii"))]
        if i < 5:
            events.append((0, 1, bytes([192 + channel, song.instruments[i]])))
        for control, value in ((7, volume), (10, pan), (91, reverb), (93, 5 if i in (1, 2) else 0)):
            events.append((0, 1, bytes([176 + channel, control, value])))
        for cycle in range(cycles):
            for start, end, key, vel in parts[i]:
                offset = cycle * period
                events.append((offset + start, 3, bytes([144 + channel, key, vel])))
                events.append((offset + end, 2, bytes([128 + channel, key, 0])))
        tracks.append(chunk(events, period * cycles))
    path.write_bytes(b"MThd" + struct.pack(">IHHH", 6, 1, len(tracks), PPQ) + b"".join(tracks))


def loudness(ffmpeg, path):
    run = subprocess.run([ffmpeg, "-hide_banner", "-nostdin", "-i", str(path), "-af",
                          "loudnorm=I=-16:TP=-1.3:LRA=11:print_format=json", "-f", "null", "-"],
                         capture_output=True, check=True)
    log = run.stderr.decode(errors="replace")
    report = json.loads(log[log.rindex("{"):])
    return float(report["input_i"]), float(report["input_tp"])


def master(audio, level, peak):
    # Reduce only the peaks that would outrun the headroom after loudness matching.
    # The stereo pair shares one gain, so a snare to one side never moves the image.
    audio *= 10 ** ((-16.1 - level) / 20)
    if peak - 16.1 - level > -1.7:
        amplitude = np.max(np.abs(audio), axis=1)
        knee, ceiling = 10 ** (-5 / 20), 10 ** (-1.9 / 20)
        hot = amplitude > knee
        above = (amplitude[hot] - knee) / (ceiling - knee)
        rounded = knee + (ceiling - knee) * np.tanh(above)
        audio[hot] *= (rounded / amplitude[hot])[:, None]
    return audio


def render(key, song, args):
    work = args.work / key
    work.mkdir(parents=True, exist_ok=True)
    parts = make_parts(song)
    write_midi(args.midi / (key + ".mid"), song, parts)
    # Print the second pass. Release tails and the room from the end of the score
    # are already sounding across beat one, just as they would in a live repeat.
    performance = work / "performance.mid"
    write_midi(performance, song, parts, cycles=3)
    raw_path = work / "performance.wav"
    command = [args.fluid, "-n", "-i", "-q", "-F", str(raw_path), "-T", "wav", "-O", "float",
               "-r", str(RATE), "-g", "0.45", "-o", "synth.reverb.room-size=0.38",
               "-o", "synth.reverb.level=0.36", "-o", "synth.reverb.damp=0.62",
               "-o", "synth.chorus.level=0.35", str(args.bank), str(performance)]
    subprocess.run(command, check=True, capture_output=True)
    rate, raw = wavfile.read(raw_path)
    assert rate == RATE
    period = 24 * song.meter * round(60_000_000 / song.bpm) / 1_000_000
    first, last = round(rate * period), round(rate * period * 2)
    # A sub-beat look-back also initializes the DC filter to the preceding room tone.
    guard = rate // 2
    audio = sosfilt(butter(2, 27, "highpass", fs=RATE, output="sos"), raw[first-guard:last], axis=0)
    tail, audio = audio[:guard], audio[guard:]
    fade = 256
    blend = np.linspace(0, 1, fade)[:, None]
    audio[-fade:] = audio[-fade:] * (1 - blend) + tail[-fade:] * blend
    pre = work / "loop.wav"
    wavfile.write(pre, RATE, audio.astype(np.float32))
    original_lufs, peak = loudness(args.ffmpeg, pre)
    wavfile.write(pre, RATE, master(audio, original_lufs, peak).astype(np.float32))
    out = args.ogg / (key + ".ogg")
    subprocess.run([args.ffmpeg, "-loglevel", "error", "-y", "-i", str(pre), "-c:a", "libvorbis", "-q:a", "3.8",
                    "-metadata", "title=" + song.title, "-metadata", "artist=弹弹大作战", str(out)], check=True)
    volume, true_peak = loudness(args.ffmpeg, out)
    print(f"{key}: {song.title}, {song.bpm} BPM, {period:.3f}s, {volume:.1f} LUFS, {true_peak:.1f} dBTP", flush=True)
    raw_path.unlink()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("fluid", "bank", "ffmpeg", "work", "midi", "ogg"):
        parser.add_argument("--" + name, required=True, type=Path)
    parser.add_argument("tracks", nargs="*", help="Track IDs; defaults to the full score book")
    args = parser.parse_args()
    if any(track not in SCORES for track in args.tracks):
        parser.error("Unknown track ID")
    for folder in (args.work, args.ogg, args.midi):
        folder.mkdir(parents=True, exist_ok=True)
    for track in args.tracks or SCORES:
        render(track, SCORES[track], args)
