"""用引擎实录验证分轨同步、回落、胜负收尾和极端叠音；需图形显示、FFmpeg 和 NumPy。
python3 .engine.py --script res://tests/tools/battle_mix.gd --fixed-fps 30 --write-movie /绝对路径/mix.avi
python3 tests/tools/check_battle_mix.py /绝对路径/mix.avi
"""
import subprocess
import sys
from pathlib import Path

import numpy as np


RATE = 48000
MUSIC = Path(__file__).resolve().parents[2] / "music"


def decode(path, rate=RATE):
    raw = subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(path), "-vn", "-ac", "2",
                                   "-ar", str(rate), "-f", "f32le", "-"])
    return np.frombuffer(raw, "<f4").reshape(-1, 2)


def check(mix, reference, start, offset, label):
    # 从同一段录音中找峰值相关位置，允许引擎音频块和限幅器前瞻引入延迟。
    n = RATE // 2
    first = round(offset*RATE) % len(reference)
    ref = reference[first:first+n].mean(axis=1)
    actual = mix[start*RATE:(start+1)*RATE].mean(axis=1)
    size = 2*RATE
    cross = np.fft.irfft(np.fft.rfft(actual, size)*np.fft.rfft(ref, size).conj(), size)
    lag = np.argmax(cross[:RATE//6])
    residual = (actual[lag:lag+n]-ref).std()/ref.std()
    print(f"{label}：延迟 {lag} 采样，误差 {residual:.1%}")
    assert residual < .12, f"{label} 分轨错位、丢失或音量错误"


def main(path):
    march, clash, duel = [decode(MUSIC/(stem+".ogg")) for stem in ("march", "clash", "duel")]
    assert march.shape == clash.shape == duel.shape
    for stem in (march, clash, duel):
        assert abs(stem[-1]-stem[0]).max() < np.diff(stem, axis=0).std()
    full = march + clash + duel
    assert abs(full).max() < .8
    mix = decode(path)
    assert len(mix) >= 81.9*RATE, "录音未完成"
    check(mix, march, 6, 3, "进军")
    check(mix, march + clash, 12, 9, "激战")
    check(mix, full, 16, 13, "单挑")
    check(mix, march, 23, 20, "脱战回落")
    check(mix, full, 29, 26, "无双")
    check(mix, full, 56, 53, "跨循环")
    check(mix, decode(MUSIC/"win.ogg"), 60, 2, "胜利")
    check(mix, march, 70, 2, "再战复位")
    check(mix, decode(MUSIC/"lose.ogg"), 75, 3, "战败")
    assert not mix[-RATE//2:].any(), "退出时仍在发声"
    assert mix[34*RATE:52*RATE].std() > full.std(), "密集音效未叠加"
    peak = abs(decode(path, RATE*4)).max()
    print(f"引擎实录时长 {len(mix)/RATE:.1f} 秒，四倍采样真峰值 {20*np.log10(peak):.2f} dBTP")
    assert peak < .95 and abs(mix).max() < .95, "混音峰值过高"


if __name__ == "__main__":
    main(sys.argv[1])
