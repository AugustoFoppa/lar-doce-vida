"""Gera os efeitos e as músicas do jogo em assets/audio/*.wav (obra própria, CC0).
Só a biblioteca padrão. Rodar: python -I tools/gen_audio.py"""
import array
import math
import os
import random
import wave

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio")
RATE = 22050
TAU = math.tau


class Track:
    def __init__(self, seconds, loop=False):
        self.n = int(seconds * RATE)
        self.data = [0.0] * self.n
        self.loop = loop  # sobras das notas voltam para o começo (laço sem emenda)

    def add(self, start, samples, volume):
        first = int(start * RATE)
        for i, v in enumerate(samples):
            j = first + i
            if j >= self.n:
                if not self.loop:
                    break
                j %= self.n
            self.data[j] += v * volume

    def save(self, name, peak=0.85, rate=RATE):
        top = max(max(abs(v) for v in self.data), 1e-6)
        k = min(1.0, peak / top)
        pcm = array.array("h", (int(v * k * 32000) for v in self.data))
        with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(rate)
            f.writeframes(pcm.tobytes())


CACHE = {}


def note(freq, length, partials, attack=0.006, decay=3.0, release=0.05, vibrato=0.0):
    key = (round(freq, 2), round(length, 3), partials, attack, decay, release, vibrato)
    if key not in CACHE:
        out = []
        count = int((length + release) * RATE)
        for i in range(count):
            t = i / RATE
            env = min(t / attack, 1.0) * math.exp(-decay * t)
            if t > length:
                env *= max(0.0, 1.0 - (t - length) / release)
            phase = TAU * freq * t + (vibrato * math.sin(TAU * 5.0 * t))
            out.append(sum(a * math.sin(phase * h) for h, a in partials) * env)
        CACHE[key] = out
    return CACHE[key]


def noise(length, smooth, seed, attack=0.005, decay=8.0, highpass=False):
    rnd = random.Random(seed)
    out, last = [], 0.0
    for i in range(int(length * RATE)):
        t = i / RATE
        x = rnd.uniform(-1, 1)
        last = last * smooth + x * (1 - smooth)
        v = x - last if highpass else last
        fade = min(t / attack, 1.0) * math.exp(-decay * t) * min(1.0, (length - t) / 0.02)
        out.append(v * fade)
    return out


def sweep(f0, f1, length, decay=4.0):
    out, phase = [], 0.0
    for i in range(int(length * RATE)):
        t = i / RATE
        phase += TAU * (f0 + (f1 - f0) * t / length) / RATE
        out.append(math.sin(phase) * min(t / 0.005, 1.0) * math.exp(-decay * t) * min(1.0, (length - t) / 0.02))
    return out


MARIMBA = ((1, 1.0), (4, 0.18), (2, 0.08))
BELL = ((1, 1.0), (2.76, 0.35), (5.4, 0.12))
FLUTE = ((1, 1.0), (2, 0.12), (3, 0.04))
PAD = ((1, 1.0), (2, 0.18))
BASS = ((1, 1.0), (2, 0.3), (3, 0.08))
PLUCK = ((1, 1.0), (2, 0.45), (3, 0.2), (4, 0.08))


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12.0)


