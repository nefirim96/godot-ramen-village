"""
Commercial-Grade Procedural Music & Foley SFX Synthesizer for Ramen Village
Generates 100% copyright-free, seamless-looping 22,050 Hz 16-bit WAV assets:
- 4 Zone BGMs:
  1. bgm_cafe_lofi.wav     (Warm Rhodes Jazz Lo-Fi + upright bass + soft brush beat)
  2. bgm_outlet_jazz.wav   (Upbeat Bossa Nova Lounge keys + walking bass + shaker)
  3. bgm_park_healing.wav  (Music-box/harp arpeggios + gentle lake waves + birdsong)
  4. bgm_arcade_retro.wav  (16-bit Chiptune melody + arpeggio chords + punchy bass)
- 8 Realistic Foley SFX:
  1. sfx_water_pour.wav
  2. sfx_boil_loop.wav
  3. sfx_topping_plop.wav
  4. sfx_slurp.wav
  5. sfx_complete_fanfare.wav
  6. sfx_ui_click.wav
  7. sfx_footstep.wav
  8. sfx_door_chime.wav
"""

import math
import os
import wave
import numpy as np

OUT_DIR = r"D:\godot-web-game\assets\audio"
SR = 22050
np.random.seed(2026)


def save_wav(filename, signal, sr=SR):
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, filename)
    sig = np.clip(signal, -0.96, 0.96)
    pcm = (sig * 32767.0).astype(np.int16)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())
    print(f"[AUDIO] {filename:26s} | {len(pcm)/sr:5.2f}s | {os.path.getsize(path)/1024.0:6.1f}KB")


def midi_to_hz(m):
    return 440.0 * (2.0 ** ((m - 69.0) / 12.0))


def lowpass_1pole(x, cutoff_hz, sr=SR):
    rc = 1.0 / (2.0 * math.pi * max(cutoff_hz, 20.0))
    dt = 1.0 / sr
    alpha = dt / (rc + dt)
    out = np.empty_like(x)
    y = 0.0
    # Fast vectorized IIR via scipy if available, else clean loop for short buffers or chunked
    for i in range(len(x)):
        y += alpha * (x[i] - y)
        out[i] = y
    return out


