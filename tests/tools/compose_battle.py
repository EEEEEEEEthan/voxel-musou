"""《鸣镝》原创总谱与合成器。仓库根执行 python3 tests/tools/compose_battle.py（NumPy、FFmpeg）。"""
import subprocess
from functools import lru_cache
from pathlib import Path

import numpy as np


RATE = 44100
TICK = RATE // 10  # 150 BPM，十六分音符；所有声部按整数采样对齐。
TAU = np.pi * 2
RNG = np.random.default_rng(237)
OUT = Path(__file__).resolve().parents[2] / "music"

# D 羽，简谱 6 为 D4，用字母代替高音点。短横延音，点休止。
PITCH = dict(zip("vwx67abcdefg", (53, 55, 57, 62, 64, 65, 67, 69, 70, 72, 74, 76)))
THEME = [
    # 角声破阵：跨五度的切分起句，句尾回落，第二遍抬高回答。
    "6--6 c--- b-a- 6-6a", "b--c e-b- c--- --.x",
    "6--a b-6- a--- 6-x-", "w--x 6--- x--- ..xx",
    "6--6 c--- e-c- b-a-", "b--c e--- f--- e-c-",
    "e--c b-a- b--a 6-w-", "x--- ---- ..wx a-b-",
    # 追风：换大调侧，与前八小节错开起拍。
    ".c-f --e- c--- a-b-", "c--- --ae --c- b---",
    ".b-e --c- b-a- 6-a-", "b--- 6--- ---- .6ab",
    "c--f --g- f-e- c---", "e--- b--- c-b- a-6-",
    "w--6 b-a- 6--a b-e-", "c--- ---- c... .cba",
    # 隔阵：低音胡琴半拍呼吸，随后接密集鼓花。
    "6--- ---- ---x 6-a-", "b--- --a- 6--- w---",
    "x--- ---- ---6 a-b-", "c--- ---- b-a- 6-x-",
    "w--x 6--- ..6a b---", "a--b c--- ..ce f---",
    "e--c b-a- b--c e-b-", "c--- c-c- c... x6ab",
    # 并辔：主句再现，笛与唢呐隔八度齐奏，留一拍鼓引回首句。
    "6--6 c--- b-a- 6-6a", "b--c e-b- c--- .cef",
    "f--e c-a- b--a 6-x-", "w--x 6--- x--- .xab",
    "c--f --e- c--f --g-", "f--- ---- e--c b-a-",
    "b--c e-f- e--c b-a-", "6--- ---- 6... ....",
]
CHORDS = {
    "D": (38, 45, 50, 53, 57), "B": (34, 41, 46, 50, 53),
    "C": (36, 43, 48, 52, 55), "G": (31, 38, 43, 46, 50),
    "F": (41, 48, 53, 57, 60), "A": (33, 40, 45, 49, 52),
    "M": (38, 45, 50, 54, 57),
}
HARMONY = "DCBG" "DBCA" "FBCD" "BCGA" "BGFD" "GBCA" "DCBG" "FBCD"


def clock(seconds):
    return np.arange(round(seconds * RATE), dtype=np.float32) / RATE


def noise(t, low, high):
    # 频域塑形：鼓腔、弓毛、风口、金属片分别使用不同频带。
    freq = np.fft.rfftfreq(len(t), 1 / RATE)
    spectrum = np.fft.rfft(RNG.normal(size=len(t)))
    spectrum *= np.minimum(1, freq / low) ** 2 / (1 + (freq / high) ** 4)
    y = np.fft.irfft(spectrum, len(t))
    return y / y.std()


def unit(y):
    return y / np.max(np.abs(y))