def effects():
    def fx(name, length, parts, peak=0.7):
        t = Track(length)
        for start, samples, volume in parts:
            t.add(start, samples, volume)
        t.save(name, peak)

    def bells(seq, decay=6.0, partials=MARIMBA, dur=0.18):
        return [(s, note(midi(m), dur, partials, decay=decay, release=0.2), 0.5) for s, m in seq]

    fx("click", 0.09, [(0, note(midi(84), 0.03, MARIMBA, decay=60, release=0.03), 0.6)], 0.4)
    fx("buy", 0.55, bells([(0, 83), (0.09, 88)]))
    fx("sell", 0.55, bells([(0, 88), (0.09, 81)]))
    fx("coin", 0.5, bells([(0, 95), (0.06, 100)], 9, BELL, 0.1), 0.45)
    fx("error", 0.4, bells([(0, 57), (0.13, 53)], 8, FLUTE, 0.12), 0.45)
    fx("notify", 0.55, bells([(0, 79), (0.1, 84)], 5, FLUTE), 0.4)
    fx("save", 0.6, bells([(0, 72), (0.08, 76), (0.16, 79)], 6), 0.4)
    fx("level_up", 1.1, bells([(0, 72), (0.11, 76), (0.22, 79), (0.33, 84)], 3, BELL, 0.35))
    fx("birthday", 2.4, bells([(0, 72), (0.25, 72), (0.42, 74), (0.8, 72), (1.18, 77), (1.55, 76)], 3, MARIMBA, 0.3))
    fx("doorbell", 1.6, bells([(0, 76), (0.45, 72)], 2.4, BELL, 0.7))
    fx("phone", 1.3, [(s, note(midi(84 if i % 2 else 88), 0.06, FLUTE, decay=3, release=0.02), 0.5)
                      for i, s in enumerate([k * 0.07 for k in range(6)] + [0.7 + k * 0.07 for k in range(6)])], 0.4)
    fx("place", 0.25, [(0, sweep(180, 90, 0.12, 18), 1.0), (0, noise(0.06, 0.6, 3, decay=60), 0.6)])
    fx("door", 0.7, [(0, sweep(130, 70, 0.14, 14), 0.9), (0.02, noise(0.3, 0.85, 4, decay=10), 0.5), (0.3, note(midi(50), 0.04, PLUCK, decay=30), 0.4)])
    fx("water", 1.2, [(0, noise(1.1, 0.55, 5, 0.15, 0.8), 0.9)] + [(0.08 + 0.09 * i, sweep(500 + 80 * (i % 4), 900 + 60 * (i % 3), 0.05, 20), 0.12) for i in range(11)], 0.45)
    r = random.Random(9)
    fx("fry", 1.4, [(0, noise(1.35, 0.3, 6, 0.1, 0.5, True), 0.35)] + [(r.uniform(0, 1.3), noise(0.02, 0.1, i, decay=120, highpass=True), r.uniform(0.3, 0.9)) for i in range(60)], 0.4)
    fx("eat", 0.6, [(s, noise(0.09, 0.7, 10 + i, decay=30), 0.9) for i, s in enumerate([0, 0.19, 0.38])], 0.55)
    fx("steps", 0.18, [(0, noise(0.07, 0.88, 21, decay=40), 1.0), (0, sweep(110, 70, 0.06, 30), 0.4)], 0.35)
    r = random.Random(31)
    fx("applause", 2.2, [(r.uniform(0, 1.8), noise(0.04, 0.35, 100 + i, decay=70), r.uniform(0.3, 1.0) * 0.5) for i in range(220)], 0.6)
    fx("zzz", 1.6, [(0, noise(0.8, 0.95, 41, 0.35, 1.0), 0.8), (0.85, noise(0.7, 0.9, 42, 0.2, 2.5), 0.45)], 0.35)
    fx("heart", 0.9, bells([(0, 76), (0.12, 83), (0.3, 88)], 4, FLUTE, 0.25), 0.4)
    fx("balloon", 0.16, [(0, sweep(420, 880, 0.1, 10), 0.8)], 0.3)
    r = random.Random(51)
    fx("rain", 3.0, [(0, noise(3.0, 0.6, 52, 0.6, 0.1), 0.5)] + [(r.uniform(0, 2.9), noise(0.015, 0.2, 200 + i, decay=150, highpass=True), r.uniform(0.1, 0.5)) for i in range(150)], 0.3)
    r = random.Random(61)
    chirps = []
    for start in [0.0, 0.18, 0.34, 1.0, 1.12, 1.9, 2.02, 2.14]:
        base = r.uniform(2400, 3400)
        chirps.append((start, sweep(base, base * r.uniform(1.15, 1.5), 0.09, 8), 0.5))
    fx("birds", 2.4, chirps, 0.25)


SCALE = [0, 2, 4, 7, 9]  # pentatônica maior


