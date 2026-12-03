"""QA11 lab corpus: EveryAyah 78:1-20, three reciters, local only.

Writes 16 kHz mono s16le PCM variants and a meta.json with reference speech
intervals taken from the clean source energy (independent of the VAD).
"""
import json
import subprocess
import sys
from pathlib import Path

import numpy as np
from scipy import signal

ROOT = Path(sys.argv[1])
SR = 16000
RECITERS = {
    'alafasy': 'Alafasy_128kbps',
    'husary': 'Husary_128kbps',
    'sudais': 'Abdurrahmaan_As-Sudais_192kbps',
}
rng = np.random.default_rng(20261203)


def decode(path):
    raw = subprocess.check_output(
        ['ffmpeg', '-v', 'error', '-i', str(path), '-ac', '1', '-ar',
         str(SR), '-f', 'f32le', '-'])
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def rms_db(x):
    return 20 * np.log10(np.sqrt(np.mean(x * x)) + 1e-12)


def noise(n, db, colour='pink'):
    w = rng.standard_normal(n)
    if colour == 'pink':
        b, a = [0.049922035, -0.095993537, 0.050612699, -0.004408786], \
            [1, -2.494956002, 2.017265875, -0.522189400]
        w = signal.lfilter(b, a, w)
    elif colour == 'brown':
        w = signal.lfilter([1], [1, -0.995], w)
    w = w / np.sqrt(np.mean(w * w))
    return w * 10 ** (db / 20)


def reference(x, frame=512):
    n = len(x) // frame
    e = np.array([rms_db(x[i * frame:(i + 1) * frame]) for i in range(n)])
    active = e > e.max() - 35
    spans, start = [], None
    for i, a in enumerate(active):
        if a and start is None:
            start = i
        if not a and start is not None:
            spans.append([start * frame * 1000 // SR, i * frame * 1000 // SR])
            start = None
    if start is not None:
        spans.append([start * frame * 1000 // SR, n * frame * 1000 // SR])
    return spans


telephone = signal.butter(6, [300, 3400], btype='bandpass', fs=SR,
                          output='sos')
FLOOR_DB = -60  # a phone microphone's room floor, steady


def write(name, x, spans, meta, kind):
    out = ROOT / 'wav' / f'{name}.s16'
    pcm = np.clip(np.round(x * 32767), -32768, 32767).astype('<i2')
    out.write_bytes(pcm.tobytes())
    meta.append({'name': name, 'kind': kind, 'path': str(out),
                 'durationMs': len(x) * 1000 // SR, 'speech': spans})


meta = []
for reciter, folder in RECITERS.items():
    ayahs = [decode(p) for p in sorted((ROOT / 'src' / folder).glob('*.mp3'))]
    gap = np.zeros(int(0.6 * SR))
    lead = np.zeros(2 * SR)
    speech = np.concatenate([lead] + [s for a in ayahs for s in (a, gap)])
    joined = np.concatenate(ayahs)  # no pauses: >30 s continuous
    peak = np.max(np.abs(speech))
    speech, joined = speech * 0.5 / peak, joined * 0.5 / peak
    spans = reference(speech)
    floor = noise(len(speech), FLOOR_DB)
    variants = {
        'clean': speech + floor,
        'quiet24': speech * 10 ** (-24 / 20) + floor,
        'quiet12': speech * 10 ** (-12 / 20) + floor,
        'telephone': signal.sosfilt(telephone, speech) + floor,
        'telephone-quiet12': signal.sosfilt(telephone, speech) * 10 ** (
            -12 / 20) + floor,
        'snr20': speech + noise(len(speech), rms_db(speech[speech != 0]) - 20,
                                'white'),
    }
    for v, x in variants.items():
        write(f'{reciter}-{v}', x, spans, meta, v)
    cold = speech[len(lead):]
    write(f'{reciter}-cold-quiet24', cold * 10 ** (-24 / 20) +
          noise(len(cold), FLOOR_DB), reference(cold), meta, 'cold-quiet24')
    long = np.concatenate([lead * 0, np.zeros(2 * SR), joined])
    write(f'{reciter}-long-quiet24', long * 10 ** (-24 / 20) +
          noise(len(long), FLOOR_DB), reference(long), meta, 'long-quiet24')

# Controls without speech: every activity here is a false alarm.
minute = 60 * SR
write('control-floor', noise(minute, FLOOR_DB), [], meta, 'control')
write('control-fan', noise(minute, -42, 'brown'), [], meta, 'control')
step = np.concatenate([noise(20 * SR, FLOOR_DB),
                       noise(40 * SR, -45, 'pink') +
                       noise(40 * SR, FLOOR_DB)])
write('control-noise-step', step, [], meta, 'control')
(ROOT / 'meta.json').write_text(json.dumps(meta, indent=1))
print(len(meta), 'inputs')