@lru_cache(None)
def drum(kind, variant):
    t = clock({"gong": 3, "crash": 2, "sand": .14, "snare": .36}.get(kind, 1.2))
    if kind in ("crash", "sand"):
        y = noise(t, 7200, 12500) * np.exp(-t * (4 if kind == "crash" else 36))
        y += .33 * noise(t, 2600, 4700) * np.exp(-t * 11)
    elif kind == "gong":
        phase = 137 * TAU * t + 7 * np.exp(-6*t)
        y = sum(np.sin(phase * r + .1 * variant) * np.exp(-t*(1 + .35*r)) / r**.55
                for r in (1, 1.43, 1.52, 2.17, 2.73, 3.22, 4.39, 5.16, 7.89, 9.72, 13.2))
        y += noise(t, 2600, 6000) * np.exp(-t * 7)
    else:
        # 击皮后张力回落；鼓心和鼓边有不同的振型衰减。
        f = {"big": 61, "mid": 105, "high": 157, "snare": 207}[kind] * (1 + variant*.017)
        phase = TAU*f*t - 7*np.exp(-t*44) - 2*np.exp(-t*140)
        y = sum(np.sin(phase*r + variant*r) * np.exp(-t*f*.086*r)/r
                for r in (1, 1.59, 2.14, 2.3, 2.92, 3.61))
        y += .7 * noise(t, 840, 3200) * np.exp(-t*74)
        if kind == "snare":
            y += 1.15 * noise(t, 3600, 7500) * np.exp(-t*17)
        y = np.tanh(y)
    return unit(y * np.minimum(1, t*1200) * np.minimum(1, (t[-1]-t)*25))


# 吹管和弦乐：泛音包络、共振峰、起音、滑入、揉弦深度。
VOICES = {
    "horn":   ([1, .81, .62, .39, .31, .25, .19, .14, .08], 850, .052,  .64, .002),
    "bow":    ([1, .60, .54, .38, .24, .21, .13, .14, .1, .09, .08, .08], 1650, .069, .24, .006),
    "reed":   ([1, .71, .72, .36, .4, .21, .2, .1, .09], 1840, .028, 2.2, .008),
    "flute":  ([1, .47, .19, .075, .04, .02], 1210, .027, 1.7, .009),
    "pipa":   ([1, .78, .49, .2, .29, .23, .18, .11, .1, .08, .07], 1310, .003, -.28, .001),
    "bass":   ([1, .65, .39, .21, .16, .1, .08, .03], 255, .009, -.44, .001),
    "chug":   ([1, .65, .59, .45, .41, .32, .24, .18, .16, .14, .12, .1], 670, .006, -.4, .001),
}


@lru_cache(512)
def tone(kind, midi, beats, side):
    partials, peak, attack, scoop, shake = VOICES[kind]
    duration = beats * TICK / RATE
    t = clock(duration + .18)
    f = 440 * 2**((midi - 69 + side*.054)/12)
    vibrato = np.sin((5.45 + .39*side)*TAU*t + side) * (1 - np.exp(-7*t))
    phase = TAU*f*t + f*(scoop/270 * np.exp(-39*t) + shake/5.45 * vibrato)
    y = np.zeros_like(t)
    for n, amp in enumerate(partials, 1):
        amp *= 1 + .76 * np.exp(-((f*n - peak)/(.46*peak))**2)
        if kind == "pipa":
            y += amp*np.sin(phase*n*(1 + .00021*n*n))*np.exp(-t*(3.6 + .96*n))
        else:
            brightness = 1 - .58*np.exp(-t*22) if n > 2 else 1
            y += amp*np.sin(phase*n + side*n*.73)*brightness
    if kind == "chug":
        y = np.tanh(y*1.5) * np.exp(-5*t)
    if kind in ("flute", "bow", "reed", "pipa"):
        hiss = .065 if kind == "flute" else .039
        y += (hiss + .27*np.exp(-t*85)) * noise(t, 2600, 5200)
    envelope = np.minimum(1, t/min(attack, duration*.33))
    envelope *= np.exp(-np.maximum(t-duration, 0)*28) * np.minimum(1, (t[-1]-t)*30)
    envelope *= .86 + .14*np.cos(4*t + side)
    return unit(y*envelope)