def rhodes_note(freq, dur, vel=0.25, sr=SR):
    n = int(dur * sr)
    t = np.arange(n, dtype=np.float32) / sr
    # Warm FM tine + fundamental electric piano
    mod = np.exp(-t * 9.0) * 1.35 * np.sin(2 * np.pi * freq * 2.0 * t)
    bell = np.exp(-t * 22.0) * 0.22 * np.sin(2 * np.pi * freq * 7.0 * t)
    body = np.sin(2 * np.pi * freq * t + mod) + 0.28 * np.sin(2 * np.pi * freq * 2.0 * t)
    env = (1.0 - np.exp(-t * 140.0)) * np.exp(-t * 2.1)
    # Subtle tremolo
    trem = 1.0 + 0.12 * np.sin(2 * np.pi * 4.5 * t)
    # Smooth release fade on last 25ms to avoid clicks
    rel = min(int(0.025 * sr), n // 4)
    if rel > 0:
        env[-rel:] *= np.linspace(1.0, 0.0, rel)
    return (body + bell) * env * trem * vel


def bass_note(freq, dur, vel=0.32, sr=SR):
    n = int(dur * sr)
    t = np.arange(n, dtype=np.float32) / sr
    sig = np.sin(2 * np.pi * freq * t) + 0.35 * np.sin(2 * np.pi * freq * 2.0 * t) * np.exp(-t * 6.0)
    env = (1.0 - np.exp(-t * 90.0)) * np.exp(-t * 3.4)
    rel = min(int(0.02 * sr), n // 4)
    if rel > 0:
        env[-rel:] *= np.linspace(1.0, 0.0, rel)
    return sig * env * vel


def add_clip(mix, clip, start_idx):
    L = len(mix)
    # Wrap around seamlessly for loopable BGM!
    idx = np.arange(start_idx, start_idx + len(clip)) % L
    np.add.at(mix, idx, clip)


# ---------------- 1. BGM: RAMEN CAFE LO-FI (16.0s @ 75 BPM = 20 beats / 5 bars? Use 80 BPM: 6 bars = 18s or 75 BPM: 4 bars = 12.8s) ----------------
def build_bgm_cafe_lofi():
    bpm = 75.0
    beat = 60.0 / bpm  # 0.8s per beat -> 4 bars (16 beats) = 12.80s exact seamless loop!
    total_dur = 16.0 * beat
    N = int(round(total_dur * SR))
    mix = np.zeros(N, dtype=np.float32)

    # Lush Lo-Fi Jazz progression: Fmaj9 | Em7 A7b9 | Dm9 | G13 Cmaj9
    chords = [
        (0.0, 4.0, [53, 57, 60, 64, 67]),      # Fmaj9
        (4.0, 2.0, [52, 55, 59, 62, 67]),      # Em7
        (6.0, 2.0, [57, 61, 64, 67, 70]),      # A7b9
        (8.0, 4.0, [50, 53, 57, 60, 64]),      # Dm9
        (12.0, 2.0, [55, 59, 62, 64, 69]),     # G13
        (14.0, 2.0, [48, 52, 55, 59, 62]),     # Cmaj9
    ]
    for b_start, b_len, notes in chords:
        for ni, m in enumerate(notes):
            # Gentle human strum offset
            st = int((b_start * beat + ni * 0.032) * SR)
            add_clip(mix, rhodes_note(midi_to_hz(m), b_len * beat * 0.96, vel=0.11), st)

    # Gentle top Rhodes melody notes
    melody = [
        (1.5, 1.2, 72), (3.0, 0.9, 76), (3.5, 0.9, 74),
        (5.5, 1.2, 71), (7.0, 1.0, 69),
        (9.5, 1.2, 72), (11.0, 0.9, 74), (11.5, 0.9, 76),
        (13.0, 1.0, 79), (14.5, 1.4, 76),
    ]
    for b_st, b_ln, m in melody:
        add_clip(mix, rhodes_note(midi_to_hz(m), b_ln * beat, vel=0.10), int(b_st * beat * SR))

    # Warm upright bassline
    bass = [
        (0.0, 1.8, 41), (2.0, 1.5, 48), (3.5, 0.5, 45),
        (4.0, 1.8, 40), (6.0, 1.8, 45),
        (8.0, 1.8, 38), (10.0, 1.5, 45), (11.5, 0.5, 41),
        (12.0, 1.8, 43), (14.0, 1.8, 36),
    ]
    for b_st, b_ln, m in bass:
        add_clip(mix, bass_note(midi_to_hz(m), b_ln * beat, vel=0.24), int(b_st * beat * SR))

    # Soft Lo-Fi drum groove (warm thump kick + brushed snare + swung hi-hat)
    for b in range(16):
        # Kick on 0, 2.5
        if b % 4 == 0:
            kt = np.arange(int(0.18 * SR), dtype=np.float32) / SR
            kick = np.sin(2 * np.pi * (115 * np.exp(-kt * 26) + 46) * kt) * np.exp(-kt * 16) * 0.28
            add_clip(mix, kick, int(b * beat * SR))
        if b % 4 == 2:
            kt = np.arange(int(0.16 * SR), dtype=np.float32) / SR
            kick = np.sin(2 * np.pi * (105 * np.exp(-kt * 26) + 45) * kt) * np.exp(-kt * 18) * 0.20
            add_clip(mix, kick, int((b + 0.55) * beat * SR))
        # Brushed soft snare on 1, 3
        if b % 2 == 1:
            st_t = np.arange(int(0.14 * SR), dtype=np.float32) / SR
            sn = (np.random.randn(len(st_t)).astype(np.float32) * 0.5 + np.sin(2*np.pi*185*st_t)*0.3) * np.exp(-st_t * 24) * 0.12
            add_clip(mix, sn, int(b * beat * SR))
        # Swung soft shaker / hat
        for sub, v in [(0.0, 0.045), (0.56, 0.032)]:
            ht = np.arange(int(0.05 * SR), dtype=np.float32) / SR
            hat = np.random.randn(len(ht)).astype(np.float32) * np.exp(-ht * 65) * v
            add_clip(mix, hat, int((b + sub) * beat * SR))

    # Subtle cozy vinyl crackle
    crackle = (np.random.rand(N) > 0.9985).astype(np.float32) * np.random.uniform(-0.06, 0.06, N).astype(np.float32)
    mix = mix * 0.85 + crackle
    save_wav("bgm_cafe_lofi.wav", mix)


# ---------------- 2. BGM: OUTLET BOSSA NOVA JAZZ ----------------
def build_bgm_outlet_jazz():
    bpm = 112.0
    beat = 60.0 / bpm
    N = int(round(16.0 * beat * SR))
    mix = np.zeros(N, dtype=np.float32)

    # Classic Bossa rhythm pattern (syncopated comping: 0, 1.5, 3.0, 4.5, 6.5)
    prog = [
        (0.0, [60, 64, 67, 71]),   # Cmaj7
        (4.0, [57, 61, 64, 67]),   # A7
        (8.0, [50, 57, 60, 64]),   # Dm9
        (12.0, [55, 59, 62, 64]),  # G13
    ]
    bossa_hits = [(0.0, 1.2), (1.5, 1.2), (3.0, 0.8)]
    for bar_st, notes in prog:
        for h_off, h_dur in bossa_hits:
            for ni, m in enumerate(notes):
                st = int(((bar_st + h_off) * beat + ni * 0.015) * SR)
                add_clip(mix, rhodes_note(midi_to_hz(m), h_dur * beat, vel=0.10), st)

    # Bossa root-fifth bass (beats 0, 1.5, 2, 3.5)
    roots = [(0.0, 36, 43), (4.0, 45, 40), (8.0, 38, 45), (12.0, 43, 38)]
    for bar_st, r1, r2 in roots:
        for off, dur, note in [(0.0, 1.4, r1), (1.5, 0.45, r2), (2.0, 1.4, r2), (3.5, 0.45, r1)]:
            add_clip(mix, bass_note(midi_to_hz(note), dur * beat, vel=0.25), int((bar_st + off) * beat * SR))

    # Cheerful flute/vibraphone lounge melody
    vibes = [
        (0.5, 1.0, 76), (1.5, 1.0, 79), (2.5, 1.2, 74),
        (4.5, 1.0, 73), (5.5, 1.0, 76), (6.5, 1.2, 69),
        (8.5, 1.0, 72), (9.5, 1.0, 76), (10.5, 1.2, 74),
        (12.5, 0.8, 79), (13.5, 0.8, 76), (14.5, 1.2, 72),
    ]
    for st_b, ln_b, m in vibes:
        add_clip(mix, rhodes_note(midi_to_hz(m), ln_b * beat, vel=0.11), int(st_b * beat * SR))

    # Crisp Bossa shaker + rim click clave
    for b in range(32):  # 8th notes
        ht = np.arange(int(0.045 * SR), dtype=np.float32) / SR
        acc = 0.055 if b % 2 == 0 else 0.030
        add_clip(mix, np.random.randn(len(ht)).astype(np.float32) * np.exp(-ht * 70) * acc, int(b * 0.5 * beat * SR))
    for rim_b in [0.0, 1.5, 3.0, 5.0, 6.5, 8.0, 9.5, 11.0, 13.0, 14.5]:
        rt = np.arange(int(0.03 * SR), dtype=np.float32) / SR
        rim = np.sin(2 * np.pi * 1150 * rt) * np.exp(-rt * 110) * 0.14
        add_clip(mix, rim, int(rim_b * beat * SR))

    save_wav("bgm_outlet_jazz.wav", mix * 0.88)


# ---------------- 3. BGM: LAKE PARK HEALING AMBIENCE + HARP ----------------
def build_bgm_park_healing():
    dur = 14.0
    N = int(dur * SR)
    t = np.arange(N, dtype=np.float32) / SR

    # Gentle lapping lake water + soft breeze (smoothly modulated filtered noise, exact loop)
    noise = np.random.randn(N).astype(np.float32)
    water = lowpass_1pole(noise, 480.0)
    wave_env = 0.55 + 0.45 * np.sin(2 * np.pi * t / (dur / 3.0))
    mix = water * wave_env * 0.16

    # Dreamy pentatonic harp / celesta arpeggios (C - G - Am - F)
    arp_notes = [
        60, 64, 67, 72, 76, 72, 67, 64,
        55, 59, 62, 67, 71, 67, 62, 59,
        57, 60, 64, 69, 72, 69, 64, 60,
        53, 57, 60, 65, 69, 65, 60, 57,
    ]
    step = dur / len(arp_notes)
    for i, m in enumerate(arp_notes):
        nt = np.arange(int(1.6 * SR), dtype=np.float32) / SR
        f = midi_to_hz(m)
        pluck = (np.sin(2*np.pi*f*nt) + 0.3*np.sin(2*np.pi*f*2*nt)*np.exp(-nt*5) + 0.12*np.sin(2*np.pi*f*3*nt)*np.exp(-nt*9))
        env = (1.0 - np.exp(-nt * 180.0)) * np.exp(-nt * 2.2)
        add_clip(mix, pluck * env * 0.14, int(i * step * SR))

    # Cheerful sweet birdsong chirps in the park trees
    for chirp_t, base_f in [(1.8, 2400), (2.05, 2750), (6.4, 2200), (6.62, 2600), (6.85, 2950), (11.2, 2500), (11.45, 2300)]:
        ct = np.arange(int(0.13 * SR), dtype=np.float32) / SR
        freq_sweep = base_f + 650.0 * np.sin(ct * 38.0)
        phase = np.cumsum(freq_sweep) / SR
        bird = np.sin(2 * np.pi * phase) * np.sin(np.pi * ct / 0.13) * 0.08
        add_clip(mix, bird, int(chirp_t * SR))

    save_wav("bgm_park_healing.wav", mix * 0.90)


# ---------------- 4. BGM: ARCADE RETRO 16-BIT CHIPTUNE ----------------
def build_bgm_arcade_retro():
    bpm = 132.0
    beat = 60.0 / bpm
    N = int(round(16.0 * beat * SR))
    mix = np.zeros(N, dtype=np.float32)

    def pulse_wave(freq, d_sec, duty=0.25, vel=0.14):
        n = int(d_sec * SR)
        tt = np.arange(n, dtype=np.float32) / SR
        ph = (tt * freq) % 1.0
        w = np.where(ph < duty, 1.0, -1.0).astype(np.float32)
        w = lowpass_1pole(w, 3400.0)
        env = np.exp(-tt * 4.5)
        return w * env * vel

    # Catchy upbeat arcade lead melody
    lead = [
        (0.0, 0.5, 72), (0.5, 0.5, 76), (1.0, 0.5, 79), (1.5, 0.5, 84),
        (2.0, 0.75, 81), (3.0, 0.75, 79),
        (4.0, 0.5, 76), (4.5, 0.5, 79), (5.0, 0.5, 81), (5.5, 0.5, 76),
        (6.0, 1.5, 74),
        (8.0, 0.5, 72), (8.5, 0.5, 76), (9.0, 0.5, 79), (9.5, 0.5, 84),
        (10.0, 0.5, 86), (10.5, 0.5, 84), (11.0, 0.75, 79),
        (12.0, 0.5, 81), (12.5, 0.5, 79), (13.0, 0.5, 76), (13.5, 0.5, 74),
        (14.0, 1.6, 72),
    ]
    for st_b, ln_b, m in lead:
        add_clip(mix, pulse_wave(midi_to_hz(m), ln_b * beat, duty=0.25, vel=0.13), int(st_b * beat * SR))

    # Fast 16th-note chiptune arpeggio chords
    arp_bars = [
        (0, [60, 64, 67]), (4, [57, 60, 64]), (8, [53, 57, 60]), (12, [55, 59, 62]),
    ]
    for b0, triad in arp_bars:
        for i in range(16):
            m = triad[i % 3]
            add_clip(mix, pulse_wave(midi_to_hz(m), 0.24 * beat, duty=0.5, vel=0.07), int((b0 + i * 0.25) * beat * SR))

    # Triangle-wave bouncy arcade bass
    bass_roots = [(0, 48), (4, 45), (8, 41), (12, 43)]
    for b0, root in bass_roots:
        for i in range(8):
            m = root if i % 2 == 0 else root + 12
            add_clip(mix, bass_note(midi_to_hz(m), 0.45 * beat, vel=0.22), int((b0 + i * 0.5) * beat * SR))

    save_wav("bgm_arcade_retro.wav", mix * 0.85)


# ---------------- 5. REALISTIC FOLEY SFX (8 SOUNDS) ----------------
def build_all_sfx():
    # 1. Hot water pouring into ramen cup (rising resonant filtered stream + bubbles)
    t = np.arange(int(0.75 * SR), dtype=np.float32) / SR
    stream = lowpass_1pole(np.random.randn(len(t)).astype(np.float32), 1400.0)
    # Rising pitch hollow cup resonance
    f_res = 280.0 + 340.0 * (t / 0.75)
    res_tone = np.sin(2 * np.pi * np.cumsum(f_res) / SR) * 0.22
    env = np.sin(np.pi * (t / 0.75) ** 0.7)
    save_wav("sfx_water_pour.wav", (stream * 0.45 + res_tone) * env * 0.85)

    # 2. Rich simmering boil loop (2.4s seamless loop)
    N = int(2.4 * SR)
    boil = lowpass_1pole(np.random.randn(N).astype(np.float32), 900.0) * 0.14
    # Add 36 realistic water pop/bloop bubbles wrapped seamlessly
    for _ in range(36):
        st = np.random.randint(0, N)
        bt = np.arange(int(0.065 * SR), dtype=np.float32) / SR
        f0 = np.random.uniform(190, 520)
        f_b = f0 + 260.0 * (bt / 0.065)
        bloop = np.sin(2 * np.pi * np.cumsum(f_b) / SR) * np.exp(-bt * 38.0) * np.random.uniform(0.15, 0.35)
        add_clip(boil, bloop, st)
    save_wav("sfx_boil_loop.wav", boil * 0.90)

    # 3. Topping plop into soup
    t = np.arange(int(0.26 * SR), dtype=np.float32) / SR
    f_p = 180.0 + 420.0 * np.exp(-t * 18.0) * np.sin(t * 45.0)
    plop = np.sin(2 * np.pi * np.cumsum(np.abs(f_p) + 160) / SR) * np.exp(-t * 16.0) * 0.55
    splash = lowpass_1pole(np.random.randn(len(t)).astype(np.float32), 1800.0) * np.exp(-t * 22.0) * 0.35
    save_wav("sfx_topping_plop.wav", plop + splash)

    # 4. Appetizing ramen slurp ("Hooroorook~!")
    t = np.arange(int(0.55 * SR), dtype=np.float32) / SR
    sl_noise = lowpass_1pole(np.random.randn(len(t)).astype(np.float32), 1600.0)
    f_sl = 380.0 + 520.0 * (t / 0.55) ** 1.4 + 45.0 * np.sin(t * 55.0)
    whistle = np.sin(2 * np.pi * np.cumsum(f_sl) / SR) * 0.32
    env = np.sin(np.pi * (t / 0.55)) * (0.7 + 0.3 * np.sin(t * 36.0))
    save_wav("sfx_slurp.wav", (sl_noise * 0.42 + whistle) * env * 0.85)

    # 5. Warm jazzy completion fanfare (C5 - E5 - G5 - B5 - D6!)
    N = int(1.35 * SR)
    fan = np.zeros(N, dtype=np.float32)
    for st_s, m, v in [(0.0, 72, 0.28), (0.11, 76, 0.28), (0.22, 79, 0.30), (0.33, 83, 0.32), (0.46, 86, 0.38)]:
        clip = rhodes_note(midi_to_hz(m), 0.82, vel=v)
        idx_end = min(N, int(st_s * SR) + len(clip))
        fan[int(st_s * SR):idx_end] += clip[:idx_end - int(st_s * SR)]
    save_wav("sfx_complete_fanfare.wav", fan)

    # 6. Tactile cozy UI click
    t = np.arange(int(0.055 * SR), dtype=np.float32) / SR
    clk = (np.sin(2 * np.pi * 780 * t) + 0.5 * np.sin(2 * np.pi * 1420 * t)) * np.exp(-t * 85.0) * 0.45
    save_wav("sfx_ui_click.wav", clk)

    # 7. Soft sneaker footstep
    t = np.arange(int(0.085 * SR), dtype=np.float32) / SR
    thud = np.sin(2 * np.pi * (140 * np.exp(-t * 35) + 55) * t) * np.exp(-t * 42.0) * 0.42
    scuff = lowpass_1pole(np.random.randn(len(t)).astype(np.float32), 950.0) * np.exp(-t * 55.0) * 0.25
    save_wav("sfx_footstep.wav", thud + scuff)

    # 8. Classic shop entrance door bell chime (E6 -> C6)
    N = int(1.10 * SR)
    chime = np.zeros(N, dtype=np.float32)
    for st_s, m in [(0.0, 88), (0.24, 84)]:
        nt = np.arange(int(0.82 * SR), dtype=np.float32) / SR
        f = midi_to_hz(m)
        bell = (np.sin(2*np.pi*f*nt) + 0.35*np.sin(2*np.pi*f*2.0*nt)*np.exp(-nt*6) + 0.15*np.sin(2*np.pi*f*3.0*nt)*np.exp(-nt*12)) * np.exp(-nt * 3.8) * 0.30
        i0 = int(st_s * SR)
        i1 = min(N, i0 + len(bell))
        chime[i0:i1] += bell[:i1 - i0]
    save_wav("sfx_door_chime.wav", chime)


def write_qoa_import_files():
    """Pre-write Godot 4.7 .wav.import files with QOA compression (compress/mode=2) & loop settings!"""
    loops = {"bgm_cafe_lofi.wav", "bgm_outlet_jazz.wav", "bgm_park_healing.wav", "bgm_arcade_retro.wav", "sfx_boil_loop.wav"}
    for fn in sorted(os.listdir(OUT_DIR)):
        if not fn.endswith(".wav"):
            continue
        imp_path = os.path.join(OUT_DIR, fn + ".import")
        loop_mode = 1 if fn in loops else 0
        content = f"""[remap]

importer="wav"
type="AudioStreamWAV"

[deps]

source_file="res://assets/audio/{fn}"

[params]

force/8_bit=false
force/mono=true
force/max_rate=true
force/max_rate_hz=22050
edit/trim=false
edit/normalize=false
edit/loop_mode={loop_mode}
edit/loop_begin=0
edit/loop_end=-1
compress/mode=2
"""
        with open(imp_path, "w", encoding="utf-8") as f:
            f.write(content)


def main():
    build_bgm_cafe_lofi()
    build_bgm_outlet_jazz()
    build_bgm_park_healing()
    build_bgm_arcade_retro()
    build_all_sfx()
    write_qoa_import_files()


if __name__ == "__main__":
    main()
