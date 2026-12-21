"""翻页音效第二步：从 prep.py 切好的翻页里做出四种音色和跨章连翻声，转 AAC 放进应用。

python3 build.py <cand_dir> <out_dir> [<rawfile_sounds_dir>]
例：python3 build.py cand out ../../entry/src/main/resources/rawfile/sounds/page_turn

- 每种音色 3 下不同的真实翻页（{style}_1..3），最响的那一下落在开头后 0.2–0.34 秒，对上翻页动画末尾。
- 跨章声（{style}_chapter_1..2）：多段翻页瞬间按逐渐变慢的间隔叠成“哗啦”，最后落一页。
- 全部 13 kHz 低通（原录音带 15–22 kHz 啸叫），前瞻限幅削掉孤立的“咔”，按最响 150 ms 的 RMS 对齐响度。
- 给了第三个参数时用 libfdk_aac（没有就用 ffmpeg 自带 aac）转成 m4a 写进那个目录。
名单和处理参数见 STYLES；应用里的文件名、音色顺序见 entry/src/main/ets/utils/ReaderPageTurnSound.ets。
"""
import sys, os, json, wave
import numpy as np
from scipy.signal import butter, sosfilt, resample_poly

SR = 44100


def load(p):
    with wave.open(p) as w:
        return np.frombuffer(w.readframes(w.getnframes()), dtype='<i2').astype(float) / 32768