class Part:
    def __init__(self, bars, loop=True):
        self.pcm = np.zeros((bars*16*TICK, 2))
        self.loop = loop

    def place(self, tick, y, gain, pan):
        # 仅在小范围内错开乐手的起音，鼓点仍锚定网格。
        i = round(tick*TICK + RNG.uniform(0, .009)*RATE) % len(self.pcm)
        signal = y[:, None] * gain * np.sqrt([1-pan, 1+pan]) * RNG.uniform(.92, 1)
        n = min(len(y), len(self.pcm)-i)
        self.pcm[i:i+n] += signal[:n]
        if self.loop and n < len(y):
            self.pcm[:len(y)-n] += signal[n:]

    def hit(self, tick, kind, gain, pan=0):
        self.place(tick, drum(kind, RNG.integers(3)), gain, pan)

    def play(self, tick, kind, note, length, gain, pan=0):
        if kind in ("horn", "bow"):
            for side in (-1, 0, 1):
                self.place(tick, tone(kind, note, length, side), gain*.52, pan + side*.33)
        else:
            self.place(tick, tone(kind, note, length, 0), gain, pan)

    def chord(self, tick, root, length, gain):
        for i, note in enumerate(CHORDS[root][1:]):
            self.play(tick, "bow", note + 12, length, gain, (-1)**i*.27)

    def line(self, tick, bar, kind, gain, shift=0, speed=1, pan=0):
        phrase = bar.replace(" ", "")
        for i, char in enumerate(phrase):
            if char in PITCH:
                end = i+1
                while end < len(phrase) and phrase[end] == "-":
                    end += 1
                accent = 1.15 if i%8 == 0 else .8 if end-i == 1 else 1
                self.play(tick+i*speed, kind, PITCH[char]+shift, (end-i)*speed-.18, gain*accent, pan)

    def save(self, name, rms):
        # 立体声早期反射和扩散尾响；循环曲轨用环形卷积，过界余韵留在下一轮开头。
        t = clock(1.8)
        for channel in range(2):
            impulse = noise(t, 440, 3800) * np.exp(-4.3*t) * np.minimum(1, t*17)
            impulse *= .27 / np.linalg.norm(impulse)
            impulse[int(RATE*(.047 + .017*channel))] += .19
            impulse[int(RATE*(.138 - .027*channel))] += .13
            dry = self.pcm[:, channel]
            size = len(dry) + (0 if self.loop else len(t))
            dry += np.fft.irfft(np.fft.rfft(dry, size)*np.fft.rfft(impulse, size), size)[:len(dry)]
        if self.loop:
            # 为有损编码器在拼接点留约两毫秒的安全窗。
            ramp = np.linspace(0, 1, 96)[:, None]
            self.pcm[:96] *= ramp
            self.pcm[-96:] *= ramp[::-1]
        else:
            self.pcm[-RATE:] *= np.linspace(1, 0, RATE)[:, None]
        # 各层独立留余量，叠满三层再做解码峰值验证。
        self.pcm *= rms / np.sqrt(np.mean(self.pcm**2))
        self.pcm = .39*np.tanh(self.pcm/.39)
        print(name, "峰值", round(abs(self.pcm).max(), 3), "均方根", round(self.pcm.std(), 3), flush=True)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE),
                        "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "6",
                        "-fflags", "+bitexact", "-flags:a", "+bitexact", str(OUT/(name+".ogg"))],
                       input=self.pcm.astype("<f4").tobytes(), check=True)