def degree(root, d):
    return root + 12 * (d // 5) + SCALE[d % 5]


def song(name, bpm, root, chords, seed, lead, lead_vol, pad_vol, bass_vol, shaker=0.0, kick=0.0, density=0.7, decay=3.0,
         total_bars=32):
    """Forma A A B A em compassos de 4 tempos; a melodia de A volta, a de B passeia."""
    beat = 60.0 / bpm
    bar = beat * 4
    track = Track(total_bars * bar, loop=True)

    def phrase(rnd, lift):
        notes, d = [], 5 + lift
        for b in range(8):
            chord = chords[b % len(chords)]
            step = 0.0
            while step < 4.0:
                length = rnd.choice([0.5, 0.5, 1.0, 1.0, 1.5, 2.0])
                length = min(length, 4.0 - step)
                if rnd.random() < density or step == 0.0:
                    d = max(2, min(11, d + rnd.choice([-2, -1, -1, 1, 1, 2])))
                    if step in (0.0, 2.0):  # tempo forte: nota do acorde
                        near = [k for k in range(2, 12) if (degree(0, k) % 12) in [c % 12 for c in chord]]
                        if near:
                            d = min(near, key=lambda k: abs(k - d))
                    notes.append((b * 4 + step, length, degree(root + 12, d)))
                step += length
        notes[-1] = (notes[-1][0], notes[-1][1], root + 24)  # a frase termina na tônica
        return notes

    a = phrase(random.Random(seed), 0)
    b = phrase(random.Random(seed + 1), 2)
    sections = [a, a, b, a]
    for s in range(total_bars // 8):
        base = s * 8 * bar
        for start, length, m in sections[s % 4]:
            track.add(base + start * beat, note(midi(m), length * beat * 0.9, lead, decay=decay, release=0.25), lead_vol)
        for bar_i in range(8):
            chord = chords[bar_i % len(chords)]
            t = base + bar_i * bar
            for c in chord:
                track.add(t, note(midi(root + c), bar * 0.95, PAD, attack=0.35, decay=0.25, release=0.5), pad_vol / len(chord))
            for k, offset in enumerate([0, 2]):
                m = root - 12 + chord[0] + (7 if k == 1 and bar_i % 2 else 0)
                track.add(t + offset * beat, note(midi(m), beat * 1.5, BASS, decay=2.5, release=0.12), bass_vol)
            # Arpejo delicado nos contratempos.
            for k in range(4):
                track.add(t + (k + 0.5) * beat, note(midi(root + 12 + chord[k % len(chord)]), beat * 0.3, MARIMBA, decay=9), lead_vol * 0.22)
            if shaker:
                for k in range(8):
                    track.add(t + k * beat / 2, noise(0.05, 0.2, k % 2, decay=70, highpass=True), shaker * (1.0 if k % 2 else 0.6))
            if kick:
                for k in range(4):
                    track.add(t + k * beat, sweep(120, 55, 0.12, 22), kick)
    track.save("music_" + name, 0.7)
    CACHE.clear()


def music():
    home = [[0, 4, 7], [9, 12, 16], [5, 9, 12], [7, 11, 14]]
    song("menu", 84, 60, home, 11, MARIMBA, 0.5, 0.2, 0.22)
    song("day", 96, 62, [[0, 4, 7], [5, 9, 12], [0, 4, 7], [7, 11, 14]], 23, PLUCK, 0.3, 0.16, 0.2, shaker=0.05, density=0.6, decay=4.0)
    song("night", 68, 57, [[0, 4, 7], [5, 9, 12], [9, 12, 16], [7, 11, 14]], 37, FLUTE, 0.28, 0.24, 0.16, density=0.5, decay=1.6,
         total_bars=24)
    song("party", 118, 64, [[0, 4, 7], [7, 11, 14], [9, 12, 16], [5, 9, 12]], 41, PLUCK, 0.34, 0.14, 0.28, shaker=0.12, kick=0.32,
         density=0.8, decay=4.5, total_bars=32)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    effects()
    music()
    for f in sorted(os.listdir(OUT)):
        if f.endswith(".wav"):
            with wave.open(os.path.join(OUT, f)) as w:
                print(f, round(w.getnframes() / w.getframerate(), 2))
