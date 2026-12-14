"""Makes the short match sounds (bat, bounce, pad, catch, stumps) for LS the Coach.

All sounds are synthesized here from noise and decaying tones, so they are original. They are built
for phone speakers: most of their energy sits between 600 Hz and 5 kHz, where a phone speaker can
play it, and each one is loud and lasts long enough to be heard over the crowd.

Run: python3 tools/make_match_sfx.py  (needs numpy). Writes into assets/sfx/.
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'sfx')
rng = np.random.default_rng(7)


def t(seconds):
    return np.arange(int(SR * seconds)) / SR


def mode(freq, decay, length, amp=1.0, delay=0.0):
    """A struck tone: a sine that dies away."""
    x = np.zeros(int(SR * length))
    s = int(SR * delay)
    tt = t(length - delay)
    x[s:s + len(tt)] = amp * np.sin(2 * np.pi * freq * tt) * np.exp(-tt / decay)
    return x


def band_noise(lo, hi, decay, length, amp=1.0, delay=0.0, attack=0.001):
    """Noise kept between lo and hi Hz, with a quick attack and a decay."""
    n = int(SR * length)
    spec = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / SR)
    spec[(f < lo) | (f > hi)] = 0
    x = np.fft.irfft(spec, n)
    x /= np.max(np.abs(x)) + 1e-9
    tt = np.arange(n) / SR - delay
    env = np.where(tt < 0, 0, np.minimum(1, np.maximum(tt, 0) / attack) * np.exp(-np.maximum(tt, 0) / decay))
    return amp * x * env


def finish(x, drive=2.2, peak=0.95):
    """Louder without clipping: gentle saturation, then the peak set just under full scale."""
    x = x / (np.max(np.abs(x)) + 1e-9)
    x = np.tanh(drive * x) / np.tanh(drive)
    fade = int(SR * 0.01)
    x[-fade:] *= np.linspace(1, 0, fade)
    return peak * x / np.max(np.abs(x))


def save(name, x):
    data = (np.clip(x, -1, 1) * 32767).astype('<i2').tobytes()
    with wave.open(os.path.join(OUT, name), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)


L = 0.35
bat = (mode(1150, 0.09, L) + mode(1900, 0.07, L, 0.6) + mode(2850, 0.05, L, 0.45) + mode(4100, 0.03, L, 0.3)
       + mode(620, 0.05, L, 0.5) + band_noise(1500, 7000, 0.008, L, 1.4))
save('bat.wav', finish(bat, 2.5))

L = 0.25
bounce = (mode(190, 0.06, L, 0.25) + mode(760, 0.04, L, 1.0) + mode(1320, 0.025, L, 0.6)
          + band_noise(900, 3500, 0.012, L, 1.0))
save('bounce.wav', finish(bounce, 2.0, 0.9))

L = 0.3
pad = band_noise(400, 1600, 0.07, L, 1.0, attack=0.004) + mode(640, 0.06, L, 0.8) + mode(1050, 0.04, L, 0.4)
save('pad.wav', finish(pad, 2.4))

L = 0.3
catch = (band_noise(1800, 6500, 0.015, L, 1.3) + mode(900, 0.05, L, 0.8) + mode(1600, 0.03, L, 0.5)
         + band_noise(500, 1500, 0.04, L, 0.5, delay=0.004))
save('catch.wav', finish(catch, 2.6))

L = 0.6
stumps = np.zeros(int(SR * L))
for d, a in [(0.0, 1.0), (0.045, 0.7), (0.11, 0.5), (0.2, 0.35), (0.31, 0.2)]:
    stumps += (mode(1500, 0.05, L, a, d) + mode(2300, 0.04, L, 0.7 * a, d) + mode(3400, 0.03, L, 0.5 * a, d)
               + mode(820, 0.06, L, 0.5 * a, d) + band_noise(2000, 7000, 0.01, L, 0.8 * a, d))
save('stumps.wav', finish(stumps, 2.2))
print('wrote bat, bounce, pad, catch, stumps')