def battle():
    assert len(THEME) == len(HARMONY) and all(len(bar.replace(" ", "")) == 16 for bar in THEME)
    march, clash, duel = (Part(len(THEME)) for _ in range(3))
    for bar, (root, tune) in enumerate(zip(HARMONY, THEME)):
        t = bar*16
        bass, fifth, octave, third, top = CHORDS[root]
        bridge = 16 <= bar < 20
        # 行军：大鼓和低弦答句，引子以铜管衬唢呐，中段转笛、胡琴，终段齐奏。
        march.chord(t, root, 15.6, .18 if bridge else .135)
        march.line(t, tune, "flute" if 8 <= bar < 16 else "bow" if bridge else "reed", .44)
        march.line(t, tune, "horn", .16 if bridge else .285, -12, pan=-.13)
        if bar >= 24:
            march.line(t, tune, "flute", .19, 12, pan=.22)
        if bar % 8 == 0:
            march.hit(t, "gong", .51, -.23)
        for i in ([0, 8] if bridge else [0, 3, 6, 10, 12]):
            march.play(t+i, "bass", fifth if i == 10 else bass, 3.8 if bridge else 1.9, .44)
            march.hit(t+i, "big" if i in (0, 6, 12) else "mid", .88 if i == 0 else .53)
        if not bridge:
            for i, note in enumerate((octave, top, third+12, top, octave+12, top, third+12, top)):
                march.play(t+2*i, "pipa", note+12, 2.8, .32 if i%3 == 0 else .21, -.34)
            for i in (2, 6, 10, 14):
                march.hit(t+i, "sand", .17 if i%8 == 2 else .26, .36)
            if bar%4 == 0:
                march.hit(t, "crash", .4, .25)
        # 交锋：左右鼓阵错拍，闷音低弦加重切分，军鼓在四小节末过门。
        for i in (0, 2, 3, 6, 8, 9, 12, 14):
            clash.play(t+i, "chug", bass, 1.42 if i%2 == 0 else .69, .22, -.44)
            clash.play(t+i, "chug", fifth, 1.2, .17, .49)
        for i in (3, 6, 12):
            clash.play(t+i, "horn", top, 1.63, .24, .36)
        pattern = ("D..mS.hhD.m.S.hm", "D.hhS.m.D..mS.h.", "D.m.S..hDhm.S.m.", "D..mS.hmD.m.Sshm")[bar%4]
        for i, tag in enumerate(pattern):
            if tag == ".":
                continue
            kind, gain, pan = {"D": ("big", .73, 0), "m": ("mid", .51, -.39), "h": ("high", .49, .43),
                               "S": ("snare", .78, .06), "s": ("snare", .39, -.13)}[tag]
            clash.hit(t+i, kind, gain, pan)
            if tag == "S":
                clash.hit(t+i-.29, "high", .34, -.46)
        for i in range(0, 16, 2):
            clash.hit(t+i, "sand", .29 if i%4 else .16, .58)
        if bar%4 == 0:
            clash.hit(t, "crash", .75, .37)
        if bar%8 == 7:
            for i in range(8):
                clash.hit(t+12+i/2, "snare", .13+i*.07, .07*i-.34)
        # 挑将：以拨弦轮指和高八度应答原旋律，号角短齐奏压强拍。
        duel.line(t, tune, "reed" if bridge else "bow", .32, 12, pan=.13)
        for i in (0, 6, 12):
            for note in (octave, top):
                duel.play(t+i, "horn", note+12, 2.25, .245, -.28)
            duel.hit(t+i, "mid", .58, -.18)
        for i, note in enumerate((octave, third, top, octave+12, top, third, octave, top,
                                  octave+12, third+12, octave+12, top, third, octave, third, top)):
            duel.play(t+i, "pipa", note+12, 1.7, .4 if i%3 == 0 else .26, .47 if i%2 else -.45)
        duel.hit(t+8, "crash", .36, -.36)
        if bar%4 == 3:
            swell = drum("crash", 1)[:8*TICK][::-1]
            duel.place(t+8, swell, .54, .31)
    # 隔阵收束，并辔前逐渐推至最强，回到首句时恢复原强度。
    dynamics = np.interp(np.arange(len(march.pcm))/(16*TICK), [0, 15, 16, 19, 24, 31, 32],
                         [1, 1, .79, .79, 1.1, 1.1, 1])
    for part in (march, clash, duel):
        part.pcm *= dynamics[:, None]
    march.save("march", .086)
    clash.save("clash", .061)
    duel.save("duel", .061)


def camp_and_codas():
    camp = Part(16)
    for i, root in enumerate(HARMONY[:8]):
        t = i*32
        camp.chord(t, root, 31, .135)
        camp.line(t, THEME[i], "flute" if i < 4 else "bow", .31, speed=2)
        for n, step in enumerate((1, 2, 4, 3, 2, 4, 3, 4)):
            camp.play(t+n*4, "pipa", CHORDS[root][step]+12, 6, .34, -.37)
        camp.hit(t, "big", .25)
    camp.save("camp", .048)
    for victory in (True, False):
        coda = Part(5, loop=False)
        tune = "6--x 6-c- f--- ---- e--c e--- f--- ----" if victory else "c--- ---- a--b a--- 6--- x--- 6--- ----"
        coda.line(0, tune, "horn" if victory else "bow", .36, speed=1.5)
        coda.line(0, tune, "flute" if victory else "horn", .23, 12 if victory else -12, 1.5)
        for i, root in enumerate("BCM" if victory else "GAD"):
            tick = (0, 24, 36)[i]
            coda.chord(tick, root, (23, 11, 18)[i], .19)
            coda.hit(tick, "big", .85-i*.14)
            for j, note in enumerate(CHORDS[root]):
                coda.play(tick+j*.72, "pipa", note+12, 6, .32, .32)
        coda.hit(0, "gong", .72)
        if victory:
            for i in range(10):
                coda.hit(28+i*.8, "snare", .24+i*.045, .32-.064*i)
            coda.hit(36, "crash", .68)
        coda.save("win" if victory else "lose", .068 if victory else .055)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    battle()
    camp_and_codas()