def save(p, y):
    pcm = (np.clip(y, -1, 1) * 32767).astype('<i2')
    with wave.open(p, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def env(y, ms=10):
    w = int(ms / 1000 * SR)
    sq = np.convolve(y * y, np.ones(w) / w, mode='same')
    return 10 * np.log10(sq + 1e-12)


def main_peak(y):
    e = env(y, 30)
    return int(np.argmax(e))


def hp(y, f, order=4):
    return sosfilt(butter(order, f / (SR / 2), 'high', output='sos'), y)


def lp(y, f, order=2):
    return sosfilt(butter(order, f / (SR / 2), 'low', output='sos'), y)


def shelf(y, f, gain_db, kind='low'):
    """RBJ shelving biquad."""
    A = 10 ** (gain_db / 40)
    w0 = 2 * np.pi * f / SR
    alpha = np.sin(w0) / 2 * np.sqrt(2)
    c = np.cos(w0)
    s = 1 if kind == 'low' else -1
    b0 = A * ((A + 1) - s * (A - 1) * c + 2 * np.sqrt(A) * alpha)
    b1 = s * 2 * A * ((A - 1) - s * (A + 1) * c)
    b2 = A * ((A + 1) - s * (A - 1) * c - 2 * np.sqrt(A) * alpha)
    a0 = (A + 1) + s * (A - 1) * c + 2 * np.sqrt(A) * alpha
    a1 = -s * 2 * ((A - 1) + s * (A + 1) * c)
    a2 = (A + 1) + s * (A - 1) * c - 2 * np.sqrt(A) * alpha
    sos = np.array([[b0 / a0, b1 / a0, b2 / a0, 1, a1 / a0, a2 / a0]])
    return sosfilt(sos, y)


def fade(y, fin, fout):
    fi = max(1, int(fin * SR))
    fo = max(1, min(len(y) // 2, int(fout * SR)))
    y = y.copy()
    y[:fi] *= np.sin(np.linspace(0, np.pi / 2, fi)) ** 2
    y[-fo:] *= np.cos(np.linspace(0, np.pi / 2, fo)) ** 2
    return y


def limit(y, thr, look=0.0015, release=0.04):
    """Look-ahead peak limiter: tames a lone click (a page edge tapping the mic) without touching the rest."""
    from scipy.ndimage import maximum_filter1d
    L = max(1, int(look * SR))
    pk = maximum_filter1d(np.abs(y), size=2 * L + 1)
    need = np.minimum(1.0, thr / (pk + 1e-12))
    g = np.empty_like(need)
    a = np.exp(-1 / (release * SR))
    cur = 1.0
    for i in range(len(need)):
        cur = need[i] if need[i] < cur else a * cur + (1 - a) * need[i]
        g[i] = cur
    # smooth the attack edge so gain changes are not clicks themselves
    k = np.hanning(2 * L + 1)
    g = np.minimum(g, np.convolve(g, k / k.sum(), mode='same'))
    return y * g


def level(y, rms_db, peak_db=-1.0, max_limit_db=9.0):
    win = int(0.15 * SR)
    r = np.sqrt(np.convolve(y * y, np.ones(win) / win, mode='same').max())
    g = 10 ** (rms_db / 20) / (r + 1e-12)
    thr = 10 ** (peak_db / 20)
    over = 20 * np.log10(np.abs(y).max() * g / thr + 1e-12)
    if over > max_limit_db:  # only shave a few dB off spikes; past that, turn the whole clip down instead
        g *= 10 ** (-(over - max_limit_db) / 20)
    y = y * g
    if np.abs(y).max() > thr:
        y = limit(y, thr * 0.98)
    return y


def cut(y, pre, post, tail_db=42):
    """Keep `pre` seconds before the main peak and up to `post` after it, ending where it has decayed."""
    p = main_peak(y)
    a = max(0, p - int(pre * SR))
    e = env(y, 10)
    stop = e[p] - tail_db
    b = min(len(y), p + int(post * SR))
    k = p + int(0.04 * SR)
    while k < b and e[k] > stop:
        k += 1
    b = min(b, k + int(0.03 * SR))
    fin = 0.004 if p - a < int(pre * SR) - 10 else 0.03  # soft start only when we cut into the rustle
    return y[a:b], fin


def rate(y, r):
    """Play r times as fast (r < 1: slower and lower, like a bigger, heavier page)."""
    if r == 1:
        return y
    up, down = 100, int(round(100 * r))
    return resample_poly(y, up, down)


STYLES = {
    # name: (takes, pre, post, chain)
    'paper': (['s07', 's10', 's04'], 0.24, 0.40, dict(hp=120, rms=-20)),
    'slow': (['v7_05', 'v7_11', 'v7_02'], 0.34, 0.42, dict(hp=150, rms=-21)),
    'thick': (['v7_09', 'v7_10', 'v7_07'], 0.26, 0.38, dict(hp=115, rate=0.87, low=(220, 3.0), high=(7000, -3.0), rms=-20)),
    'soft': (['s05', 's08', 's06'], 0.20, 0.34, dict(hp=160, lp=4800, high=(3000, -2.0), rms=-24, fin=0.04)),
}


def make(y, pre, post, ch):
    y = hp(y, ch.get('hp', 120))
    y = lp(y, 13000, 4)  # the takes carry a faint 15-22 kHz whine
    y, fin = cut(y, pre, post)
    if 'rate' in ch:
        y = rate(y, ch['rate'])
    if 'low' in ch:
        y = shelf(y, ch['low'][0], ch['low'][1], 'low')
    if 'high' in ch:
        y = shelf(y, ch['high'][0], ch['high'][1], 'high')
    if 'lp' in ch:
        y = lp(y, ch['lp'])
    y = fade(y, max(fin, ch.get('fin', 0)), 0.06)
    return level(y, ch['rms'])


def grains(takes, cand, n_take=4):
    """Short flicks around each take's crisp moments, for building a riffle."""
    out = []
    for t in takes:
        y = lp(hp(load(os.path.join(cand, t + '.wav')), 200), 13000, 4)
        e = env(y, 5)
        # local maxima well above the take's median, at least 60 ms apart
        thr = np.median(e) + 12
        idx = []
        for i in np.argsort(e)[::-1]:
            if e[i] < thr:
                break
            if all(abs(i - j) > int(0.06 * SR) for j in idx):
                idx.append(i)
            if len(idx) >= n_take:
                break
        for i in idx:
            a = max(0, i - int(0.025 * SR))
            b = min(len(y), i + int(0.07 * SR))
            g = y[a:b] * np.hanning(b - a) ** 0.6
            out.append(g / (np.abs(g).max() + 1e-9))
    return out


def riffle(rng, gr, land, count, start_gap, end_gap, base_db=-9, ch=None):
    """Pages slipping off the thumb one after another, then the new chapter's page settles."""
    gaps = np.linspace(start_gap, end_gap, count)
    t = 0.02
    total = int((t + gaps.sum() + 0.05) * SR) + len(land)
    y = np.zeros(total)
    order = rng.permutation(len(gr))
    for k in range(count):
        g = gr[order[k % len(gr)]]
        amp = 10 ** ((base_db + 7 * np.sin(np.pi * (k + 0.6) / count)) / 20) * rng.uniform(0.8, 1.1)
        i = int((t + rng.uniform(-0.004, 0.004)) * SR)
        y[i:i + len(g)] += g * amp
        t += gaps[k] * rng.uniform(0.9, 1.1)
    i = int((t - 0.02) * SR)  # the page lands while the last flicks are still sounding
    y[i:i + len(land)] += land[:len(y) - i]
    end = i + len(land)
    y = y[:end]
    y = lp(y, ch['lp'] if ch and 'lp' in ch else 13000, 4)
    if ch and 'rate' in ch:
        y = rate(y, ch['rate'])
        y = shelf(y, 220, 2.5, 'low')
    y = fade(y, 0.004, 0.08)
    return level(y, -20 if not ch or 'lp' not in ch else -23)


def main(cand, out):
    os.makedirs(out, exist_ok=True)
    meta = {}
    for name, (takes, pre, post, ch) in STYLES.items():
        for k, t in enumerate(takes):
            y = make(load(os.path.join(cand, t + '.wav')), pre, post, ch)
            save(os.path.join(out, f'{name}_{k + 1}.wav'), y)
            meta[f'{name}_{k + 1}'] = {'from': t, 'dur': round(len(y) / SR, 3)}
    # chapter riffles: flicks from the crisp takes, landing on one of the style's own page sounds
    crisp = ['s01', 's03', 's09', 's02', 'v7_08', 'v7_12', 'v7_03']
    gr = grains(crisp, cand, 3)
    for si, name in enumerate(STYLES):
        ch = STYLES[name][3]
        for k in range(2):
            rng = np.random.default_rng(1220 + si * 10 + k)
            land = load(os.path.join(out, f'{name}_{(k + 1) % 3 + 1}.wav'))
            land = land[int(0.06 * SR):] if name != 'soft' else land
            land = fade(land, 0.025, 0.06) * 0.8
            count = 7 + k * 2 if name != 'soft' else 5 + k
            g = 0.034 if name != 'slow' else 0.045
            y = riffle(rng, gr, land, count, g, g * 1.7, ch={'lp': 4800} if name == 'soft' else (
                {'rate': 0.9} if name == 'thick' else None))
            save(os.path.join(out, f'{name}_chapter_{k + 1}.wav'), y)
            meta[f'{name}_chapter_{k + 1}'] = {'from': 'riffle', 'dur': round(len(y) / SR, 3)}
    for k, v in meta.items():
        print(k, v)
    json.dump(meta, open(os.path.join(out, 'build.json'), 'w'), indent=1)
    return list(meta)


def encode(out, names, dest):
    """单声道 44.1 kHz AAC（m4a），每段 6–13 KB。"""
    import subprocess
    os.makedirs(dest, exist_ok=True)
    have_fdk = b'libfdk_aac' in subprocess.run(['ffmpeg', '-hide_banner', '-encoders'],
                                                capture_output=True).stdout
    codec = ['-c:a', 'libfdk_aac', '-b:a', '96k'] if have_fdk else ['-c:a', 'aac', '-b:a', '96k']
    for name in names:
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', os.path.join(out, name + '.wav'), '-ac', '1',
                        '-ar', str(SR), *codec, '-map_metadata', '-1', '-fflags', '+bitexact',
                        '-movflags', '+faststart', os.path.join(dest, name + '.m4a')], check=True)


if __name__ == '__main__':
    built = main(sys.argv[1], sys.argv[2])
    if len(sys.argv) > 3:
        encode(sys.argv[2], built, sys.argv[3])
