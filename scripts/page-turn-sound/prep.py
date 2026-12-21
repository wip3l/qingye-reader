"""翻页音效第一步：把两套 CC0 翻书录音清理、切成单下翻页。

素材（CC0，公有领域）：
- Voltiment555 "book flip sounds"：https://opengameart.org/content/book-flip-sounds
  解压 BookFlip_SFX.zip；BookFlip7.wav 是 21 秒完整录音，其余单段从它切出、底噪更高。
- StarNinjas "10 book page flips"：https://opengameart.org/content/10-book-page-flips
  解压 book_flips_-_starninjas.zip，得到 book_flip.1.ogg … book_flip.10.ogg。

python3 prep.py <voltiment_dir> <starninjas_dir> <cand_dir>
需要 ffmpeg、numpy、scipy。输出 cand_dir/v7_01..、v01..、s01.. 等单下翻页 wav 和 meta.json。

1. ffmpeg 清理：低切去手碰声，单段录音做轻度 FFT 降噪，StarNinjas 修削顶
2. 从长录音里按能量切出每一下翻页
3. 留一点起音前的空白和自然尾音，淡入淡出，统一响度
"""
import sys, os, json, subprocess
import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100


def ff_load(path, af):
    cmd = ['ffmpeg', '-v', 'error', '-i', path, '-ac', '1', '-ar', str(SR)]
    if af:
        cmd += ['-af', af]
    cmd += ['-f', 'f32le', '-']
    raw = subprocess.run(cmd, capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype='<f4').astype(float)


def env_db(x, ms=5):
    w = int(ms / 1000 * SR)
    n = len(x) // w
    return 20 * np.log10(np.sqrt((x[:n * w].reshape(n, w) ** 2).mean(1)) + 1e-9), w


def segments(x, rel=18, gap_ms=120, min_ms=80):
    db, w = env_db(x)
    floor = np.percentile(db, 8)
    on = db > floor + rel
    segs, i, n = [], 0, len(db)
    while i < n:
        if on[i]:
            j = i
            while j < n and on[j]:
                j += 1
            segs.append([i, j])
            i = j
        else:
            i += 1
    g = int(gap_ms / 5)
    merged = []
    for a, b in segs:
        if merged and a - merged[-1][1] < g:
            merged[-1][1] = b
        else:
            merged.append([a, b])
    return [(a * w / SR, b * w / SR) for a, b in merged if (b - a) * 5 >= min_ms], floor


def trim(x, a, b, floor, pre=0.025, tail_db=40, max_tail=0.25):
    """Cut [a, b] from x with a pre-roll and a tail that runs until the sound falls tail_db under its peak."""
    i0 = max(0, int((a - pre) * SR))
    i1 = min(len(x), int((b + max_tail) * SR))
    y = x[i0:i1].copy()
    db, w = env_db(y)
    pk = db.max()
    stop = max(pk - tail_db, floor + 3)
    last = len(db) - 1
    core_end = int((b - (i0 / SR)) * SR / w)
    k = min(last, core_end)
    while k < last and db[k] > stop:
        k += 1
    y = y[:min(len(y), (k + 2) * w)]
    fi = int(0.006 * SR)
    fo = min(len(y) // 3, int(0.07 * SR))
    y[:fi] *= np.sin(np.linspace(0, np.pi / 2, fi)) ** 2
    y[-fo:] *= np.cos(np.linspace(0, np.pi / 2, fo)) ** 2
    return y


def level(y, rms_db=-20.0, peak_db=-1.0):
    win = int(0.15 * SR)
    r = np.sqrt(np.convolve(y * y, np.ones(win) / win, mode='same').max())
    g_rms = 10 ** (rms_db / 20) / (r + 1e-12)
    g_pk = 10 ** (peak_db / 20) / (np.abs(y).max() + 1e-12)
    return y * min(g_rms, g_pk)


def features(y):
    db, w = env_db(y)
    pk = db.max()
    peak_at = np.argmax(db) * w / SR
    # onsets: rises of 9 dB within 20 ms
    ons = 0
    last = -99
    for i in range(4, len(db)):
        if db[i] - db[i - 4] > 9 and db[i] > pk - 20 and i - last > 12:
            ons += 1
            last = i
    lo = sosfilt(butter(4, 300 / (SR / 2), 'low', output='sos'), y)
    hi = sosfilt(butter(4, 3000 / (SR / 2), 'high', output='sos'), y)
    S = np.abs(np.fft.rfft(y * np.hanning(len(y))))
    f = np.fft.rfftfreq(len(y), 1 / SR)
    cen = float((S * f).sum() / (S.sum() + 1e-12))
    return {
        'dur': round(len(y) / SR, 3), 'peak_at': round(peak_at, 3), 'onsets': ons,
        'low': round(10 * np.log10(np.mean(lo ** 2) / np.mean(y ** 2)), 1),
        'high': round(10 * np.log10(np.mean(hi ** 2) / np.mean(y ** 2)), 1),
        'centroid': round(cen),
    }


def write_wav(path, y):
    import wave
    pcm = (np.clip(y, -1, 1) * 32767).astype('<i2')
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def main(vdir, sdir, out):
    os.makedirs(out, exist_ok=True)
    cands = {}
    # the long take: good signal-to-noise, many single flips
    x = ff_load(os.path.join(vdir, 'BookFlip7.wav'), 'highpass=f=90:poles=2')
    segs, floor = segments(x, rel=25)
    for k, (a, b) in enumerate(segs):
        cands[f'v7_{k + 1:02d}'] = (x, a, b, floor)
    # single takes: noisier, denoise against their own floor
    for i in [1, 2, 3, 4, 5, 6, 8, 9, 10, 11, 12, 13]:
        p = os.path.join(vdir, f'BookFlip{i}.wav')
        x0 = ff_load(p, 'highpass=f=90:poles=2')
        db, _ = env_db(x0)
        nf = max(-80, min(-20, int(np.percentile(db, 8)) + 2))
        x = ff_load(p, f'highpass=f=90:poles=2,afftdn=nr=14:nf={nf}:tn=1')
        segs, floor = segments(x, rel=15, gap_ms=260)
        a = min(s[0] for s in segs)
        b = max(s[1] for s in segs)
        cands[f'v{i:02d}'] = (x, a, b, floor)
    for i in range(1, 11):
        p = os.path.join(sdir, f'book_flip.{i}.ogg')
        x = ff_load(p, 'adeclip,highpass=f=90:poles=2')
        segs, floor = segments(x, rel=18, gap_ms=260)
        a = min(s[0] for s in segs)
        b = max(s[1] for s in segs)
        cands[f's{i:02d}'] = (x, a, b, floor)
    meta = {}
    for name, (x, a, b, floor) in cands.items():
        y = level(trim(x, a, b, floor))
        write_wav(os.path.join(out, name + '.wav'), y)
        meta[name] = features(y)
        print(name, meta[name])
    json.dump(meta, open(os.path.join(out, 'meta.json'), 'w'), indent=1)


if __name__ == '__main__':
    main(*sys.argv[1:4])
